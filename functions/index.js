const {setGlobalOptions} = require("firebase-functions");
const {onCall, HttpsError} = require("firebase-functions/https");
const {defineSecret} = require("firebase-functions/params");
const logger = require("firebase-functions/logger");
const {GoogleGenAI} = require("@google/genai");
const {parseSessionRequest} = require("./live/request");
const {LIVE_MODEL, buildLiveConstraints, tokenTimes} = require("./live/config");
const {IMAGE_RESPONSE_FORMAT, parseDrawRequest} = require("./draw/picture");
const {parsePhotoRequest, parsePhotoResult} = require("./photo/describe");

const geminiApiKey = defineSecret("GEMINI_API_KEY");

setGlobalOptions({region: "asia-east1", maxInstances: 5});

exports.createLiveSession = onCall(
    {secrets: [geminiApiKey], enforceAppCheck: true, cors: false,
      maxInstances: 3},
    async (request) => {
      let session;
      try {
        session = parseSessionRequest(request.data, new Date());
      } catch (error) {
        throw new HttpsError("invalid-argument", error.message);
      }

      const times = tokenTimes(new Date(), session.minutes);
      const ai = new GoogleGenAI({apiKey: geminiApiKey.value()});
      let token;
      try {
        token = await ai.authTokens.create({config: {
          uses: 1,
          expireTime: times.expireTime,
          newSessionExpireTime: times.newSessionExpireTime,
          liveConnectConstraints: buildLiveConstraints(session),
        }});
      } catch (error) {
        logger.error("暫時性權杖發放失敗", {status: error.status});
        throw new HttpsError("unavailable", "平安暫時沒辦法連線，請稍後再試");
      }

      logger.info("暫時性權杖已發放", {
        activity: session.activity, vad: session.vadPreset,
        drawChoice: session.drawChoices?.join("／"),
      });
      return {
        token: token.name,
        model: LIVE_MODEL,
        minutes: session.minutes,
        expireTime: times.expireTime,
        newSessionExpireTime: times.newSessionExpireTime,
      };
    },
);

exports.drawPicture = onCall(
    {secrets: [geminiApiKey], enforceAppCheck: true, cors: false,
      maxInstances: 3, timeoutSeconds: 120},
    async (request) => {
      let job;
      try {
        job = parseDrawRequest(request.data);
      } catch (error) {
        throw new HttpsError("invalid-argument", error.message);
      }

      const ai = new GoogleGenAI({apiKey: geminiApiKey.value()});
      const startedAt = Date.now();
      let interaction;
      try {
        interaction = await ai.interactions.create({
          model: job.model,
          input: job.input,
          store: false,
          response_format: IMAGE_RESPONSE_FORMAT,
        });
      } catch (error) {
        logger.error("畫圖失敗", {status: error.status, kind: job.kind});
        if (error.status === 429) {
          throw new HttpsError("resource-exhausted", "畫圖的額度用完了，請稍後再試");
        }
        throw new HttpsError("unavailable", "平安暫時沒辦法畫圖，請稍後再試");
      }

      const image = interaction.output_image;
      const ms = Date.now() - startedAt;
      if (!image || !image.data) {
        logger.warn("沒有產生圖片", {kind: job.kind, model: job.model, ms});
        throw new HttpsError("failed-precondition", "這次沒有畫出來");
      }
      logger.info("畫圖完成", {kind: job.kind, model: job.model, ms});
      return {
        image: image.data,
        mimeType: image.mime_type || IMAGE_RESPONSE_FORMAT.mime_type,
        model: job.model,
        ms,
      };
    },
);

exports.describePhoto = onCall(
    {secrets: [geminiApiKey], enforceAppCheck: true, cors: false,
      maxInstances: 3, timeoutSeconds: 60},
    async (request) => {
      let job;
      try {
        job = parsePhotoRequest(request.data);
      } catch (error) {
        throw new HttpsError("invalid-argument", error.message);
      }

      const ai = new GoogleGenAI({apiKey: geminiApiKey.value()});
      const startedAt = Date.now();
      let interaction;
      try {
        interaction = await ai.interactions.create({
          model: job.model,
          input: job.input,
          store: false,
          response_format: job.responseFormat,
          generation_config: job.generationConfig,
        });
      } catch (error) {
        logger.error("看照片失敗", {status: error.status, kind: job.kind});
        if (error.status === 429) {
          throw new HttpsError("resource-exhausted", "看照片的額度用完了，請稍後再試");
        }
        throw new HttpsError("unavailable", "平安暫時沒辦法看照片，請稍後再試");
      }

      const ms = Date.now() - startedAt;
      let result;
      try {
        result = parsePhotoResult(job.kind, interaction.output_text);
      } catch (error) {
        logger.warn("看照片的回答格式不對", {kind: job.kind, model: job.model, ms});
        throw new HttpsError("failed-precondition", "這次沒有看清楚，請再試一次");
      }
      logger.info("看照片完成", {kind: job.kind, model: job.model, ms});
      return {
        ...result, model: job.model, ms, usage: interaction.usage ?? null,
      };
    },
);

"use strict";

function createRuntime(env = process.env) {
  if (!env.K_SERVICE || env.GOOGLE_APPLICATION_CREDENTIALS) {
    throw new Error("This entry point requires the Cloud Run service identity");
  }
  const projectId = env.GOOGLE_CLOUD_PROJECT;
  const allowedAppIds = (env.ALLOWED_APP_IDS || "").split(",")
      .map((id) => id.trim()).filter(Boolean);
  if (!/^[a-z][a-z0-9-]{4,61}[a-z0-9]$/.test(projectId || "") ||
      !allowedAppIds.length) {
    throw new Error("GOOGLE_CLOUD_PROJECT and ALLOWED_APP_IDS are required");
  }
  const {v1, v2} = require("@google-cloud/speech");
  const {GoogleAuth, Compute} = require("google-auth-library");
  const {initializeApp} = require("firebase-admin/app");
  const {getAppCheck} = require("firebase-admin/app-check");
  const adminApp = initializeApp({projectId});
  function clientOptions(apiEndpoint) {
    return {
      projectId,
      apiEndpoint,
      auth: new GoogleAuth({projectId,
        authClient: new Compute({scopes: ["https://www.googleapis.com/auth/cloud-platform"]}),
      }),
    };
  }
  const clients = {
    chirp_3: new v2.SpeechClient(clientOptions("us-speech.googleapis.com")),
    google_v1_default: new v1.SpeechClient(clientOptions("speech.googleapis.com")),
  };
  return {
    projectId, allowedAppIds,
    verifyAppCheck: (token) => getAppCheck(adminApp).verifyToken(token),
    createSpeechStream: async (provider = "chirp_3") => {
      if (!Object.hasOwn(clients, provider)) throw new Error("Unknown provider");
      const speech = clients[provider];
      await speech.initialize();
      return speech._streamingRecognize({timeout: 210000, retry: null});
    },
    close: () => Promise.all(Object.values(clients).map((speech) => speech.close())),
  };
}

module.exports = {createRuntime};

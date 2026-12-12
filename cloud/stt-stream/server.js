"use strict";

const http = require("node:http");
const {WebSocketServer, WebSocket} = require("ws");
const {EXERCISE_TYPES, SUPPORTED_PROVIDERS, recognitionRequest} = require("./config");

const DEFAULT_LIMITS = Object.freeze({
  maxConnections: 2, maxAudioBytes: 16000 * 2 * 180,
  maxChunkBytes: 6400, maxQueuedBytes: 32000, maxOutgoingBytes: 65536,
  startMs: 10000, idleMs: 10000, recordingMs: 180000,
  totalMs: 220000, authMs: 8000, closeMs: 1000,
  startsPerMinute: 12,
});

function logSessionToStdout(entry) {
  console.log(JSON.stringify({severity: "INFO",
    message: "stt-stream session", ...entry}));
}

function createGateway({projectId, allowedAppIds, verifyAppCheck, createSpeechStream,
  logSession = logSessionToStdout, limits: overrides = {}}) {
  if (!/^[a-z][a-z0-9-]{4,61}[a-z0-9]$/.test(projectId || "") ||
      !Array.isArray(allowedAppIds) || !allowedAppIds.length ||
      allowedAppIds.some((id) => typeof id !== "string" || !id.trim()) ||
      typeof verifyAppCheck !== "function" ||
      typeof createSpeechStream !== "function") {
    throw new Error("Streaming gateway configuration is incomplete");
  }
  const limits = {...DEFAULT_LIMITS, ...overrides};
  const maxAudioSeconds = Math.min(limits.maxAudioBytes / 32000,
      limits.recordingMs / 1000);
  const allowed = new Set(allowedAppIds);
  let pendingUpgrades = 0;
  let closing = false;
  const starts = [];
  const server = http.createServer((req, res) => {
    if (req.method === "GET" && req.url === "/healthz") {
      res.writeHead(200, {"Content-Type": "text/plain"});
      res.end("ok");
    } else {
      res.writeHead(404);
      res.end();
    }
  });
  server.headersTimeout = 10000;
  server.requestTimeout = 10000;
  const wss = new WebSocketServer({noServer: true, maxPayload: limits.maxChunkBytes,
    perMessageDeflate: false});

  function reject(socket, status) {
    if (!socket.destroyed) {
      socket.end(`HTTP/1.1 ${status} Rejected\r\nConnection: close\r\n` +
        "Content-Length: 0\r\n\r\n");
    }
  }

  server.on("upgrade", async (req, socket, head) => {
    socket.on("error", () => {});
    if (closing || req.url !== "/stt") return reject(socket, 404);
    if (wss.clients.size + pendingUpgrades >= limits.maxConnections) {
      return reject(socket, 429);
    }
    const token = req.headers["x-firebase-appcheck"];
    if (typeof token !== "string" || !token || token.length > 8192) {
      return reject(socket, 401);
    }
    pendingUpgrades++;
    let timer;
    try {
      const claims = await Promise.race([
        verifyAppCheck(token),
        new Promise((_, rejectAuth) => {
          timer = setTimeout(() => rejectAuth(new Error("Timeout")), limits.authMs);
        }),
      ]);
      if (!claims || !allowed.has(claims.appId)) return reject(socket, 403);
      if (closing || socket.destroyed) return;
      wss.handleUpgrade(req, socket, head, (ws) => wss.emit("connection", ws));
    } catch (_) {
      reject(socket, 401);
    } finally {
      clearTimeout(timer);
      pendingUpgrades--;
    }
  });

  wss.on("connection", (ws) => {
    let phase = "waiting";
    let upstream;
    let provider = "chirp_3";
    let acceptedBytes = 0;
    let billedSeconds = null;
    let exerciseId = null;
    let sessionLogged = false;
    const connectedAt = Date.now();
    let queue = [];
    let queuedBytes = 0;
    let blocked = false;
    let endRequested = false;
    let inputEnded = false;
    let recordingTimer;
    let closeTimer;
    let idleTimer;
    const totalTimer = setTimeout(() => fail("deadline-exceeded",
        "串流辨識逾時，請重新開始。"), limits.totalMs);
    const startTimer = setTimeout(() => fail("deadline-exceeded",
        "未收到開始辨識指令。"), limits.startMs);

    function clearTimers() {
      clearTimeout(totalTimer);
      clearTimeout(startTimer);
      clearTimeout(recordingTimer);
      clearTimeout(idleTimer);
    }
    function cancelUpstream() {
      if (upstream) {
        try { upstream.cancel?.(); } catch (_) { }
        try { upstream.destroy?.(); } catch (_) { }
      }
      queue = [];
      queuedBytes = 0;
    }
    function closeSocket(code = 1000) {
      if (ws.readyState === WebSocket.OPEN) ws.close(code);
      closeTimer = setTimeout(() => ws.terminate(), limits.closeMs);
      closeTimer.unref?.();
    }
    function send(message) {
      if (ws.readyState !== WebSocket.OPEN) return false;
      if (ws.bufferedAmount > limits.maxOutgoingBytes) {
        fail("resource-exhausted", "連線接收速度不足，已停止辨識。");
        return false;
      }
      ws.send(JSON.stringify(message));
      return true;
    }
    function logOnce(outcome) {
      if (sessionLogged) return;
      sessionLogged = true;
      try {
        logSession({outcome, provider, exerciseId, sttStarted: Boolean(upstream),
          audioSeconds: acceptedBytes / 32000, billedSeconds,
          sessionMs: Date.now() - connectedAt});
      } catch (_) { }
    }
    function fail(code, message) {
      if (phase === "closed") return;
      logOnce(code);
      phase = "closed";
      clearTimers();
      cancelUpstream();
      if (ws.readyState === WebSocket.OPEN &&
          ws.bufferedAmount <= limits.maxOutgoingBytes) {
        ws.send(JSON.stringify({type: "error", code, message}));
      }
      closeSocket(1008);
    }
    function resetIdle() {
      clearTimeout(idleTimer);
      idleTimer = setTimeout(() => fail("deadline-exceeded",
          "未持續收到錄音資料，已停止辨識。"), limits.idleMs);
    }
    function flush() {
      if (!upstream || phase === "closed") return;
      while (!blocked && queue.length) {
        const chunk = queue.shift();
        queuedBytes -= chunk.length;
        blocked = !upstream.write(provider === "google_v1_default" ?
          {audioContent: chunk} : {audio: chunk});
      }
      if (endRequested && !queue.length && !inputEnded) {
        inputEnded = true;
        upstream.end();
      }
    }
    function stopAudio() {
      if (phase !== "recording") return;
      phase = "draining";
      clearTimeout(recordingTimer);
      resetIdle();
      endRequested = true;
      flush();
    }
    async function start(message) {
      if (phase !== "waiting" || !message ||
          Object.keys(message).some((key) =>
            !["type", "exerciseId", "adaptation", "provider"].includes(key)) ||
          !Object.hasOwn(EXERCISE_TYPES, message.exerciseId) ||
          (Object.hasOwn(message, "provider") &&
            !SUPPORTED_PROVIDERS.includes(message.provider)) ||
          typeof message.adaptation !== "boolean") {
        return fail("invalid-argument", "開始辨識的參數不正確。");
      }
      const now = Date.now();
      while (starts.length && starts[0] < now - 60000) starts.shift();
      if (starts.length >= limits.startsPerMinute) {
        return fail("resource-exhausted", "開始辨識過於頻繁，請稍後再試。");
      }
      starts.push(now);
      provider = message.provider ?? "chirp_3";
      exerciseId = message.exerciseId;
      phase = "starting";
      clearTimeout(startTimer);
      try {
        const stream = await createSpeechStream(provider);
        if (phase === "closed") {
          stream.on("error", () => {});
          stream.cancel?.();
          stream.destroy?.();
          return;
        }
        upstream = stream;
        upstream.on("error", () => fail("unavailable",
            "Cloud STT 連線中斷，請重新開始。"));
        upstream.on("drain", () => {
          blocked = false;
          try { flush(); } catch (_) {
            fail("unavailable", "錄音傳送失敗，已停止辨識。");
          }
        });
        upstream.on("data", (response) => {
          if (phase === "closed") return;
          if (Number(response?.error?.code || 0) !== 0) {
            return fail("unavailable", "Cloud STT 無法完成辨識，請重新開始。");
          }
          const duration = provider === "google_v1_default" ?
            response?.totalBilledTime : response?.metadata?.totalBilledDuration;
          if (duration) {
            const seconds = Number(duration.seconds || 0) +
                Number(duration.nanos || 0) / 1e9;
            if (Number.isFinite(seconds) && seconds >= 0) {
              billedSeconds = Math.max(billedSeconds || 0, seconds);
            }
          }
          if (!Array.isArray(response?.results)) return;
          let interim = "";
          let hasInterim = false;
          for (const result of response.results) {
            const transcript = result?.alternatives?.[0]?.transcript;
            if (typeof transcript !== "string") continue;
            if (transcript.length > 16384) {
              return fail("resource-exhausted", "辨識回應超出長度限制。");
            }
            if (result.isFinal === true) {
              if (!send({type: "result", transcript, isFinal: true})) return;
            } else {
              hasInterim = true;
              interim += transcript;
            }
          }
          if (hasInterim) {
            if (interim.length > 16384) {
              return fail("resource-exhausted", "辨識回應超出長度限制。");
            }
            send({type: "result", transcript: interim, isFinal: false});
          }
        });
        upstream.on("end", () => {
          if (phase === "closed") return;
          if (!inputEnded) {
            return fail("unavailable", "Cloud STT 提前結束，請重新開始。");
          }
          phase = "closed";
          clearTimers();
          logOnce("done");
          send({type: "done", audioSeconds: acceptedBytes / 32000,
            totalBilledSeconds: billedSeconds});
          closeSocket();
        });
        upstream.on("close", () => {
          if (phase !== "closed") fail("unavailable", "Cloud STT 連線已關閉。");
        });
        blocked = !upstream.write(recognitionRequest(projectId,
            message.exerciseId, message.adaptation, provider));
        if (phase === "closed") return;
        phase = "recording";
        resetIdle();
        send({type: "ready", provider, maxAudioSeconds});
      } catch (_) {
        fail("unavailable", "暫時無法啟動 Cloud STT。");
      }
    }
    ws.on("message", (data, isBinary) => {
      if (phase === "closed") return;
      if (isBinary) {
        if (phase !== "recording" || !data.length || data.length % 2 ||
            data.length > limits.maxChunkBytes) {
          return fail("invalid-argument", "錄音資料格式或傳送順序不正確。");
        }
        if (acceptedBytes + data.length > limits.maxAudioBytes) {
          return fail("resource-exhausted", `錄音已超過 ${maxAudioSeconds} 秒上限。`);
        }
        if (queuedBytes + data.length > limits.maxQueuedBytes) {
          return fail("resource-exhausted", "連線傳送速度不足，已停止辨識。");
        }
        if (!acceptedBytes) recordingTimer = setTimeout(() => {
          try { stopAudio(); } catch (_) {
            fail("unavailable", "結束辨識失敗。");
          }
        }, limits.recordingMs);
        acceptedBytes += data.length;
        queue.push(data);
        queuedBytes += data.length;
        resetIdle();
        try {
          flush();
          if (acceptedBytes === limits.maxAudioBytes) stopAudio();
        } catch (_) {
          fail("unavailable", "錄音傳送失敗，已停止辨識。");
        }
        return;
      }
      let message;
      try { message = JSON.parse(data.toString("utf8")); } catch (_) {
        return fail("invalid-argument", "辨識指令格式不正確。");
      }
      if (!message || typeof message !== "object" || Array.isArray(message)) {
        return fail("invalid-argument", "辨識指令格式不正確。");
      }
      if (message.type === "start") {
        void start(message);
      } else if (message.type === "stop" && Object.keys(message).length === 1 &&
          (phase === "recording" || phase === "draining")) {
        try { stopAudio(); } catch (_) {
          fail("unavailable", "結束辨識失敗。");
        }
      } else {
        fail("invalid-argument", "辨識指令或傳送順序不正確。");
      }
    });
    ws.on("error", () => fail("invalid-argument", "串流連線或資料不正確。"));
    ws.on("close", () => {
      logOnce("client_closed");
      phase = "closed";
      clearTimers();
      clearTimeout(closeTimer);
      cancelUpstream();
    });
  });

  async function close() {
    closing = true;
    for (const ws of wss.clients) ws.terminate();
    await Promise.all([
      new Promise((resolve) => wss.close(resolve)),
      new Promise((resolve) => server.close(resolve)),
    ]);
  }
  return {server, close};
}

module.exports = {createGateway, DEFAULT_LIMITS};

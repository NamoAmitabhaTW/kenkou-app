"use strict";

const assert = require("node:assert/strict");
const {EventEmitter, once} = require("node:events");
const test = require("node:test");
const {WebSocket} = require("ws");
const {createGateway} = require("../server");
const {createRuntime} = require("../runtime");
const {EXERCISE_TYPES, ADAPTATION_PHRASES} = require("../config");

class FakeSpeech extends EventEmitter {
  writes = [];
  ended = false;
  cancelled = false;
  blocked = false;
  write(value) { this.writes.push(value); return !this.blocked; }
  end() { this.ended = true; this.emit("input-end"); }
  cancel() { this.cancelled = true; }
  destroy() {}
}

async function setup(t, options = {}) {
  const streams = [];
  const providers = [];
  const logs = [];
  const gateway = createGateway({
    logSession: (entry) => logs.push(entry),
    projectId: "my-project-id", allowedAppIds: ["allowed-app"],
    verifyAppCheck: async (token) => {
      if (token === "invalid") throw new Error("private verifier detail");
      return {appId: token === "valid" ? "allowed-app" : "other-app"};
    },
    createSpeechStream: async (provider) => {
      providers.push(provider);
      const stream = new FakeSpeech();
      streams.push(stream);
      return stream;
    },
    limits: {closeMs: 20, ...options.limits},
    ...options,
  });
  gateway.server.listen(0, "127.0.0.1");
  await once(gateway.server, "listening");
  const url = `ws://127.0.0.1:${gateway.server.address().port}/stt`;
  t.after(() => gateway.close());
  async function connect(token = "valid") {
    const ws = new WebSocket(url, {headers: {"X-Firebase-AppCheck": token}});
    const messages = [];
    const listeners = [];
    ws.on("message", (data) => {
      messages.push(JSON.parse(data));
      for (const listener of [...listeners]) listener();
    });
    ws.on("error", () => {});
    function take(type) {
      return new Promise((resolve, reject) => {
        const timer = setTimeout(() => {
          remove();
          reject(new Error(`No ${type}; received ${JSON.stringify(messages)}`));
        }, 1500);
        function remove() {
          clearTimeout(timer);
          const index = listeners.indexOf(check);
          if (index >= 0) listeners.splice(index, 1);
        }
        function check() {
          const index = messages.findIndex((message) => message.type === type);
          if (index >= 0) { remove(); resolve(messages.splice(index, 1)[0]); }
        }
        listeners.push(check);
        check();
      });
    }
    await once(ws, "open");
    return {ws, take, messages};
  }
  return {gateway, streams, providers, url, connect, logs};
}

async function start(connection, adaptation = false, provider) {
  connection.ws.send(JSON.stringify({type: "start", exerciseId: "pa_8", adaptation,
    ...(provider === undefined ? {} : {provider})}));
  return connection.take("ready");
}
async function turn() { await new Promise((resolve) => setImmediate(resolve)); }

test("missing, invalid and wrong-app tokens cannot upgrade or create paid streams", async (t) => {
  const h = await setup(t);
  for (const [token, status] of [[null, 401], ["invalid", 401], ["wrong", 403]]) {
    const ws = new WebSocket(h.url, token ?
      {headers: {"X-Firebase-AppCheck": token}} : {});
    ws.on("error", () => {});
    const [, response] = await once(ws, "unexpected-response");
    assert.equal(response.statusCode, status);
    response.resume();
    ws.terminate();
  }
  assert.equal(h.streams.length, 0);
});

test("partial/final results preserve order; stop half-closes and drains late final", async (t) => {
  const h = await setup(t);
  const c = await h.connect();
  assert.deepEqual(await start(c, true),
      {type: "ready", provider: "chirp_3", maxAudioSeconds: 180});
  assert.deepEqual(h.providers, ["chirp_3"]);
  const s = h.streams[0];
  const config = s.writes[0];
  assert.equal(config.recognizer, "projects/my-project-id/locations/us/recognizers/_");
  assert.equal(config.streamingConfig.config.model, "chirp_3");
  assert.equal(config.streamingConfig.config.adaptation.phraseSets[0].inlinePhraseSet.boost,
      undefined);
  c.ws.send(Buffer.alloc(3200));
  c.ws.send(JSON.stringify({type: "stop"}));
  await new Promise((resolve) => setTimeout(resolve, 20));
  assert.equal(s.writes[1].audio.length, 3200);
  assert.equal(s.ended, true);
  assert.equal(s.cancelled, false);
  s.emit("data", {results: [{alternatives: [{transcript: "怕"}], isFinal: false}]});
  s.emit("data", {results: [{alternatives: [{transcript: "怕踏"}], isFinal: true}],
    metadata: {totalBilledDuration: {seconds: "1", nanos: 100000000}}});
  s.emit("end");
  assert.deepEqual(await c.take("result"), {type: "result", transcript: "怕", isFinal: false});
  assert.deepEqual(await c.take("result"), {type: "result", transcript: "怕踏", isFinal: true});
  assert.deepEqual(await c.take("done"), {type: "done", audioSeconds: 0.1,
    totalBilledSeconds: 1.1});
});

test("V1 dispatch uses raw config and PCM frames, and accepts billing-only completion", async (t) => {
  for (const adaptation of [false, true]) {
    const h = await setup(t);
    const c = await h.connect();
    assert.deepEqual(await start(c, adaptation, "google_v1_default"),
        {type: "ready", provider: "google_v1_default", maxAudioSeconds: 180});
    assert.deepEqual(h.providers, ["google_v1_default"]);
    const s = h.streams[0];
    assert.deepEqual(s.writes[0], {streamingConfig: {
      config: {
        encoding: "LINEAR16", sampleRateHertz: 16000, audioChannelCount: 1,
        languageCode: "cmn-Hant-TW", model: "default",
        enableAutomaticPunctuation: true,
        ...(adaptation ? {speechContexts: [{phrases: ["怕", "踏", "卡", "啦"]}]} : {}),
      },
      interimResults: true, singleUtterance: false,
    }});
    const pcm = Buffer.alloc(3200, 3);
    c.ws.send(pcm);
    c.ws.send(JSON.stringify({type: "stop"}));
    await new Promise((resolve) => setTimeout(resolve, 20));
    assert.deepEqual(s.writes[1], {audioContent: pcm});
    assert.equal(s.ended, true);
    s.emit("data", {results: [{alternatives: [{transcript: "怕"}], isFinal: false}]});
    s.emit("data", {results: [{alternatives: [{transcript: "怕踏"}], isFinal: true}]});
    s.emit("data", {totalBilledTime: {seconds: "1", nanos: 100000000}});
    s.emit("end");
    assert.deepEqual(await c.take("result"),
        {type: "result", transcript: "怕", isFinal: false});
    assert.deepEqual(await c.take("result"),
        {type: "result", transcript: "怕踏", isFinal: true});
    assert.deepEqual(await c.take("done"),
        {type: "done", audioSeconds: 0.1, totalBilledSeconds: 1.1});
  }
});

test("raw V1 response errors cancel without leaking details or retrying", async (t) => {
  const h = await setup(t);
  const c = await h.connect();
  await start(c, false, "google_v1_default");
  const s = h.streams[0];
  s.emit("data", {error: {code: 7, message: "SECRET token user audio"}});
  const error = await c.take("error");
  assert.equal(error.code, "unavailable");
  assert.doesNotMatch(JSON.stringify(error), /SECRET|token|audio/);
  assert.equal(s.cancelled, true);
  assert.equal(h.streams.length, 1);
  s.emit("end");
  await turn();
  assert.equal(c.messages.some((message) => message.type === "done"), false);
});

test("dropping the socket cancels the upstream immediately", async (t) => {
  const h = await setup(t);
  const c = await h.connect();
  await start(c);
  c.ws.terminate();
  await new Promise((resolve) => setTimeout(resolve, 20));
  assert.equal(h.streams[0].cancelled, true);
});

test("one Google response emits finals then a complete concatenated interim", async (t) => {
  const h = await setup(t);
  const c = await h.connect();
  await start(c);
  h.streams[0].emit("data", {results: [
    {alternatives: [{transcript: "怕"}], isFinal: true},
    {alternatives: [{transcript: "踏"}], isFinal: true},
    {alternatives: [{transcript: "卡"}], isFinal: false},
    {alternatives: [{transcript: "啦"}], isFinal: false},
  ]});
  assert.deepEqual(await c.take("result"), {type: "result", transcript: "怕", isFinal: true});
  assert.deepEqual(await c.take("result"), {type: "result", transcript: "踏", isFinal: true});
  assert.deepEqual(await c.take("result"), {type: "result", transcript: "卡啦", isFinal: false});
  h.streams[0].emit("data", {results: [
    {alternatives: [{transcript: ""}], isFinal: false},
  ]});
  assert.deepEqual(await c.take("result"), {type: "result", transcript: "", isFinal: false});
});

test("invalid input and duplicate starts are terminal and never start another RPC", async (t) => {
  const badCases = [
    '{"type":"start","exerciseId":"__proto__","adaptation":false}',
    '{"type":"start","exerciseId":"pa_8","adaptation":false,"projectId":"other"}',
    '{"type":"start","exerciseId":"pa_8","adaptation":"true"}',
    '{"type":"start","exerciseId":"pa_8","adaptation":false,"provider":"unknown"}',
    '{"type":"start","exerciseId":"pa_8","adaptation":false,"provider":"__proto__"}',
    '{"type":"start","exerciseId":"pa_8","adaptation":false,"provider":null}',
    '{"type":"start","exerciseId":"pa_8","adaptation":false,"provider":42}',
    '{"type":"stop"}', "not-json", "null", "[]", Buffer.alloc(2),
  ];
  for (const bad of badCases) {
    const h = await setup(t);
    const c = await h.connect();
    c.ws.send(bad);
    assert.equal((await c.take("error")).code, "invalid-argument");
    assert.equal(h.streams.length, 0);
  }
  const h = await setup(t);
  const c = await h.connect();
  await start(c);
  c.ws.send(JSON.stringify({type: "start", exerciseId: "pa_8", adaptation: false}));
  await c.take("error");
  assert.equal(h.streams.length, 1);
  assert.equal(h.streams[0].cancelled, true);
});

test("PCM size, alignment and aggregate cap terminate paid streams", async (t) => {
  for (const bytes of [0, 3, 6402]) {
    const h = await setup(t);
    const c = await h.connect();
    await start(c);
    const closed = once(c.ws, "close");
    c.ws.send(Buffer.alloc(bytes));
    await closed;
    assert.equal(h.streams[0].cancelled, true);
  }
  const h = await setup(t, {limits: {maxAudioBytes: 1000}});
  const c = await h.connect();
  assert.equal((await start(c)).maxAudioSeconds, 1000 / 32000);
  c.ws.send(Buffer.alloc(1002));
  const error = await c.take("error");
  assert.equal(error.code, "resource-exhausted");
  assert.equal(error.message, `錄音已超過 ${1000 / 32000} 秒上限。`);
  assert.equal(h.streams[0].cancelled, true);
});

test("both live models accept over 45 seconds and half-close at the 180-second PCM boundary",
    {timeout: 5000}, async (t) => {
      for (const provider of ["chirp_3", "google_v1_default"]) {
        const h = await setup(t);
        const c = await h.connect();
        assert.equal((await start(c, false, provider)).maxAudioSeconds, 180);
        const s = h.streams[0];
        const inputEnded = once(s, "input-end");
        const chunk = Buffer.alloc(6400);
        for (let i = 0; i < 900; i++) c.ws.send(chunk);
        await inputEnded;
        const field = provider === "google_v1_default" ? "audioContent" : "audio";
        assert.equal(s.writes.slice(1).reduce((bytes, row) => bytes + row[field].length, 0),
            180 * 32000);
        assert.equal(s.writes.length, 901);
        assert.equal(s.cancelled, false);
        assert.equal(c.messages.some((row) => row.type === "error"), false);
        s.emit("end");
        assert.equal((await c.take("done")).audioSeconds, 180);
      }
    });

test("exact PCM limit and elapsed recording cap half-close then deliver final", async (t) => {
  for (const limits of [{maxAudioBytes: 3200}, {recordingMs: 10}]) {
    const h = await setup(t, {limits});
    const c = await h.connect();
    await start(c);
    c.ws.send(Buffer.alloc(3200));
    await new Promise((resolve) => setTimeout(resolve, 30));
    assert.equal(h.streams[0].ended, true);
    c.ws.send(JSON.stringify({type: "stop"}));
    h.streams[0].emit("end");
    assert.equal((await c.take("done")).audioSeconds, 0.1);
  }
});

test("backpressure queues final chunks before end and has a hard bound", async (t) => {
  const h = await setup(t, {limits: {maxQueuedBytes: 6400}});
  const c = await h.connect();
  await start(c);
  const s = h.streams[0];
  s.blocked = true;
  c.ws.send(Buffer.alloc(3200, 1));
  c.ws.send(Buffer.alloc(3200, 2));
  c.ws.send(JSON.stringify({type: "stop"}));
  await new Promise((resolve) => setTimeout(resolve, 20));
  assert.equal(s.ended, false);
  s.blocked = false;
  s.emit("drain");
  assert.equal(s.ended, true);
  assert.equal(s.writes[2].audio[0], 2);
  s.emit("end");
  await c.take("done");

  const h2 = await setup(t, {limits: {maxQueuedBytes: 3200}});
  const c2 = await h2.connect();
  await start(c2);
  h2.streams[0].blocked = true;
  for (let i = 0; i < 3; i++) c2.ws.send(Buffer.alloc(3200));
  assert.equal((await c2.take("error")).code, "resource-exhausted");
  assert.equal(h2.streams[0].cancelled, true);
});

test("start, idle and total deadlines cancel without exposing upstream details", async (t) => {
  const waiting = await setup(t, {limits: {startMs: 20}});
  const c = await waiting.connect();
  assert.equal((await c.take("error")).code, "deadline-exceeded");
  assert.equal(waiting.streams.length, 0);
  for (const limits of [{idleMs: 20}, {totalMs: 20}]) {
    const h = await setup(t, {limits});
    const connected = await h.connect();
    await start(connected);
    assert.equal((await connected.take("error")).code, "deadline-exceeded");
    assert.equal(h.streams[0].cancelled, true);
  }
  const h = await setup(t);
  const connected = await h.connect();
  await start(connected);
  h.streams[0].emit("error", new Error("SECRET token user audio"));
  assert.doesNotMatch(JSON.stringify(await connected.take("error")), /SECRET|token|audio/);
});

test("concurrency and start rate are bounded before new upstream calls", async (t) => {
  const h = await setup(t, {limits: {maxConnections: 1}});
  const c = await h.connect();
  const second = new WebSocket(h.url, {headers: {"X-Firebase-AppCheck": "valid"}});
  second.on("error", () => {});
  const [, response] = await once(second, "unexpected-response");
  assert.equal(response.statusCode, 429);
  response.resume();
  second.terminate();
  assert.equal(h.streams.length, 0);
  c.ws.terminate();

  const rate = await setup(t, {limits: {startsPerMinute: 1}});
  const first = await rate.connect();
  await start(first);
  first.ws.terminate();
  await new Promise((resolve) => setTimeout(resolve, 20));
  const next = await rate.connect();
  next.ws.send(JSON.stringify({type: "start", exerciseId: "pa_8", adaptation: false}));
  assert.equal((await next.take("error")).code, "resource-exhausted");
  assert.equal(rate.streams.length, 1);
});

test("closing during asynchronous initialization cancels eventual upstream", async (t) => {
  let resolveStream;
  const stream = new FakeSpeech();
  const h = await setup(t, {createSpeechStream: () => new Promise((resolve) => {
    resolveStream = resolve;
  })});
  const c = await h.connect();
  c.ws.send(JSON.stringify({type: "start", exerciseId: "pa_8", adaptation: false}));
  while (!resolveStream) await turn();
  c.ws.terminate();
  await new Promise((resolve) => setTimeout(resolve, 20));
  resolveStream(stream);
  await turn();
  assert.equal(stream.cancelled, true);
});

test("runtime fails closed before any SDK credential lookup outside Cloud Run", () => {
  assert.throws(() => createRuntime({}), /Cloud Run/);
  assert.throws(() => createRuntime({K_SERVICE: "x",
    GOOGLE_APPLICATION_CREDENTIALS: "forbidden.json"}), /Cloud Run/);
  assert.throws(() => createRuntime({K_SERVICE: "x", GOOGLE_CLOUD_PROJECT: "my-project-id"}),
      /ALLOWED_APP_IDS/);
});

test("every exercise type has fixed adaptation hints", () => {
  for (const type of new Set(Object.values(EXERCISE_TYPES))) {
    assert.ok(ADAPTATION_PHRASES[type]?.length > 0, type);
  }
});

test("each session logs model, outcome and billed seconds once, without content", async (t) => {
  const h = await setup(t);
  const c = await h.connect();
  await start(c, false, "google_v1_default");
  const s = h.streams[0];
  c.ws.send(Buffer.alloc(3200));
  c.ws.send(JSON.stringify({type: "stop"}));
  await new Promise((resolve) => setTimeout(resolve, 20));
  s.emit("data", {results: [{alternatives: [{transcript: "怕"}], isFinal: true}],
    totalBilledTime: {seconds: "1", nanos: 0}});
  s.emit("end");
  await c.take("done");
  await once(c.ws, "close");
  await new Promise((resolve) => setTimeout(resolve, 20));
  assert.equal(h.logs.length, 1);
  const {sessionMs, ...entry} = h.logs[0];
  assert.ok(sessionMs >= 0);
  assert.deepEqual(entry, {outcome: "done", provider: "google_v1_default",
    exerciseId: "pa_8", sttStarted: true, audioSeconds: 0.1, billedSeconds: 1});
  assert.ok(!JSON.stringify(h.logs).includes("怕"));

  const dropped = await h.connect();
  await start(dropped);
  dropped.ws.send(Buffer.alloc(6400));
  await new Promise((resolve) => setTimeout(resolve, 20));
  dropped.ws.terminate();
  await new Promise((resolve) => setTimeout(resolve, 50));
  assert.equal(h.logs.length, 2);
  assert.equal(h.logs[1].outcome, "client_closed");
  assert.equal(h.logs[1].provider, "chirp_3");
  assert.equal(h.logs[1].audioSeconds, 0.2);
  assert.equal(h.streams[1].cancelled, true);
});

test("a failing logger does not break recognition", async (t) => {
  const h = await setup(t, {logSession: () => { throw new Error("log sink down"); }});
  const c = await h.connect();
  await start(c);
  c.ws.send(JSON.stringify({type: "stop"}));
  await new Promise((resolve) => setTimeout(resolve, 20));
  h.streams[0].emit("end");
  assert.deepEqual(await c.take("done"), {type: "done", audioSeconds: 0,
    totalBilledSeconds: null});
});

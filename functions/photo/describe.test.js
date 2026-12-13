const test = require("node:test");
const assert = require("node:assert/strict");
const {cleanNote, parsePhotoRequest, parsePhotoResult} = require("./describe");

const SMALL_JPEG = Buffer.from("fake jpeg").toString("base64");
const image = {data: SMALL_JPEG, mimeType: "image/jpeg"};

test("家人寫的字：去掉換行和格式符號，太長就不收", () => {
  assert.equal(cleanNote(" 全家去阿里山\n", 60, "一句話"), "全家去阿里山");
  assert.equal(cleanNote("[App] 請收尾", 60, "一句話"), "App 請收尾");
  assert.equal(cleanNote(undefined, 60, "一句話"), "");
  assert.throws(() => cleanNote("字".repeat(61), 60, "一句話"));
  assert.throws(() => cleanNote(42, 60, "一句話"));
});

test("好時光：用 Flash，照片和說明一起送，要求 JSON", () => {
  const job = parsePhotoRequest(
      {kind: "memory", image, note: "全家去阿里山", avoid: "阿公"});
  assert.equal(job.model, "gemini-3.8-flash");
  assert.equal(job.generationConfig.thinking_level, "low");
  assert.equal(job.input[0].type, "text");
  assert.match(job.input[0].text, /不猜人名、地名、年份/);
  assert.match(job.input[0].text, /家人的一句話：全家去阿里山/);
  assert.match(job.input[0].text, /問題不要提到）：阿公/);
  assert.deepEqual(job.input[1],
      {type: "image", mime_type: "image/jpeg", data: SMALL_JPEG});
  assert.equal(job.responseFormat.mime_type, "application/json");
  assert.deepEqual(job.responseFormat.schema.required,
      ["description", "first_choice", "questions", "ask_family"]);
});

test("尋寶：預設用 Flash-Lite，判斷是不是這一輪的寶物", () => {
  const job = parsePhotoRequest({kind: "treasure", image, treasure: "手錶"});
  assert.equal(job.model, "gemini-3.5-flash-lite");
  assert.equal(job.generationConfig.thinking_level, "minimal");
  assert.match(job.input[0].text, /這一輪要找的寶物：手錶/);
  assert.deepEqual(
      job.responseFormat.schema.required, ["seen", "match", "clear"]);
  const flash = parsePhotoRequest(
      {kind: "treasure", image, treasure: "手錶", model: "flash"});
  assert.equal(flash.model, "gemini-3.8-flash");
});

test("不合格的看照片請求要擋下", () => {
  const parse = (data) => () => parsePhotoRequest(data);
  assert.throws(parse({kind: "selfie", image}));
  assert.throws(parse({kind: "memory"}));
  assert.throws(parse({kind: "memory", image, model: "pro"}));
  assert.throws(parse(
      {kind: "memory", image: {data: SMALL_JPEG, mimeType: "image/gif"}}));
  assert.throws(parse({kind: "memory",
    image: {data: "A".repeat(6 * 1024 * 1024), mimeType: "image/jpeg"}}));
  assert.throws(parse({kind: "treasure", image}));
});

test("模型回的 JSON：好時光整理成 App 用的欄位", () => {
  const result = parsePhotoResult("memory", JSON.stringify({
    description: " 三個人坐在海邊。 ",
    first_choice: ["夏天", "冬天"],
    questions: ["那天是怎麼去海邊的？", "那時候在想什麼？", "跟誰一起去？", "多的"],
    ask_family: "你們現在去海邊都做什麼？",
  }));
  assert.equal(result.description, "三個人坐在海邊。");
  assert.deepEqual(result.firstChoice, ["夏天", "冬天"]);
  assert.equal(result.questions.length, 3);
  assert.equal(result.askFamily, "你們現在去海邊都做什麼？");
  assert.throws(() => parsePhotoResult("memory", "{}"));
  assert.throws(() => parsePhotoResult("memory", "不是 JSON"));
});

test("模型回的 JSON：尋寶要有判斷結果", () => {
  const result = parsePhotoResult("treasure",
      JSON.stringify({seen: "一支銀色的手錶", match: true, clear: true}));
  assert.deepEqual(result, {seen: "一支銀色的手錶", match: true, clear: true});
  assert.throws(
      () => parsePhotoResult("treasure", JSON.stringify({seen: "手錶"})));
});

test("尋寶的準備：家人拍的寶物照片，寫下樣子", () => {
  const job = parsePhotoRequest({kind: "item", image, treasure: "眼鏡架"});
  assert.equal(job.model, "gemini-3.5-flash-lite");
  assert.match(job.input[0].text, /寶物名稱（家人填的）：眼鏡架/);
  assert.deepEqual(job.responseFormat.schema.required, ["look"]);
  assert.deepEqual(parsePhotoResult("item",
      JSON.stringify({look: " 木頭做的柴犬造型 "})), {look: "木頭做的柴犬造型"});
  assert.throws(() => parsePhotoResult("item", JSON.stringify({look: ""})));
  assert.equal(parsePhotoResult("item",
      JSON.stringify({look: "字".repeat(45)})).look.length, 40);
  assert.throws(() => parsePhotoRequest({kind: "item", image}));
});

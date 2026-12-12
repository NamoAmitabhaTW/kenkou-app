const test = require("node:test");
const assert = require("node:assert/strict");
const {cleanText, parseDrawRequest} = require("./picture");

const SMALL_JPEG = Buffer.from("fake jpeg").toString("base64");

test("提示詞去掉控制字元，空的或太長都不收", () => {
  assert.equal(cleanText(" 紅色的屋頂\n", "畫的內容"), "紅色的屋頂");
  assert.throws(() => cleanText("  ", "畫的內容"));
  assert.throws(() => cleanText("字".repeat(401), "畫的內容"));
  assert.throws(() => cleanText(42, "畫的內容"));
});

test("畫圖：前面固定加上風格與安全的說明，預設用 Nano Banana 2", () => {
  const job = parseDrawRequest({kind: "draw", prompt: "阿嬤以前的家，門口有一棵榕樹"});
  assert.equal(job.model, "gemini-3.1-flash-image");
  assert.match(job.input, /^請畫一張溫暖、明亮的插畫/);
  assert.match(job.input, /畫裡不放任何文字/);
  assert.match(job.input, /畫的內容：阿嬤以前的家，門口有一棵榕樹$/);
});

test("修圖：上一張圖和修改意見一起送", () => {
  const job = parseDrawRequest({
    kind: "edit", model: "lite", instruction: "天空改成黃昏",
    image: {data: SMALL_JPEG, mimeType: "image/jpeg"},
  });
  assert.equal(job.model, "gemini-3.1-flash-lite-image");
  assert.equal(job.input[0].type, "text");
  assert.match(job.input[0].text, /修改：天空改成黃昏$/);
  assert.deepEqual(job.input[1],
      {type: "image", mime_type: "image/jpeg", data: SMALL_JPEG});
});

test("不合格的畫圖請求要擋下", () => {
  const parse = (data) => () => parseDrawRequest(data);
  assert.throws(parse({kind: "draw", prompt: "榕樹", model: "pro"}));
  assert.throws(parse({kind: "video", prompt: "榕樹"}));
  assert.throws(parse({kind: "edit", instruction: "改黃昏"}));
  assert.throws(parse({kind: "edit", instruction: "改黃昏",
    image: {data: SMALL_JPEG, mimeType: "image/gif"}}));
  assert.throws(parse({kind: "edit", instruction: "改黃昏",
    image: {data: "A".repeat(6 * 1024 * 1024), mimeType: "image/jpeg"}}));
});

test("回憶畫：插畫風格、人物不畫清楚的長相", () => {
  const job = parseDrawRequest({kind: "memory", prompt: "夏天的海邊，三個人坐在石頭上"});
  assert.equal(job.kind, "memory");
  assert.match(job.input, /^請畫一張溫暖、柔和的回憶插畫/);
  assert.match(job.input, /不要像照片/);
  assert.match(job.input, /不畫清楚的長相/);
  assert.match(job.input, /畫的內容：夏天的海邊，三個人坐在石頭上$/);
});

test("模型白名單只認自己的鍵，constructor、__proto__ 這類繼承來的名字要擋下", () => {
  for (const model of ["constructor", "__proto__", "toString"]) {
    assert.throws(() => parseDrawRequest({kind: "draw", prompt: "榕樹", model}),
        /沒有這個模型/);
  }
});

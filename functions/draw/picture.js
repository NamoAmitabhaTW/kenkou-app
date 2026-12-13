const IMAGE_MODELS = {
  lite: "gemini-3.1-flash-lite-image",
  nb2: "gemini-3.1-flash-image",
};
const DEFAULT_IMAGE_MODEL = "nb2";

const IMAGE_RESPONSE_FORMAT = {
  type: "image",
  mime_type: "image/jpeg",
  aspect_ratio: "1:1",
  image_size: "1K",
};

const MAX_TEXT_LENGTH = 400;
const MAX_IMAGE_BYTES = 4 * 1024 * 1024;
const IMAGE_MIME_TYPES = ["image/jpeg", "image/png"];

const DRAW_STYLE = `請畫一張溫暖、明亮的插畫，給長輩和家人一起欣賞。
風格：柔和的水彩繪本風；主體大、背景單純、顏色鮮明、對比清楚。
畫裡不放任何文字。不畫真實名人，人物畫成一般人的樣子。`;

const EDIT_STYLE = `請照下面的意見修改這張畫。
只改提到的地方，其他保持不變，風格不變，畫裡不放任何文字。`;

const MEMORY_STYLE = `請畫一張溫暖、柔和的回憶插畫，給長輩和家人一起欣賞。
風格：水彩和色鉛筆的繪本風，一看就知道是畫的，不要像照片。
重點放在場景、物品和動作；人物畫小、畫背影或側面，不畫清楚的長相。
畫裡不放任何文字。不畫真實名人。`;

function cleanText(value, field) {
  if (typeof value !== "string") throw new Error(`缺少${field}`);
  const cleaned = value.replace(/[\p{Cc}\p{Cf}]/gu, " ").trim();
  if (!cleaned) throw new Error(`缺少${field}`);
  if ([...cleaned].length > MAX_TEXT_LENGTH) {
    throw new Error(`${field}最多 ${MAX_TEXT_LENGTH} 個字`);
  }
  return cleaned;
}

function parseImage(image) {
  if (!image || typeof image.data !== "string" || !image.data) {
    throw new Error("修圖要附上一張圖");
  }
  if (!IMAGE_MIME_TYPES.includes(image.mimeType)) {
    throw new Error("圖片格式要是 JPEG 或 PNG");
  }
  if (image.data.length * 3 / 4 > MAX_IMAGE_BYTES) {
    throw new Error("圖片太大");
  }
  return {data: image.data, mimeType: image.mimeType};
}

function parseDrawRequest(data) {
  if (!data || typeof data !== "object") throw new Error("缺少畫圖資料");
  const modelId = data.model ?? DEFAULT_IMAGE_MODEL;
  if (!Object.hasOwn(IMAGE_MODELS, modelId)) throw new Error("沒有這個模型");
  const model = IMAGE_MODELS[modelId];

  if (data.kind === "draw") {
    const prompt = cleanText(data.prompt, "畫的內容");
    return {kind: "draw", model, input: `${DRAW_STYLE}\n\n畫的內容：${prompt}`};
  }
  if (data.kind === "memory") {
    const prompt = cleanText(data.prompt, "畫的內容");
    return {kind: "memory", model, input: `${MEMORY_STYLE}\n\n畫的內容：${prompt}`};
  }
  if (data.kind === "edit") {
    const instruction = cleanText(data.instruction, "修改的內容");
    const image = parseImage(data.image);
    return {kind: "edit", model, input: [
      {type: "text", text: `${EDIT_STYLE}\n\n修改：${instruction}`},
      {type: "image", mime_type: image.mimeType, data: image.data},
    ]};
  }
  throw new Error("沒有這種畫圖方式");
}

module.exports = {IMAGE_RESPONSE_FORMAT, cleanText, parseDrawRequest};

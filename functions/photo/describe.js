const PHOTO_MODELS = {
  flash: "gemini-3.8-flash",
  lite: "gemini-3.5-flash-lite",
};
const DEFAULT_MODELS = {memory: "flash", item: "lite", treasure: "lite"};

const THINKING = {flash: "low", lite: "minimal"};

const MAX_IMAGE_BYTES = 4 * 1024 * 1024;
const IMAGE_MIME_TYPES = ["image/jpeg", "image/png"];
const MAX_NOTE_LENGTH = 60;
const MAX_TREASURE_LENGTH = 12;
const MAX_LOOK_LENGTH = 40;

const MEMORY_SCHEMA = {
  type: "object",
  properties: {
    description: {type: "string"},
    first_choice:
      {type: "array", items: {type: "string"}, minItems: 2, maxItems: 2},
    questions:
      {type: "array", items: {type: "string"}, minItems: 3, maxItems: 3},
    ask_family: {type: "string"},
  },
  required: ["description", "first_choice", "questions", "ask_family"],
};

const ITEM_SCHEMA = {
  type: "object",
  properties: {look: {type: "string"}},
  required: ["look"],
};

const TREASURE_SCHEMA = {
  type: "object",
  properties: {
    seen: {type: "string"},
    match: {type: "boolean"},
    clear: {type: "boolean"},
  },
  required: ["seen", "match", "clear"],
};

function cleanNote(value, max, field) {
  if (value === undefined || value === null) return "";
  if (typeof value !== "string") throw new Error(`${field}格式不對`);
  const cleaned = value
      .replace(/[\p{Cc}\p{Cf}]/gu, " ")
      .replace(/[[\]{}<>`#*\\]/g, "")
      .replace(/\s+/g, " ")
      .trim();
  if ([...cleaned].length > max) throw new Error(`${field}最多 ${max} 個字`);
  return cleaned;
}

function parseImage(image) {
  if (!image || typeof image.data !== "string" || !image.data) {
    throw new Error("缺少照片");
  }
  if (!IMAGE_MIME_TYPES.includes(image.mimeType)) {
    throw new Error("照片格式要是 JPEG 或 PNG");
  }
  if (image.data.length * 3 / 4 > MAX_IMAGE_BYTES) throw new Error("照片太大");
  return {data: image.data, mimeType: image.mimeType};
}

function memoryPrompt(note, avoid) {
  return `你在幫一家人準備「我們的好時光」：長輩和家人一起看一張家裡的照片、聊往事。
請看這張照片，用台灣的繁體中文，照指定的 JSON 格式回答：
- description：照片裡看得到的東西，3～5 句：有幾個人、大概的年紀、在做什麼、地方的樣子、季節或天氣、看得出的年代感。
  只寫看得到的；不猜人名、地名、年份；看不清楚的地方就寫「看不太清楚」。
- first_choice：第一題的二選一，兩個好回答的短詞（例如「夏天」「冬天」），要跟照片有關。
- questions：3 個開放式問題，用「什麼時候、在哪裡、跟誰、怎麼、為什麼」開頭，問經驗和感受；
  不能只用「有」「沒有」回答；不問「這是誰？」「這是哪裡？」這種考記憶的問題。
- ask_family：1 個讓長輩問家人的問題，聊以前和現在。
- 每個問題 30 個字以內。
家人的一句話：${note || "（沒有）"}
這次不要聊的人或事（問題不要提到）：${avoid || "（沒有）"}`;
}

function itemPrompt(name) {
  return `你在幫一家人準備「家中尋寶」：家人拍了一個要讓長輩找的寶物。
寶物名稱（家人填的）：${name}
請看這張照片，用台灣的繁體中文，照指定的 JSON 格式回答：
- look：這個寶物的樣子，一句話，25 個字以內：顏色、材質、形狀、特別的地方。
  只寫看得到的；照片裡有好幾樣東西時，寫最像「${name}」的那一樣。`;
}

function treasurePrompt(treasure) {
  return `你在幫一家人玩「家中尋寶」：家人把找到的東西拿到鏡頭前。
這一輪要找的寶物：${treasure}
請看這張畫面，用台灣的繁體中文，照指定的 JSON 格式回答：
- seen：畫面中間最主要的東西是什麼、什麼顏色和樣子，一句話，20 個字以內；看不清楚就寫「看不清楚」。
- match：是不是「${treasure}」；同一類東西就算（例如不同款式的手錶也算）；看不清楚算 false。
- clear：畫面清不清楚；太暗、太模糊、太近或東西不在畫面裡，都是 false。`;
}

function parsePhotoRequest(data) {
  if (!data || typeof data !== "object") throw new Error("缺少照片資料");
  if (!Object.hasOwn(DEFAULT_MODELS, data.kind)) throw new Error("沒有這種看照片的方式");
  const modelKey = data.model ?? DEFAULT_MODELS[data.kind];
  if (!Object.hasOwn(PHOTO_MODELS, modelKey)) throw new Error("沒有這個模型");
  const image = parseImage(data.image);

  let text;
  let schema;
  if (data.kind === "memory") {
    text = memoryPrompt(cleanNote(data.note, MAX_NOTE_LENGTH, "家人的一句話"),
        cleanNote(data.avoid, MAX_NOTE_LENGTH, "不要聊的人或事"));
    schema = MEMORY_SCHEMA;
  } else {
    const treasure = cleanNote(data.treasure, MAX_TREASURE_LENGTH, "寶物名稱");
    if (!treasure) throw new Error("缺少寶物名稱");
    text = data.kind === "item" ?
      itemPrompt(treasure) : treasurePrompt(treasure);
    schema = data.kind === "item" ? ITEM_SCHEMA : TREASURE_SCHEMA;
  }
  return {
    kind: data.kind,
    model: PHOTO_MODELS[modelKey],
    input: [
      {type: "text", text},
      {type: "image", mime_type: image.mimeType, data: image.data},
    ],
    responseFormat: {type: "text", mime_type: "application/json", schema},
    generationConfig: {thinking_level: THINKING[modelKey]},
  };
}

function parsePhotoResult(kind, text) {
  const json = JSON.parse(text ?? "");
  const str = (v) => (typeof v === "string" ? v.trim() : "");
  if (kind === "memory") {
    const firstChoice = Array.isArray(json.first_choice) ?
      json.first_choice.map(str).filter(Boolean) : [];
    const questions = Array.isArray(json.questions) ?
      json.questions.map(str).filter(Boolean) : [];
    if (!str(json.description)) throw new Error("沒有照片描述");
    return {
      description: str(json.description),
      firstChoice: firstChoice.length === 2 ? firstChoice : [],
      questions: questions.slice(0, 3),
      askFamily: str(json.ask_family),
    };
  }
  if (kind === "item") {
    if (!str(json.look)) throw new Error("沒有寶物的樣子");
    return {look: [...str(json.look)].slice(0, MAX_LOOK_LENGTH).join("")};
  }
  if (typeof json.match !== "boolean" || typeof json.clear !== "boolean") {
    throw new Error("沒有判斷結果");
  }
  return {seen: str(json.seen), match: json.match, clear: json.clear};
}

module.exports = {cleanNote, parsePhotoRequest, parsePhotoResult};

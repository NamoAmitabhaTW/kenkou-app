const {VAD_PRESETS, DEFAULT_VAD_PRESET} = require("./presets");

const ACTIVITIES = {
  warmup: {name: "暖身聊天", minutes: 8},
  draw: {name: "一起說畫", minutes: 8},
  memory: {name: "我們的好時光", minutes: 8},
  treasure: {name: "家中尋寶", minutes: 8},
};

const TREASURE_PRESETS = {
  necklace: "項鍊",
  watch: "手錶",
  glasses: "眼鏡架",
  cup: "茶杯",
  fan: "扇子",
  hat: "帽子",
  comb: "梳子",
  remote: "遙控器",
};
const MAX_TREASURES = 2;
const MAX_LOOK_LENGTH = 40;

const UNSAFE_TREASURE_WORDS = [
  "刀", "剪", "針", "藥", "熱水", "開水", "瓦斯", "打火機", "火柴", "插頭",
  "電線", "玻璃",
];

const PHOTO_LIMITS = {
  description: 300, note: 60, avoid: 60, choice: 20, question: 60,
};
const MAX_QUESTIONS = 3;

const WARMUP_TOPICS = {
  rice_cooker: "一台紅色的大同電鍋",
  night_market: "以前逛夜市的回憶",
  festival: "小時候怎麼過年",
};

const DRAW_CHOICES = [
  ["以前的家", "最喜歡去的地方"],
  ["熱鬧的菜市場", "常去的公園"],
  ["過年的時候", "中秋節的晚上"],
  ["小時候玩的遊戲", "小時候吃的點心"],
  ["家裡的廚房", "家門口的院子"],
  ["夏天的海邊", "涼涼的山上"],
  ["最喜歡吃的菜", "常去的小吃攤"],
  ["養過的小動物", "種過的花和菜"],
  ["坐火車出去玩", "騎腳踏車出門"],
  ["熱鬧的夜市", "安靜的鄉下"],
  ["下雨天的家裡", "大太陽的午後"],
  ["一家人吃團圓飯", "跟朋友去郊遊"],
  ["最喜歡的一件衣服", "最喜歡的一雙鞋"],
  ["早上的市場", "傍晚的公園"],
  ["拜拜的廟口", "熱鬧的廟會"],
  ["最難忘的一趟旅行", "最想再去一次的地方"],
];

const MAX_NAME_LENGTH = 12;
const MAX_FAMILY = 6;

function cleanName(value) {
  if (typeof value !== "string") return "";
  const cleaned = value
      .replace(/[\p{Cc}\p{Cf}]/gu, "")
      .replace(/[「」『』[\]{}<>()（）`#*"'\\/:：]/g, "")
      .trim();
  return [...cleaned].length <= MAX_NAME_LENGTH ? cleaned : "";
}

function cleanText(value, max) {
  if (value === undefined || value === null) return "";
  if (typeof value !== "string") return null;
  const cleaned = value
      .replace(/[\p{Cc}\p{Cf}]/gu, " ")
      .replace(/[[\]{}<>`#*\\]/g, "")
      .replace(/\s+/g, " ")
      .trim();
  return [...cleaned].length <= max ? cleaned : null;
}

function parsePhoto(photo) {
  if (!photo || typeof photo !== "object") throw new Error("缺少照片的內容");
  const field = (value, max, name) => {
    const text = cleanText(value, max);
    if (text === null) throw new Error(`${name}最多 ${max} 個字`);
    return text;
  };
  const description =
    field(photo.description, PHOTO_LIMITS.description, "照片的內容");
  if (!description) throw new Error("缺少照片的內容");
  const list = (value, max, name) => (Array.isArray(value) ? value : [])
      .map((item) => field(item, max, name)).filter(Boolean);
  const firstChoice = list(photo.firstChoice, PHOTO_LIMITS.choice, "二選一");
  const questions = list(photo.questions, PHOTO_LIMITS.question, "問題");
  if (questions.length > MAX_QUESTIONS) {
    throw new Error(`問題最多 ${MAX_QUESTIONS} 個`);
  }
  return {
    description,
    note: field(photo.note, PHOTO_LIMITS.note, "家人的一句話"),
    avoid: field(photo.avoid, PHOTO_LIMITS.avoid, "不要聊的人或事"),
    firstChoice: firstChoice.length === 2 ? firstChoice : null,
    questions,
    askFamily: field(photo.askFamily, PHOTO_LIMITS.question, "問家人的問題"),
  };
}

function parseTreasures(treasures) {
  if (!Array.isArray(treasures) || treasures.length < 1 ||
      treasures.length > MAX_TREASURES) {
    throw new Error(`寶物要 1～${MAX_TREASURES} 個`);
  }
  return treasures.map((item) => {
    const look = cleanText(item?.look, MAX_LOOK_LENGTH);
    if (look === null) throw new Error(`寶物的樣子最多 ${MAX_LOOK_LENGTH} 個字`);
    if (item && typeof item.preset === "string") {
      if (!Object.hasOwn(TREASURE_PRESETS, item.preset)) {
        throw new Error("沒有這個寶物");
      }
      return {name: TREASURE_PRESETS[item.preset], look};
    }
    const name = cleanName(item?.name);
    if (!name) throw new Error(`寶物名稱要 1～${MAX_NAME_LENGTH} 個字`);
    if (UNSAFE_TREASURE_WORDS.some((word) => name.includes(word))) {
      throw new Error("請換一個安全、好拿的東西");
    }
    return {name, look};
  });
}

function taipeiToday(now) {
  const date = new Intl.DateTimeFormat("zh-TW", {
    timeZone: "Asia/Taipei", year: "numeric", month: "long",
    day: "numeric", weekday: "long",
  }).format(now);
  const hour = Number(new Intl.DateTimeFormat("en-US", {
    timeZone: "Asia/Taipei", hour: "numeric", hourCycle: "h23",
  }).format(now));
  return `${date} ${dayPeriod(hour)}`;
}

function dayPeriod(hour) {
  if (hour < 5) return "深夜";
  if (hour < 11) return "早上";
  if (hour < 13) return "中午";
  if (hour < 18) return "下午";
  return "晚上";
}

function parseSessionRequest(data, now, random = Math.random) {
  if (!data || typeof data !== "object") throw new Error("缺少活動資料");
  if (!Object.hasOwn(ACTIVITIES, data.activity)) throw new Error("沒有這個活動");
  const activity = ACTIVITIES[data.activity];

  const elderName = cleanName(data.elderName);
  if (!elderName) throw new Error(`長輩暱稱要 1～${MAX_NAME_LENGTH} 個字`);

  const family = Array.isArray(data.familyNames) ? data.familyNames : [];
  if (family.length > MAX_FAMILY) throw new Error(`家人最多 ${MAX_FAMILY} 位`);
  const familyNames = family.map(cleanName);
  if (familyNames.some((name) => !name)) {
    throw new Error(`家人暱稱要 1～${MAX_NAME_LENGTH} 個字`);
  }

  const vadPreset = data.vadPreset ?? DEFAULT_VAD_PRESET;
  if (!Object.hasOwn(VAD_PRESETS, vadPreset)) throw new Error("沒有這組 VAD 設定");

  let topic;
  if (data.activity === "warmup") {
    const topicId = data.topic ?? "rice_cooker";
    if (!Object.hasOwn(WARMUP_TOPICS, topicId)) throw new Error("沒有這個話題");
    topic = WARMUP_TOPICS[topicId];
  }
  const drawChoices = data.activity === "draw" ?
    DRAW_CHOICES[Math.floor(random() * DRAW_CHOICES.length)] : undefined;
  const photo = data.activity === "memory" ? parsePhoto(data.photo) : undefined;
  const treasures = data.activity === "treasure" ?
    parseTreasures(data.treasures) : undefined;

  return {
    activity: data.activity,
    activityName: activity.name,
    minutes: activity.minutes,
    elderName,
    familyNames,
    vadPreset,
    topic,
    drawChoices,
    photo,
    treasures,
    today: taipeiToday(now),
  };
}

module.exports = {DRAW_CHOICES, cleanName, taipeiToday, parseSessionRequest};

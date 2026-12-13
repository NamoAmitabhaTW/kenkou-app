const {Type} = require("@google/genai");
const {buildSystemInstruction} = require("./prompts");
const {VAD_PRESETS} = require("./presets");

const LIVE_MODEL = "gemini-3.8-live";

const LIVE_VOICE = "Autonoe";

const END_ACTIVITY = {
  name: "end_activity",
  behavior: "NON_BLOCKING",
  description: "結束這場活動。Invocation Condition: 只在你說完結尾、" +
    "祝大家平平安安、說完再見之後呼叫一次。",
};

const DRAW_PICTURE = {
  name: "draw_picture",
  description: "把大家確認好的內容畫成一張圖。Invocation Condition: " +
    "只在你問過「要開始畫了嗎？」而且有人明確同意" +
    "（或收到「[App] 家人按了開始畫」）之後呼叫；" +
    "大家還在補充內容時不要呼叫；" +
    "「可以再修改嗎？」這類問句或想再改的話，不是同意；一次活動只呼叫一次。",
  parameters: {
    type: Type.OBJECT,
    properties: {
      prompt: {
        type: Type.STRING,
        description: "畫的內容，繁體中文：人物、地點、在做什麼、顏色、天氣、" +
          "畫面安排；不寫真實名人的名字",
      },
      title: {
        type: Type.STRING,
        description: "這張畫的標題，繁體中文，10 個字以內",
      },
      summary: {
        type: Type.STRING,
        description: "一句話說明畫的內容，繁體中文",
      },
    },
    required: ["prompt", "title", "summary"],
  },
};

const EDIT_PICTURE = {
  name: "edit_picture",
  description: "照大家的意見修改剛畫好的圖。Invocation Condition: " +
    "只在 draw_picture 完成後、有人說要改哪裡、你複述確認之後呼叫；" +
    "一次活動最多 2 次。",
  parameters: {
    type: Type.OBJECT,
    properties: {
      instruction: {
        type: Type.STRING,
        description: "要怎麼改，繁體中文；只寫要改的地方，其他保持不變",
      },
      change: {
        type: Type.STRING,
        description: "一句話說明改了什麼，繁體中文",
      },
    },
    required: ["instruction", "change"],
  },
};

const MAKE_MEMORY_CARD = {
  name: "make_memory_card",
  description: "把今天聊到的故事做成一張好時光卡片。Invocation Condition: " +
    "只在你問過「要把今天的故事做成一張好時光卡片嗎？」" +
    "而且有人明確同意之後呼叫；想改或補充的話不是同意；一場只呼叫一次。",
  parameters: {
    type: Type.OBJECT,
    properties: {
      title: {
        type: Type.STRING,
        description: "你建議的標題，繁體中文，12 個字以內；" +
          "卡片先不放標題，請大家取名字，大家沒取時才用這個",
      },
      story: {
        type: Type.STRING,
        description: "今天的故事，繁體中文，三到四句、120 個字以內；" +
          "只寫今天大家說過的事，不加沒說過的細節；叫大家用今天的暱稱",
      },
      scene: {
        type: Type.STRING,
        description: "插畫要畫的一幕，繁體中文：場景、物品、在做什麼、" +
          "季節和天氣、顏色；人物畫小或畫背影；不寫真實名人的名字",
      },
    },
    required: ["title", "story", "scene"],
  },
};

const MARK_FOUND = {
  name: "mark_found",
  description: "記下找到了寶物。Invocation Condition: 只在收到" +
    "「[App] 家人按了給平安看」、看過畫面、確定是這一輪的寶物之後呼叫；" +
    "每個寶物只呼叫一次。",
  parameters: {
    type: Type.OBJECT,
    properties: {
      number: {
        type: Type.INTEGER,
        description: "第幾個寶物（1 或 2）",
      },
      seen: {
        type: Type.STRING,
        description: "一句話說你在畫面上看到的寶物，繁體中文",
      },
    },
    required: ["number", "seen"],
  },
};

const SET_CARD_TITLE = {
  name: "set_card_title",
  description: "把大家取、長輩選好的名字放進好時光卡片的標題。Invocation Condition: " +
    "只在 make_memory_card 做好之後、長輩選好名字、你說出「那今天的故事就叫…」之後呼叫。",
  parameters: {
    type: Type.OBJECT,
    properties: {
      title: {
        type: Type.STRING,
        description: "大家取、長輩選的名字，照大家說的字，12 個字以內",
      },
    },
    required: ["title"],
  },
};

const TOOLS = {
  warmup: [END_ACTIVITY],
  draw: [DRAW_PICTURE, EDIT_PICTURE, END_ACTIVITY],
  memory: [MAKE_MEMORY_CARD, SET_CARD_TITLE, END_ACTIVITY],
  treasure: [MARK_FOUND, END_ACTIVITY],
};

function buildLiveConstraints(session) {
  const vad = VAD_PRESETS[session.vadPreset];
  const config = {
    responseModalities: ["AUDIO"],
    speechConfig: {voiceConfig: {prebuiltVoiceConfig: {voiceName: LIVE_VOICE}}},
    systemInstruction: buildSystemInstruction(session),
    outputAudioTranscription: {},
    tools: [{functionDeclarations: TOOLS[session.activity]}],
  };
  config.realtimeInputConfig = {activityHandling: "NO_INTERRUPTION"};
  if (vad) {
    config.realtimeInputConfig.automaticActivityDetection = {...vad};
  }
  return {model: LIVE_MODEL, config};
}

function tokenTimes(now, minutes) {
  const at = (ms) => new Date(now.getTime() + ms).toISOString();
  return {
    expireTime: at((minutes + 5) * 60 * 1000),
    newSessionExpireTime: at(60 * 1000),
  };
}

module.exports = {LIVE_MODEL, buildLiveConstraints, tokenTimes};

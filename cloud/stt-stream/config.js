"use strict";

const EXERCISE_TYPES = Object.freeze({
  pa: "syllable", pa_8: "syllable", ta: "syllable", ta_8: "syllable",
  ka: "syllable", ka_8: "syllable", la: "syllable", la_8: "syllable",
  patakala: "syllable", patakala_2: "syllable",
  tongue_four_ten: "tongue_twister", tongue_grapes: "tongue_twister",
  tongue_north: "tongue_twister",
});
const ADAPTATION_PHRASES = Object.freeze({
  syllable: Object.freeze(["怕", "踏", "卡", "啦"]),
  tongue_twister: Object.freeze(["葡萄", "葡萄皮", "標兵", "炮兵", "北坡"]),
});
const SUPPORTED_PROVIDERS = Object.freeze(["chirp_3", "google_v1_default"]);

function recognitionRequest(projectId, exerciseId, adaptation, provider = "chirp_3") {
  if (!Object.hasOwn(EXERCISE_TYPES, exerciseId)) {
    throw new Error("Unknown exercise");
  }
  if (!SUPPORTED_PROVIDERS.includes(provider)) throw new Error("Unknown provider");
  if (provider === "google_v1_default") {
    const config = {
      encoding: "LINEAR16", sampleRateHertz: 16000, audioChannelCount: 1,
      languageCode: "cmn-Hant-TW", model: "default",
      enableAutomaticPunctuation: true,
    };
    if (adaptation) {
      config.speechContexts = [{
        phrases: [...ADAPTATION_PHRASES[EXERCISE_TYPES[exerciseId]]],
      }];
    }
    return {streamingConfig: {config, interimResults: true, singleUtterance: false}};
  }
  const config = {
    model: "chirp_3", languageCodes: ["cmn-Hant-TW"],
    explicitDecodingConfig: {
      encoding: "LINEAR16", sampleRateHertz: 16000, audioChannelCount: 1,
    },
    features: {enableAutomaticPunctuation: false},
  };
  if (adaptation) {
    config.adaptation = {phraseSets: [{inlinePhraseSet: {
      phrases: ADAPTATION_PHRASES[EXERCISE_TYPES[exerciseId]]
          .map((value) => ({value})),
    }}]};
  }
  return {
    recognizer: `projects/${projectId}/locations/us/recognizers/_`,
    streamingConfig: {
      config,
      streamingFeatures: {
        interimResults: true,
        enableVoiceActivityEvents: true,
        endpointingSensitivity: "ENDPOINTING_SENSITIVITY_STANDARD",
      },
    },
  };
}

module.exports = {EXERCISE_TYPES, ADAPTATION_PHRASES, SUPPORTED_PROVIDERS,
  recognitionRequest};

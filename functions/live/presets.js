const low = (ms) =>
  ({silenceDurationMs: ms, endOfSpeechSensitivity: "END_SENSITIVITY_LOW"});
const VAD_PRESETS = {
  "default": null,
  "low800": low(800),
  "low1200": low(1200),
  "low1500": low(1500),
  "low2000": low(2000),
};
const DEFAULT_VAD_PRESET = "low1200";

module.exports = {VAD_PRESETS, DEFAULT_VAD_PRESET};

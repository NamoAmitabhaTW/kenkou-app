enum PinganPose {
  listen,

  talk,

  draw,

  wave;

  static const greetingTime = Duration(seconds: 4);

  static const assetAspectRatio = 443 / 600;

  String get asset => 'assets/ai/pingan_$name.png';

  static PinganPose of({
    required bool drawing,
    required bool speaking,
    required bool greeting,
    required bool closing,
    required bool ended,
  }) {
    if (drawing) return draw;
    if (ended || greeting) return wave;
    if (speaking) return closing ? wave : talk;
    return listen;
  }
}

enum BodyMove {
  headUp('抬頭'),
  headDown('低頭'),
  turnLeft('頭轉左'),
  turnRight('頭轉右'),
  shrug('聳肩'),
  raiseLeft('舉左手'),
  raiseRight('舉右手'),
  raiseBoth('雙手舉高高'),
  armsOpen('張開雙臂'),
  clap('拍手'),
  handsOnShoulders('雙手摸肩膀'),
  leanLeft('身體往左彎'),
  leanRight('身體往右彎');

  const BodyMove(this.label);

  final String label;
}

String chineseNumeral(int number) {
  const digits = ['零', '一', '二', '三', '四', '五', '六', '七', '八', '九'];
  if (number < 0) return '$number';
  if (number < 10) return digits[number];
  if (number > 99) return '$number';

  final tens = number ~/ 10;
  final ones = number % 10;
  final tensPart = tens == 1 ? '十' : '${digits[tens]}十';
  return ones == 0 ? tensPart : '$tensPart${digits[ones]}';
}

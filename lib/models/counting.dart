/// "1 client", "5 clienți", "25 de clienți": Romanian puts "de" before the
/// noun for 0 and for numbers ending in 00 or 20-99.
String countLabel(int count, String one, String many) {
  if (count == 1) return '1 $one';
  final last = count % 100;
  final de = count >= 20 && (last == 0 || last >= 20);
  return '$count ${de ? 'de ' : ''}$many';
}

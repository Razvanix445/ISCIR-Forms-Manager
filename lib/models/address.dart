/// A street address split into the parts the service contract prints.
typedef AddressParts = ({String street, String number, String block, String apartment});

/// Splits an address typed as one line ("Str. Lungă nr. 5, bl. A, ap. 3"),
/// as clients were saved before the separate fields existed. Only clearly
/// marked parts (or a short number at the very end) are taken out; anything
/// else stays in the street.
AddressParts splitAddress(String raw) {
  var rest = raw.trim();
  String take(String pattern) {
    final m = RegExp(pattern, caseSensitive: false).firstMatch(rest);
    if (m == null) return '';
    final value = m.group(1)!;
    rest = rest.replaceRange(m.start, m.end, '');
    return value;
  }

  final apartment = take(r'[,\s]*\b(?:apartamentul|apartament|apt|ap)(?:\.\s*|\s+)(\d+[A-Za-z]?)\b');
  final block = take(r'[,\s]*\b(?:blocul|bloc|bl)(?:\.\s*|\s+)([A-Za-z0-9/-]{1,6})\b');
  var number = take(r'[,\s]*\b(?:numărul|număr|numar|nr)(?:\.\s*|\s*)(\d+[A-Za-z]?)\b');
  rest = rest.replaceFirst(RegExp(r'[\s,]+$'), '');
  if (number.isEmpty) {
    final m = RegExp(r'^(.*[A-Za-zĂÂÎȘȚăâîșțŞŢşţ.])[\s,]+(\d{1,3}[A-Za-z]?)$').firstMatch(rest);
    if (m != null) {
      rest = m.group(1)!;
      number = m.group(2)!;
    }
  }
  return (street: rest.trim(), number: number, block: block, apartment: apartment);
}

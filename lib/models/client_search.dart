import 'client.dart';

/// Lower case and without Romanian diacritics, so "brasov" finds "Brașov".
String searchKey(String text) {
  const plain = {'ă': 'a', 'â': 'a', 'î': 'i', 'ș': 's', 'ş': 's', 'ț': 't', 'ţ': 't'};
  return text.toLowerCase().split('').map((c) => plain[c] ?? c).join();
}

bool clientMatches(Client c, String query) {
  final wanted = searchKey(query.trim());
  if (wanted.isEmpty) return true;
  return [
    '${c.firstName} ${c.lastName}',
    '${c.lastName} ${c.firstName}',
    c.email,
    c.phone,
    c.address,
    c.fullStreet,
    c.county,
    c.holder,
    c.cif,
    c.representative,
    c.apparatusManufacturer,
    c.apparatusModel,
    c.apparatusSerial,
  ].any((value) => searchKey(value).contains(wanted));
}

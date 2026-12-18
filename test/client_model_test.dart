import 'package:flutter_test/flutter_test.dart';
import 'package:iscir_forms_app/models/client.dart';

Client _client({String cif = '', String representative = ''}) => Client(
      id: '7',
      firstName: 'Ion',
      lastName: 'Popescu',
      email: 'ion@mail.ro',
      address: 'Baia Mare',
      street: 'Str. Florilor 3',
      phone: '0722',
      installationLocation: 'Bucătărie',
      holder: 'Ion Popescu',
      cif: cif,
      representative: representative,
      createdAt: DateTime(2025, 3, 1, 10),
      updatedAt: DateTime(2025, 3, 2, 11),
    );

Map<String, dynamic> _oldMap() => {
      'id': 7,
      'first_name': 'Ion',
      'last_name': 'Popescu',
      'email': 'ion@mail.ro',
      'address': 'Baia Mare',
      'street': 'Str. Florilor 3',
      'phone': '0722',
      'installation_location': 'Bucătărie',
      'holder': 'Ion Popescu',
      'created_at': '2025-03-01T10:00:00.000',
      'updated_at': '2025-03-02T11:00:00.000',
    };

void main() {
  group('defaults', () {
    test('cif and representative are optional and default to empty', () {
      final c = _client();
      expect(c.cif, '');
      expect(c.representative, '');
    });
  });

  group('fromMap with OLD data (no cif / representative)', () {
    test('old SQLite row / old Firestore document loads with empty values', () {
      final c = Client.fromMap(_oldMap());
      expect(c.cif, '');
      expect(c.representative, '');
      expect(c.firstName, 'Ion');
      expect(c.id, '7');
    });

    test('null values are treated as empty', () {
      final c = Client.fromMap({..._oldMap(), 'cif': null, 'representative': null});
      expect(c.cif, '');
      expect(c.representative, '');
    });

    test('a numeric cif coming from the cloud is converted to text', () {
      final c = Client.fromMap({..._oldMap(), 'cif': 12345678});
      expect(c.cif, '12345678');
    });

    test('Firestore document ids (strings) work like local ids', () {
      final c = Client.fromMap({..._oldMap(), 'id': 'AbC123xyz'});
      expect(c.id, 'AbC123xyz');
    });
  });

  group('toMap / fromMap round trip', () {
    test('keeps the new fields', () {
      final back = Client.fromMap(_client(cif: 'RO123', representative: 'Vasile').toMap());
      expect(back.cif, 'RO123');
      expect(back.representative, 'Vasile');
    });

    test('toMap writes the keys expected by SQLite and Firestore', () {
      final m = _client(cif: 'RO123', representative: 'Vasile').toMap();
      expect(m['cif'], 'RO123');
      expect(m['representative'], 'Vasile');
      // empty values are still written so a cleared field can be cleared in the cloud
      final empty = _client().toMap();
      expect(empty.containsKey('cif'), isTrue);
      expect(empty['cif'], '');
    });

    test('diacritics and spaces survive', () {
      final back = Client.fromMap(_client(representative: 'Ștefan Țurcanu').toMap());
      expect(back.representative, 'Ștefan Țurcanu');
    });
  });

  group('copyWith', () {
    test('changes only what is asked', () {
      final c = _client(cif: 'RO1', representative: 'A');
      final d = c.copyWith(cif: 'RO2');
      expect(d.cif, 'RO2');
      expect(d.representative, 'A');
      expect(d.firstName, c.firstName);
      expect(d.id, c.id);
    });

    test('can clear a value by passing an empty string', () {
      final d = _client(cif: 'RO1').copyWith(cif: '');
      expect(d.cif, '');
    });

    test('untouched copy keeps the new fields', () {
      final d = _client(cif: 'RO1', representative: 'A').copyWith(firstName: 'Alt');
      expect(d.cif, 'RO1');
      expect(d.representative, 'A');
    });
  });
}

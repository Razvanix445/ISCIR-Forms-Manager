import 'package:flutter_test/flutter_test.dart';
import 'package:iscir_forms_app/models/client.dart';
import 'package:iscir_forms_app/screens/forms/widgets/modern_form_widgets.dart';

Client _client({String eff = '', String pressure = '', String air = '', String feed = ''}) => Client(
      firstName: 'Ion',
      lastName: 'Test',
      email: '',
      address: '',
      street: '',
      phone: '',
      installationLocation: '',
      holder: '',
      apparatusManufacturer: 'Vaillant',
      apparatusEfficiency: eff,
      apparatusPressure: pressure,
      apparatusAir: air,
      apparatusFeed: feed,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );

void main() {
  group('client apparatus has the same inputs as the VTP form', () {
    test('efficiency, pressure, air and feed travel to the VTP field names', () {
      final data = _client(eff: '92', pressure: '3', air: 'insuflat', feed: 'manuala').apparatusFormData;
      expect(data['randament'], '92');
      expect(data['presiune_nominala'], '3');
      expect(data['cu_aer'], 'insuflat');
      expect(data['cu_alimentare'], 'manuala');
    });

    test('values left empty do not override the VTP defaults', () {
      final data = _client().apparatusFormData;
      expect(data.containsKey('cu_aer'), isFalse);
      expect(data.containsKey('cu_alimentare'), isFalse);
      expect(data.containsKey('randament'), isFalse);
    });

    test('they survive the database / cloud round trip', () {
      final back = Client.fromMap({..._client(eff: '92', pressure: '3', air: 'aspirat', feed: 'automata').toMap(), 'id': '1'});
      expect(back.apparatusEfficiency, '92');
      expect(back.apparatusPressure, '3');
      expect(back.apparatusAir, 'aspirat');
      expect(back.apparatusFeed, 'automata');
    });

    test('old rows without the new columns load as empty', () {
      final old = _client().toMap()..removeWhere((k, _) => ['apparatus_efficiency', 'apparatus_pressure', 'apparatus_air', 'apparatus_feed'].contains(k));
      final back = Client.fromMap({...old, 'id': '1'});
      expect(back.apparatusEfficiency, '');
      expect(back.apparatusAir, '');
    });

    test('copyWith changes only what is given', () {
      final c = _client(eff: '90').copyWith(apparatusPressure: '2');
      expect(c.apparatusEfficiency, '90');
      expect(c.apparatusPressure, '2');
    });
  });

  group('manufacturer list', () {
    test('a known maker selects itself', () {
      final p = splitManufacturer('Vaillant');
      expect(p.selected, 'Vaillant');
      expect(p.custom, '');
    });

    test('an unknown maker is "Altul" and keeps its text', () {
      final p = splitManufacturer('Termet');
      expect(p.selected, kOtherOption);
      expect(p.custom, 'Termet');
    });

    test('empty means nothing selected', () {
      expect(splitManufacturer('').selected, isNull);
      expect(splitManufacturer('   ').selected, isNull);
    });

    test('the word Altul alone has no custom text', () {
      final p = splitManufacturer('Altul');
      expect(p.selected, kOtherOption);
      expect(p.custom, '');
    });

    test('every maker offered in the VTP form is in the shared list', () {
      for (final m in ['Ariston', 'Baxi', 'Beretta', 'Bosch', 'Buderus', 'Chaffoteaux', 'Ferroli', 'Immergas',
        'Junkers', 'Motan', 'Protherm', 'Riello', 'Saunier Duval', 'Vaillant', 'Viessmann', 'Westen', 'Wolf']) {
        expect(kBoilerManufacturers, contains(m));
      }
      expect(kBoilerManufacturers.last, kOtherOption);
    });
  });
}

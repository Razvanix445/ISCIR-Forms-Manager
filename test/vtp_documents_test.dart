import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:iscir_forms_app/models/client.dart';
import 'package:iscir_forms_app/models/form.dart';
import 'package:iscir_forms_app/models/form_flags.dart';
import 'package:iscir_forms_app/pdf/vtp_documents.dart';

final _t0 = DateTime(2026, 12, 18);

Client _client({String holder = 'ZZ_TEST SRL', String street = 'Str. Test 1'}) => Client(
      firstName: 'Ion',
      lastName: 'Popescu',
      email: '',
      address: 'Baia Mare',
      street: street,
      phone: '0722000111',
      installationLocation: '',
      holder: holder,
      createdAt: _t0,
      updatedAt: _t0,
    );

ISCIRForm _form({String number = '44'}) => ISCIRForm(
      id: '1',
      clientId: '1',
      reportNumber: number,
      reportDate: DateTime(2026, 3, 5),
      createdAt: _t0,
      updatedAt: _t0,
    );

final _data = <String, dynamic>{
  'report_no': '45',
  'today_date': '18.12.2026',
  'producator': 'Vaillant',
  'model': 'ecoTEC Plus',
  'serie_an_fabricatie': 'SN778/2019',
  'tip': 'C12',
  'putere': '24',
  'tip_combustibil': 'gaz',
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('formFlag', () {
    test('real bools and the text stored in the database', () {
      expect(formFlag(true), isTrue);
      expect(formFlag('true'), isTrue);
      expect(formFlag('TRUE'), isTrue);
      expect(formFlag(false), isFalse);
      expect(formFlag('false'), isFalse);
      expect(formFlag(null), isFalse);
      expect(formFlag(''), isFalse);
      expect(formFlag('da'), isFalse);
    });
  });

  group('when the extra documents are produced', () {
    test('only for "Admiterea funcționării" (bool or stored text)', () {
      expect(VtpDocuments.includesInstallationDocuments({'operatia_admitere': true}), isTrue);
      expect(VtpDocuments.includesInstallationDocuments({'operatia_admitere': 'true'}), isTrue);
      expect(VtpDocuments.includesInstallationDocuments({'operatia_admitere': false}), isFalse);
      expect(VtpDocuments.includesInstallationDocuments({'operatia_admitere': 'false'}), isFalse);
      expect(VtpDocuments.includesInstallationDocuments({'operatia_vtp': true}), isFalse);
      expect(VtpDocuments.includesInstallationDocuments({}), isFalse);
    });
  });

  group('numbering', () {
    test('the VTP number typed in the form wins', () {
      expect(VtpDocuments.number(_form(number: '44'), _data), '45');
    });

    test('falls back to the stored report number', () {
      expect(VtpDocuments.number(_form(number: '44'), {}), '44');
      expect(VtpDocuments.number(_form(number: '44'), {'report_no': '  '}), '44');
    });
  });

  group('livret values', () {
    test('uses the apparatus, client data and the VTP number', () {
      final v = VtpDocuments.livretValues(_form(), _client(), {..._data, 'randament': '92', 'presiune_nominala': '3'});
      expect(v['nr'], '45');
      expect(v['producator'], 'Vaillant');
      expect(v['tip'], 'C12');
      expect(v['model'], 'ecoTEC Plus');
      expect(v['serie'], 'SN778/2019');
      expect(v['combustibil'], 'gaz');
      expect(v['putere'], '24');
      expect(v['randament'], '92');
      expect(v['presiune'], '3');
      expect(v['fluid'], 'apă');
      expect(v['beneficiar'], 'ZZ_TEST SRL');
      expect(v['adresa'], 'Baia Mare, Str. Test 1');
      expect(v['telefon'], '0722000111');
    });

    test('randament and presiune stay empty when not filled in', () {
      final v = VtpDocuments.livretValues(_form(), _client(), _data);
      expect(v['randament'], '');
      expect(v['presiune'], '');
      expect(v['fluid'], 'apă', reason: 'fluid is always water');
    });

    test('beneficiary falls back to the client name when there is no holder', () {
      expect(VtpDocuments.livretValues(_form(), _client(holder: ''), _data)['beneficiar'], 'Ion Popescu');
      expect(VtpDocuments.livretValues(_form(), _client(holder: '   '), _data)['beneficiar'], 'Ion Popescu');
    });

    test('address without street has no dangling comma', () {
      expect(VtpDocuments.livretValues(_form(), _client(street: ''), _data)['adresa'], 'Baia Mare');
    });

    test('works with no apparatus data at all', () {
      final v = VtpDocuments.livretValues(_form(), _client(), {});
      expect(v['nr'], '44');
      expect(v['producator'], '');
      expect(v['serie'], '');
    });
  });

  group('declaration values', () {
    test('apparatus line, number, place/date and the RSL person', () {
      final v = VtpDocuments.declaratieValues(_form(), _client(), _data);
      expect(v['nr'], '45');
      expect(v['aparat'], 'Vaillant ecoTEC Plus / C12 / SN778/2019');
      expect(v['locul_data'], 'Gardani, 18.12.2026');
      expect(v['personal_rsl'], 'Călăuz Adrian');
    });

    test('missing apparatus parts are skipped, not shown as blanks', () {
      expect(VtpDocuments.apparatusLine({'producator': 'Bosch'}), 'Bosch');
      expect(VtpDocuments.apparatusLine({'tip': 'C12', 'serie_an_fabricatie': 'S1'}), 'C12 / S1');
      expect(VtpDocuments.apparatusLine({}), '');
    });

    test('date falls back to the report date when there is no today_date', () {
      final v = VtpDocuments.declaratieValues(_form(), _client(), {});
      expect(v['locul_data'], 'Gardani, 05.03.2026');
    });
  });

  group('beneficiary signature', () {
    final png = base64Encode(Uint8List.fromList([1, 2, 3, 4]));

    test('is taken from the VTP signatures (JSON text)', () {
      final s = VtpDocuments.beneficiarySignature({
        'page5_signatures': json.encode({'semnatura_utilizator': png}),
      });
      expect(s['semnatura_beneficiar'], Uint8List.fromList([1, 2, 3, 4]));
    });

    test('also accepts an already decoded map', () {
      final s = VtpDocuments.beneficiarySignature({
        'page5_signatures': {'semnatura_utilizator': png},
      });
      expect(s, isNotEmpty);
    });

    test('no signature, bad JSON or empty value give nothing', () {
      expect(VtpDocuments.beneficiarySignature({}), isEmpty);
      expect(VtpDocuments.beneficiarySignature({'page5_signatures': 'not json'}), isEmpty);
      expect(VtpDocuments.beneficiarySignature({'page5_signatures': json.encode({'semnatura_utilizator': ''})}), isEmpty);
      expect(VtpDocuments.beneficiarySignature({'page5_signatures': json.encode({'semnatura_rsl': png})}), isEmpty);
    });
  });

  group('rendering', () {
    test('livret and declaration are valid PDFs with sensible file names', () async {
      final livret = await VtpDocuments.livret(_form(), _client(), _data);
      final decl = await VtpDocuments.declaratieInstalare(_form(), _client(), _data);
      for (final d in [livret, decl]) {
        expect(String.fromCharCodes(d.bytes.sublist(0, 5)), '%PDF-');
        expect(d.fileName, endsWith('.pdf'));
        expect(d.fileName, isNot(contains(' ')));
      }
      expect(livret.fileName, 'Livret_Ion_Popescu_45.pdf');
      expect(decl.fileName, 'DeclaratieInstalare_Ion_Popescu_45.pdf');
      expect(livret.label, 'Livret');
    });

    test('a number with a slash cannot break the file name', () async {
      final d = await VtpDocuments.livret(_form(number: '1/2026'), _client(), {});
      expect(d.fileName, 'Livret_Ion_Popescu_1_2026.pdf');
    });
  });
}

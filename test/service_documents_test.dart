import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:iscir_forms_app/models/client.dart';
import 'package:iscir_forms_app/models/form.dart';
import 'package:iscir_forms_app/pdf/service_documents.dart';

final _t0 = DateTime(2026, 12, 18);

Client _client({String holder = '', String cif = 'RO123', String rep = 'Vasile Rep'}) => Client(
      firstName: 'Ion',
      lastName: 'Popescu',
      email: '',
      address: 'Baia Mare',
      street: 'Str. Test 1',
      phone: '0722',
      installationLocation: '',
      holder: holder,
      cif: cif,
      representative: rep,
      createdAt: _t0,
      updatedAt: _t0,
    );

ISCIRForm _form({String number = '7'}) => ISCIRForm(
      id: '1',
      clientId: '1',
      formType: FormType.service,
      reportNumber: number,
      reportDate: DateTime(2026, 3, 5),
      createdAt: _t0,
      updatedAt: _t0,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  declarationTests();

  group('contract values', () {
    test('a new contract takes what the client has and leaves the rest blank', () {
      final v = ServiceDocuments.contractValues(_form(), _client(), {});
      expect(v['contract_nr'], '7');
      expect(v['data'], '05.03.2026');
      expect(v['beneficiar_nume'], 'Ion Popescu');
      expect(v['beneficiar_localitate'], 'Baia Mare');
      expect(v['strada'], 'Str. Test');
      expect(v['nr'], '1', reason: 'split from the one-line address');
      expect(v['cif'], 'RO123');
      expect(v['reprezentant'], 'Vasile Rep');
      expect(v['buletin_seria'], '');
      expect(v['buletin_numar'], '');
      expect(v['judet'], '');
      expect(v['garantie_luni'], '');
    });

    test('the holder is the beneficiary when the client has one', () {
      expect(ServiceDocuments.contractValues(_form(), _client(holder: 'ZZ SRL'), {})['beneficiar_nume'], 'ZZ SRL');
    });

    test('client data wins; an old contract only fills what the client lacks', () {
      final v = ServiceDocuments.contractValues(_form(), _client(), {
        'beneficiar_nume': 'Alt Nume',
        'cif': '',
        'buletin_seria': 'MM',
        'report_no': '12',
        'data': '01.02.2027',
      });
      expect(v['beneficiar_nume'], 'Ion Popescu');
      expect(v['cif'], 'RO123');
      expect(v['buletin_seria'], 'MM');
      expect(v['contract_nr'], '12');
      expect(v['data'], '01.02.2027');
    });

    test('blank typed number falls back to the stored one', () {
      expect(ServiceDocuments.number(_form(number: '9'), {'report_no': ' '}), '9');
    });
  });

  group('signature', () {
    test('decoded from the stored base64 text', () {
      final s = ServiceDocuments.beneficiarySignature({'semnatura_beneficiar': base64Encode([9, 8, 7])});
      expect(s['semnatura_beneficiar'], Uint8List.fromList([9, 8, 7]));
    });

    test('missing, empty or broken gives nothing', () {
      expect(ServiceDocuments.beneficiarySignature({}), isEmpty);
      expect(ServiceDocuments.beneficiarySignature({'semnatura_beneficiar': ''}), isEmpty);
      expect(ServiceDocuments.beneficiarySignature({'semnatura_beneficiar': '%%%'}), isEmpty);
    });
  });

  test('the contract renders as a PDF with a safe file name', () async {
    final docs = await ServiceDocuments.build(form: _form(number: '1/2'), client: _client(), formData: {});
    expect(docs.map((d) => d.label), ['Contract', 'Anexa 1', 'Declarație reparare']);
    expect(String.fromCharCodes(docs.first.bytes.sublist(0, 5)), '%PDF-');
    expect(docs.first.fileName, 'Contract_Ion_Popescu_1_2.pdf');
  });
}

void declarationTests() {
  group('repair declaration', () {
    test('uses the contract number, the client apparatus and the RSL person', () {
      final c = _client().copyWith(
        apparatusManufacturer: 'Vaillant',
        apparatusModel: 'ecoTEC',
        apparatusType: 'C12',
        apparatusSerial: 'SN1',
      );
      final v = ServiceDocuments.declaratieValues(_form(number: '7'), c, {});
      expect(v['nr'], '7');
      expect(v['aparat'], 'Vaillant ecoTEC / C12 / SN1');
      expect(v['locul_data'], 'Gardani, 05.03.2026');
      expect(v['personal_rsl'], 'Călăuz Adrian');
    });

    test('the client apparatus wins over what an old contract had typed', () {
      final c = _client().copyWith(apparatusManufacturer: 'Vaillant');
      expect(ServiceDocuments.declaratieValues(_form(), c, {'aparat_reparat': 'Bosch X'})['aparat'], 'Vaillant');
      expect(ServiceDocuments.declaratieValues(_form(), _client(), {'aparat_reparat': 'Bosch X'})['aparat'], 'Bosch X');
    });

    test('no apparatus data gives an empty line, not an error', () {
      expect(ServiceDocuments.declaratieValues(_form(), _client(), {})['aparat'], '');
    });
  });
}

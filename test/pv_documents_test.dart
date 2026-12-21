import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:iscir_forms_app/models/client.dart';
import 'package:iscir_forms_app/models/form.dart';
import 'package:iscir_forms_app/pdf/pv_documents.dart';
import 'package:iscir_forms_app/pdf/template_pdf.dart';

final _t0 = DateTime(2026, 12, 18);

Client _client() => Client(
      firstName: 'Ion',
      lastName: 'Popescu',
      email: '',
      address: 'Baia Mare',
      street: 'Str. Test 1',
      phone: '0722',
      installationLocation: '',
      holder: '',
      apparatusManufacturer: 'Vaillant',
      apparatusModel: 'ecoTEC',
      apparatusSerial: 'SN1',
      createdAt: _t0,
      updatedAt: _t0,
    );

ISCIRForm _form({String number = '3'}) => ISCIRForm(
      id: '1',
      clientId: '1',
      formType: FormType.pvConstatare,
      reportNumber: number,
      reportDate: DateTime(2026, 3, 5),
      createdAt: _t0,
      updatedAt: _t0,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a new PV starts with the client and apparatus data', () {
    final v = PvDocuments.values(_form(), _client(), {});
    expect(v['nr_data'], '3 / 05.03.2026');
    expect(v['nume'], 'Ion Popescu');
    expect(v['locatia'], 'Baia Mare, Str. Test 1');
    expect(v['telefon'], '0722');
    expect(v['marca'], 'Vaillant');
    expect(v['model'], 'ecoTEC');
    expect(v['serie'], 'SN1');
    expect(v.containsKey('total_pret'), isFalse);
  });

  test('client data wins; an old PV only fills what the client lacks', () {
    final old = {'nume': 'Altcineva', 'marca': 'Veche', 'report_no': '9', 'data': '01.01.2027'};
    final v = PvDocuments.values(_form(), _client(), old);
    expect(v['nume'], PvDocuments.clientDefaults(_client())['nume']);
    expect(v['nr_data'], '9 / 01.01.2027');
    final bare = _client().copyWith(apparatusManufacturer: '');
    expect(PvDocuments.values(_form(), bare, old)['marca'], 'Veche');
  });

  group('deviz', () {
    test('total adds up to three items and the labor', () {
      final d = {'deviz_1_pret': '100', 'deviz_2_pret': '50,5', 'deviz_3_pret': '', 'manopera_pret': '200'};
      expect(PvDocuments.devizTotal(d), 350.5);
      final v = PvDocuments.values(_form(), _client(), d);
      expect(v['deviz_1_pret'], '100 lei');
      expect(v['deviz_2_pret'], '50,50 lei');
      expect(v.containsKey('deviz_3_pret'), isFalse);
      expect(v['manopera_pret'], '200 lei');
      expect(v['total_pret'], '350,50 lei');
    });

    test('junk and negative prices count as zero', () {
      expect(PvDocuments.devizTotal({'deviz_1_pret': 'abc', 'deviz_2_pret': '-5'}), 0);
    });

    test('descriptions are copied', () {
      final v = PvDocuments.values(_form(), _client(), {'deviz_2_desc': 'Pompa'});
      expect(v['deviz_2_desc'], 'Pompa');
    });
  });

  test('the PV has its own signature, read from its own key', () {
    final png = base64Encode([5, 6, 7]);
    expect(PvDocuments.signature({'semnatura_beneficiar': png}), isNotEmpty);
    expect(PvDocuments.signature({}), isEmpty);
    expect(PvDocuments.signature({'semnatura_beneficiar': '%%%'}), isEmpty);
  });

  test('every produced field exists in the layout', () async {
    final layout = await TemplatePdf.loadLayout('pv_constatare');
    final v = PvDocuments.values(_form(), _client(), {
      'descriere': 'd', 'cauze': 'c', 'recomandari': 'r', 'manopera_pret': '1',
      for (var i = 1; i <= 3; i++) ...{'deviz_${i}_desc': 'x', 'deviz_${i}_pret': '1'},
    });
    for (final k in v.keys) {
      expect(layout.fields.containsKey(k), isTrue, reason: 'layout has no field $k');
    }
  });

  test('renders a PDF with a safe file name', () async {
    final docs = await PvDocuments.build(form: _form(number: '4/5'), client: _client(), formData: {'descriere': 'Fuge apă'});
    expect(docs, hasLength(1));
    expect(String.fromCharCodes(docs.first.bytes.sublist(0, 5)), '%PDF-');
    expect(docs.first.fileName, 'PV_Ion_Popescu_4_5.pdf');
  });
}

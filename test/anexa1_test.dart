import 'package:flutter_test/flutter_test.dart';
import 'package:iscir_forms_app/models/client.dart';
import 'package:iscir_forms_app/models/form.dart';
import 'package:iscir_forms_app/pdf/anexa1.dart';
import 'package:iscir_forms_app/pdf/service_documents.dart';
import 'package:iscir_forms_app/pdf/template_pdf.dart';

String k(String n) => Anexa1.key(n);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('parsing and formatting', () {
    test('accepts dot, comma and blanks; rejects junk and negatives', () {
      expect(Anexa1.parse('2'), 2);
      expect(Anexa1.parse('2.5'), 2.5);
      expect(Anexa1.parse(' 2,5 '), 2.5);
      expect(Anexa1.parse(''), 0);
      expect(Anexa1.parse(null), 0);
      expect(Anexa1.parse('abc'), 0);
      expect(Anexa1.parse('-3'), 0);
      expect(Anexa1.parse('NaN'), 0);
      expect(Anexa1.parse('Infinity'), 0);
    });

    test('whole numbers have no decimals, others two with a comma', () {
      expect(Anexa1.number(1200), '1200');
      expect(Anexa1.number(12.5), '12,50');
      expect(Anexa1.number(0.1 + 0.2), '0,30');
      expect(Anexa1.lei(300), '300 lei');
    });
  });

  group('repair rows', () {
    test('km are 3 lei each, hours 200 lei each', () {
      expect(Anexa1.repairTotal({k('km'): '40'}), 120);
      expect(Anexa1.repairTotal({k('hours'): '1.5'}), 300);
      expect(Anexa1.repairTotal({k('km'): '12,5'}), 37.5);
    });

    test('flags (as bool or stored text) add the 100 lei tariffs', () {
      expect(Anexa1.repairTotal({k('rep_near'): true}), 100);
      expect(Anexa1.repairTotal({k('rep_near'): 'true'}), 100);
      expect(Anexa1.repairTotal({k('rep_near'): 'false'}), 0);
      expect(Anexa1.repairTotal({k('rep_half_hour'): 'true'}), 100);
      expect(Anexa1.repairTotal({k('rep_near'): 'true', k('km'): '10', k('rep_half_hour'): true, k('hours'): '2'}), 630);
    });

    test('nothing entered gives zero', () {
      expect(Anexa1.repairTotal({}), 0);
    });
  });

  group('materials', () {
    test('total is quantity x unit price', () {
      expect(Anexa1.materialTotal({k('mat1_cant'): '3', k('mat1_pu'): '12,5'}, 1), 37.5);
    });

    test('blank quantity counts as one piece', () {
      expect(Anexa1.materialTotal({k('mat2_pu'): '80'}, 2), 80);
    });

    test('no price gives zero, even with a quantity', () {
      expect(Anexa1.materialTotal({k('mat3_cant'): '5'}, 3), 0);
    });
  });

  group('grand total', () {
    test('adds fixed rows, repairs and materials', () {
      final d = {
        k('vtp_35'): '2', // 400
        k('inst_2'): '1', // 1000
        k('km'): '20', // 60
        k('hours'): '1', // 200
        k('mat1_cant'): '2', k('mat1_pu'): '50', // 100
      };
      expect(Anexa1.grandTotal(d), 1760);
    });

    test('empty annex is zero', () => expect(Anexa1.grandTotal({}), 0));

    test('all tariffs match the printed template', () {
      expect(Anexa1.vtpRows.values.map((e) => e.$2), [200, 300, 500]);
      expect(Anexa1.installRows.values.map((e) => e.$2), [150, 1000, 1500, 5000, 1000, 1500]);
    });
  });

  group('template values', () {
    test('quantities show only when entered', () {
      final v = Anexa1.values({k('vtp_120'): '3'});
      expect(v['vtp_120'], '3');
      expect(v['vtp_35'], '');
      expect(v.containsKey('total'), isTrue);
      expect(v['total'], '900 lei');
    });

    test('repair rows show totals and details', () {
      final v = Anexa1.values({k('rep_near'): 'true', k('km'): '40', k('hours'): '1,5'});
      expect(v['rep_1_total'], '100 lei');
      expect(v['rep_2_total'], '120 lei');
      expect(v['rep_2_detail'], '40 km');
      expect(v.containsKey('rep_3_total'), isFalse);
      expect(v['rep_4_total'], '300 lei');
      expect(v['rep_4_detail'], '1,5 h');
      expect(v['rep_total'], '520 lei');
      expect(v['total'], '520 lei');
    });

    test('material rows are filled independently', () {
      final v = Anexa1.values({
        k('mat1_den'): 'Robinet',
        k('mat1_cod'): 'R-1',
        k('mat1_cant'): '2',
        k('mat1_pu'): '25',
        k('mat8_den'): 'Ultimul',
      });
      expect(v['mat1_den'], 'Robinet');
      expect(v['mat1_total'], '50 lei');
      expect(v['mat8_den'], 'Ultimul');
      expect(v.containsKey('mat8_total'), isFalse);
      expect(v['mat2_den'], '');
    });

    test('every produced field exists in the template layout', () async {
      final layout = await TemplatePdf.loadLayout('anexa1');
      final v = Anexa1.values({
        k('vtp_35'): '1', k('inst_6'): '1', k('rep_near'): 'true', k('km'): '5', k('rep_half_hour'): 'true',
        k('hours'): '1',
        for (var i = 1; i <= 8; i++) ...{
          k('mat${i}_den'): 'x', k('mat${i}_cod'): 'c', k('mat${i}_cant'): '1', k('mat${i}_pu'): '1',
        },
      });
      for (final name in v.keys) {
        expect(layout.fields.containsKey(name), isTrue, reason: 'layout has no field $name');
      }
    });
  });

  group('document', () {
    final now = DateTime(2026, 12, 18);
    final client = Client(
      firstName: 'Ion',
      lastName: 'Popescu',
      email: '',
      address: '',
      street: '',
      phone: '',
      installationLocation: '',
      holder: '',
      createdAt: now,
      updatedAt: now,
    );
    final form = ISCIRForm(
      id: '1',
      clientId: '1',
      formType: FormType.service,
      reportNumber: '5',
      reportDate: DateTime(2026, 3, 5),
      createdAt: now,
      updatedAt: now,
    );

    test('annex carries the contract number and date', () {
      final v = ServiceDocuments.anexa1Values(form, {k('vtp_35'): '1', 'report_no': '8'});
      expect(v['contract_nr'], '8');
      expect(v['data'], '05.03.2026');
      expect(v['vtp_35'], '1');
    });

    test('a service report exports the contract and Anexa 1', () async {
      final docs = await ServiceDocuments.build(form: form, client: client, formData: {k('km'): '10'});
      expect(docs.map((d) => d.label), ['Contract', 'Anexa 1', 'Declarație reparare']);
      expect(docs[1].fileName, 'Anexa1_Ion_Popescu_5.pdf');
      for (final d in docs) {
        expect(String.fromCharCodes(d.bytes.sublist(0, 5)), '%PDF-');
      }
    });
  });
}

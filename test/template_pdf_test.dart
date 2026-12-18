import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:iscir_forms_app/pdf/template_layout.dart';
import 'package:iscir_forms_app/pdf/template_pdf.dart';

const _templates = [
  'anexa1',
  'contract_servicii',
  'declaratie_instalare',
  'declaratie_reparare',
  'livret_aparat',
  'pv_constatare',
];

/// Width/height from the PNG header.
(int, int) _pngSize(File f) {
  final b = f.readAsBytesSync().sublist(0, 24);
  final d = ByteData.sublistView(Uint8List.fromList(b));
  return (d.getUint32(16), d.getUint32(20));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<TemplateLayout> load(String name) => TemplatePdf.loadLayout(name);

  group('layout files', () {
    for (final name in _templates) {
      test('$name: valid JSON, image exists and has the VTP template size', () {
        final file = File('assets/templates/layouts/$name.json');
        expect(file.existsSync(), isTrue);
        final layout = TemplateLayout.parse(name, file.readAsStringSync());

        final image = File(layout.image);
        expect(image.existsSync(), isTrue, reason: layout.image);
        expect(_pngSize(image), (2480, 3507), reason: 'same size as raport_iscir.png');
        expect(layout.width, 2480);
        expect(layout.height, 3507);
        expect(layout.fields, isNotEmpty);
      });

      test('$name: every field has a size and lies inside the page', () {
        final layout = TemplateLayout.parse(
            name, File('assets/templates/layouts/$name.json').readAsStringSync());
        for (final e in layout.fields.entries) {
          final f = e.value;
          expect(f.width, greaterThan(0), reason: e.key);
          expect(f.height, greaterThan(0), reason: e.key);
          expect(f.x, greaterThanOrEqualTo(0), reason: e.key);
          expect(f.y, greaterThanOrEqualTo(0), reason: e.key);
          expect(f.x + f.width, lessThanOrEqualTo(layout.width), reason: e.key);
          expect(f.y + f.height, lessThanOrEqualTo(layout.height), reason: e.key);
          expect(f.fontSize, inInclusiveRange(6, 20), reason: e.key);
        }
      });
    }

    test('PNG templates are all the same size as the VTP template', () {
      final vtp = _pngSize(File('assets/templates/raport_iscir.png'));
      for (final n in _templates) {
        expect(_pngSize(File('assets/templates/$n.png')), vtp, reason: n);
      }
    });
  });

  group('layout parsing', () {
    test('defaults', () {
      final l = TemplateLayout.parse('t', '{"image":"a.png","fields":{"x":{"x":1,"y":2,"w":3,"h":4}}}');
      final f = l.fields['x']!;
      expect(l.width, 2480);
      expect(f.type, TemplateFieldType.text);
      expect(f.align, 'left');
      expect(f.multiline, isFalse);
      expect(f.fontSize, 10.5);
    });

    test('field kinds and options are read', () {
      final l = TemplateLayout.parse('t', jsonEncode({
        'image': 'a.png',
        'fields': {
          'c': {'x': 0, 'y': 0, 'w': 1, 'h': 1, 'type': 'check'},
          'i': {'x': 0, 'y': 0, 'w': 1, 'h': 1, 'type': 'image'},
          'm': {'x': 0, 'y': 0, 'w': 1, 'h': 1, 'multiline': true, 'bold': true, 'align': 'right', 'size': 12},
        },
      }));
      expect(l.fields['c']!.type, TemplateFieldType.check);
      expect(l.fields['i']!.type, TemplateFieldType.image);
      expect(l.fields['m']!.multiline, isTrue);
      expect(l.fields['m']!.bold, isTrue);
      expect(l.fields['m']!.align, 'right');
      expect(l.fields['m']!.fontSize, 12);
    });

    test('unknown field type is rejected instead of silently ignored', () {
      expect(
        () => TemplateLayout.parse('t', '{"image":"a.png","fields":{"x":{"x":0,"y":0,"w":1,"h":1,"type":"zzz"}}}'),
        throwsFormatException,
      );
    });
  });

  group('field names used by the document builders', () {
    // Later branches fill these names; keep them stable.
    const required = {
      'contract_servicii': ['contract_nr', 'data', 'beneficiar_nume', 'beneficiar_localitate', 'strada', 'nr', 'bloc', 'apartament', 'judet', 'cif', 'reprezentant', 'servicii', 'garantie_luni', 'semnatura_beneficiar'],
      'anexa1': ['contract_nr', 'data', 'vtp_35', 'vtp_120', 'vtp_400', 'inst_1', 'inst_6', 'rep_1_total', 'rep_2_total', 'rep_3_total', 'rep_4_total', 'rep_total', 'mat1_den', 'mat8_total', 'total', 'semnatura_beneficiar'],
      'declaratie_instalare': ['nr', 'aparat', 'locul_data', 'personal_rsl'],
      'declaratie_reparare': ['nr', 'aparat', 'locul_data', 'personal_rsl'],
      'livret_aparat': ['nr', 'producator', 'tip', 'model', 'serie', 'combustibil', 'putere', 'randament', 'presiune', 'fluid', 'beneficiar', 'adresa', 'telefon', 'semnatura_beneficiar'],
      'pv_constatare': ['nr_data', 'nume', 'locatia', 'telefon', 'marca', 'model', 'serie', 'descriere', 'cauze', 'recomandari', 'deviz_1_desc', 'deviz_3_pret', 'manopera_pret', 'total_pret', 'semnatura_beneficiar'],
    };
    required.forEach((name, keys) {
      test('$name has its fields', () async {
        final layout = await load(name);
        for (final k in keys) {
          expect(layout.fields.containsKey(k), isTrue, reason: '$name.$k');
        }
      });
    });

    test('Anexa 1 has 8 complete material rows', () async {
      final layout = await load('anexa1');
      for (var i = 1; i <= 8; i++) {
        for (final c in ['den', 'cod', 'cant', 'pu', 'total']) {
          expect(layout.fields.containsKey('mat${i}_$c'), isTrue, reason: 'mat${i}_$c');
        }
      }
    });
  });

  group('rendering', () {
    final signature = Uint8List.fromList(base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg=='));

    for (final name in _templates) {
      test('$name renders a valid one-page PDF', () async {
        final bytes = await TemplatePdf.renderSinglePage(
          name,
          values: {'nr': '44', 'contract_nr': '7', 'data': '18.12.2026', 'nr_data': '1 / 18.12.2026'},
          images: {'semnatura_beneficiar': signature},
        );
        expect(String.fromCharCodes(bytes.sublist(0, 5)), '%PDF-');
        expect(bytes.length, greaterThan(100000), reason: 'contains the template image');
        expect(RegExp('/Type */Page[^s]').allMatches(latin1.decode(bytes)).length, 1);
      });
    }

    test('empty, blank and unknown values are skipped without errors', () async {
      final bytes = await TemplatePdf.renderSinglePage(
        'contract_servicii',
        values: {'beneficiar_nume': '', 'cif': '   ', 'does_not_exist': 'x'},
        checks: {'nothing'},
        images: {'nothing': signature},
      );
      expect(bytes, isNotEmpty);
    });

    test('very long text and diacritics do not break rendering', () async {
      final bytes = await TemplatePdf.renderSinglePage(
        'pv_constatare',
        values: {
          'nume': 'Ștefan Țurcanu-Șerban ' * 20,
          'descriere': 'Defecțiune cu ăâîșț ' * 200,
          'total_pret': '1 234 567,89 lei',
        },
      );
      expect(bytes, isNotEmpty);
    });
  });
}

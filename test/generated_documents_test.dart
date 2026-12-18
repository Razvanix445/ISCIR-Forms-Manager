import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iscir_forms_app/models/form.dart';
import 'package:iscir_forms_app/pdf/export_document.dart';
import 'package:iscir_forms_app/screens/clients/generated_documents_section.dart';
import 'package:iscir_forms_app/services/generated_documents_service.dart';

ExportDocument _doc(String label, String file, [List<int> bytes = const [1, 2, 3]]) =>
    ExportDocument(label: label, fileName: file, bytes: Uint8List.fromList(bytes));

ISCIRForm _form(String id, FormType type, String number) => ISCIRForm(
      id: id,
      clientId: '1',
      formType: type,
      reportNumber: number,
      reportDate: DateTime(2026, 1, 1),
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );

void main() {
  late Directory dir;
  late GeneratedDocumentsService service;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('generated_docs_test');
    service = GeneratedDocumentsService(baseDir: dir);
  });

  tearDown(() async {
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  group('service', () {
    test('keeps the documents of a form in their order, with labels', () async {
      await service.save('7', [_doc('Raport VTP', 'a.pdf'), _doc('Livret', 'b.pdf', [9, 9])]);

      final list = await service.listForForm('7');
      expect(list.map((d) => d.label), ['Raport VTP', 'Livret']);
      expect(list.map((d) => d.fileName), ['a.pdf', 'b.pdf']);
      expect(await list[1].read(), Uint8List.fromList([9, 9]));
    });

    test('a form with nothing generated has an empty list', () async {
      expect(await service.listForForm('404'), isEmpty);
    });

    test('generating again replaces the previous documents', () async {
      await service.save('7', [_doc('Raport VTP', 'a.pdf'), _doc('Livret', 'b.pdf')]);
      await service.save('7', [_doc('Raport VTP', 'a.pdf', [5])]);

      final list = await service.listForForm('7');
      expect(list.map((d) => d.label), ['Raport VTP']);
      expect(await list.single.read(), Uint8List.fromList([5]));
    });

    test('forms do not see each other\'s documents', () async {
      await service.save('1', [_doc('Contract', 'c.pdf')]);
      await service.save('2', [_doc('PV constatare', 'p.pdf')]);

      expect((await service.listForForm('1')).single.label, 'Contract');
      expect((await service.listForForm('2')).single.label, 'PV constatare');
    });

    test('two documents with the same file name both survive', () async {
      await service.save('1', [_doc('A', 'x.pdf', [1]), _doc('B', 'x.pdf', [2])]);
      final list = await service.listForForm('1');
      expect(list, hasLength(2));
      expect(list.map((d) => d.fileName).toSet(), hasLength(2));
      expect(await list[0].read(), Uint8List.fromList([1]));
      expect(await list[1].read(), Uint8List.fromList([2]));
    });

    test('a path in the file name cannot escape the form folder', () async {
      await service.save('1', [_doc('A', '../../evil.pdf')]);
      final doc = (await service.listForForm('1')).single;
      expect(doc.path.startsWith(dir.path), isTrue);
      expect(doc.fileName, 'evil.pdf');
    });

    test('deleting a form removes its documents', () async {
      await service.save('1', [_doc('A', 'a.pdf')]);
      await service.deleteForForm('1');
      expect(await service.listForForm('1'), isEmpty);
      await service.deleteForForm('1'); // nothing left: no error
    });

    test('a file removed by hand is skipped', () async {
      await service.save('1', [_doc('A', 'a.pdf'), _doc('B', 'b.pdf')]);
      await File((await service.listForForm('1')).first.path).delete();
      expect((await service.listForForm('1')).map((d) => d.label), ['B']);
    });

    test('a damaged index gives an empty list instead of an error', () async {
      await service.save('1', [_doc('A', 'a.pdf')]);
      await File('${dir.path}/1/index.json').writeAsString('not json');
      expect(await service.listForForm('1'), isEmpty);
    });

    test('listeners are told about changes', () async {
      var count = 0;
      service.changes.addListener(() => count++);
      await service.save('1', [_doc('A', 'a.pdf')]);
      await service.deleteForForm('1');
      expect(count, 2);
    });
  });

  group('section on the client screen', () {
    // file reads run outside the fake clock: wait for them for real
    Future<void> settle(WidgetTester tester) async {
      // every file step continues in the fake zone, so alternate real waiting
      // and pumping until the chain of reads is done
      for (var i = 0; i < 25; i++) {
        await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 20)));
        await tester.pump();
      }
    }

    Future<void> pump(WidgetTester tester, List<ISCIRForm> forms) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: GeneratedDocumentsSection(forms: forms, service: service))),
      ));
      await settle(tester);
    }

    testWidgets('says so when nothing was generated', (tester) async {
      await pump(tester, [_form('1', FormType.raportIscir, '44')]);
      expect(find.byKey(const Key('generated_empty')), findsOneWidget);
    });

    testWidgets('lists the generated PDFs with type, number and label', (tester) async {
      await tester.runAsync(() async {
        await service.save('1', [_doc('Raport VTP', 'v.pdf'), _doc('Livret', 'l.pdf')]);
        await service.save('2', [_doc('Contract', 'c.pdf')]);
      });
      await pump(tester, [_form('1', FormType.raportIscir, '44'), _form('2', FormType.service, '3')]);

      expect(find.text('Raport VTP'), findsOneWidget);
      expect(find.text('Livret'), findsOneWidget);
      expect(find.text('Contract'), findsOneWidget);
      expect(find.textContaining('VTP nr. 44'), findsNWidgets(2));
      expect(find.textContaining('Service nr. 3'), findsOneWidget);
      expect(find.byKey(const Key('generated_empty')), findsNothing);
    });

    testWidgets('forms without generated PDFs add nothing', (tester) async {
      await tester.runAsync(() => service.save('1', [_doc('Raport VTP', 'v.pdf')]));
      await pump(tester, [_form('1', FormType.raportIscir, '44'), _form('9', FormType.pvConstatare, '1')]);
      expect(find.text('Raport VTP'), findsOneWidget);
      expect(find.textContaining('PV nr.'), findsNothing);
    });

    testWidgets('refreshes when a report is generated later', (tester) async {
      await pump(tester, [_form('1', FormType.raportIscir, '44')]);
      expect(find.byKey(const Key('generated_empty')), findsOneWidget);

      await tester.runAsync(() => service.save('1', [_doc('Raport VTP', 'v.pdf')]));
      await settle(tester);
      expect(find.text('Raport VTP'), findsOneWidget);
    });
  });
}

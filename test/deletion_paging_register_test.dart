// Deletions that reach the cloud, client pages, search and the Excel register.
// On Windows: PATH="$PATH:/c/Python313/DLLs" flutter test test/deletion_paging_register_test.dart
import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iscir_forms_app/models/client.dart';
import 'package:iscir_forms_app/models/client_search.dart';
import 'package:iscir_forms_app/models/counting.dart';
import 'package:iscir_forms_app/models/form.dart';
import 'package:iscir_forms_app/pdf/service_documents.dart';
import 'package:iscir_forms_app/providers/client_provider.dart';
import 'package:iscir_forms_app/services/database_service.dart';
import 'package:iscir_forms_app/services/excel_generation_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Client _client(String first, {String street = '', String locality = 'Cluj', String holder = '', DateTime? at}) =>
    Client(
      firstName: first,
      lastName: 'Pop',
      email: '',
      address: locality,
      street: street,
      phone: '07',
      installationLocation: '',
      holder: holder,
      createdAt: at ?? DateTime(2026, 1, 1),
      updatedAt: at ?? DateTime(2026, 1, 1),
    );

ISCIRForm _form(int clientId, FormType type, String number, {DateTime? date}) => ISCIRForm(
      clientId: '$clientId',
      formType: type,
      reportNumber: number,
      reportDate: date ?? DateTime(2026, 11, 5),
      createdAt: DateTime(2026, 11, 5),
      updatedAt: DateTime(2026, 11, 5),
    );

void main() {
  late Database db;
  final svc = DatabaseService.instance;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    DatabaseService.debugUserId = 'userA';
    db = await DatabaseService.debugOpenInMemory();
  });

  tearDown(() async {
    await db.close();
    DatabaseService.debugUseDatabase(null);
    DatabaseService.debugUserId = null;
  });

  group('deleting', () {
    test('an uploaded report is remembered until the cloud knows', () async {
      final c = await svc.createClient(_client('Ana'), firestoreId: 'c1');
      final f = await svc.createForm(_form(c, FormType.raportIscir, '1'), firestoreId: 'f1');

      await svc.deleteForm(f);

      expect(await svc.getForm(f), isNull);
      expect(await svc.getPendingDeletions(), [(kind: 'forms', firestoreId: 'f1')]);
      await svc.markDeletionSynced('forms', 'f1');
      expect(await svc.getPendingDeletions(), isEmpty);
      // still remembered, so a download cannot bring it back
      expect(await svc.getDeletedIds('forms'), {'f1'});
    });

    test('a client takes all its reports with it', () async {
      final c = await svc.createClient(_client('Ana'), firestoreId: 'c1');
      await svc.createForm(_form(c, FormType.raportIscir, '1'), firestoreId: 'f1');
      await svc.createForm(_form(c, FormType.service, '1')); // never uploaded

      await svc.deleteClient(c);

      expect(await svc.getDeletedIds('clients'), {'c1'});
      expect(await svc.getDeletedIds('forms'), {'f1'});
      expect(await db.query('forms'), isEmpty);
    });

    test('something never uploaded needs no cloud deletion', () async {
      final c = await svc.createClient(_client('Ana'));
      await svc.deleteClient(c);
      expect(await svc.getPendingDeletions(), isEmpty);
    });

    test('another account cannot delete my report', () async {
      final c = await svc.createClient(_client('Ana'), firestoreId: 'c1');
      final f = await svc.createForm(_form(c, FormType.raportIscir, '1'), firestoreId: 'f1');
      DatabaseService.debugUserId = 'userB';
      await svc.deleteForm(f);
      DatabaseService.debugUserId = 'userA';
      expect(await svc.getForm(f), isNotNull);
    });

    test('a deletion made on another device removes unchanged copies', () async {
      final c = await svc.createClient(_client('Ana'), firestoreId: 'c1');
      final f = await svc.createForm(_form(c, FormType.raportIscir, '1'), firestoreId: 'f1');

      final removed = await svc.applyCloudDeletions(clientIds: {'c1'}, formIds: {'f1'});

      expect(removed.formIds, [f]);
      expect(removed.clients, 1);
      expect(await db.query('clients'), isEmpty);
    });

    test('local changes that were never uploaded are kept', () async {
      final c = await svc.createClient(_client('Ana'), firestoreId: 'c1');
      final f = await svc.createForm(_form(c, FormType.raportIscir, '1'), firestoreId: 'f1');
      await svc.saveFormData(f, {'x': '1'}); // edited here

      final removed = await svc.applyCloudDeletions(clientIds: {'c1'}, formIds: {'f1'});

      expect(removed.formIds, isEmpty);
      expect(removed.clients, 0);
      expect(await svc.getForm(f), isNotNull);
    });
  });

  test('saving unchanged values does not flag an uploaded form again', () async {
    final c = await svc.createClient(_client('Ana'), firestoreId: 'c1');
    final f = await svc.createForm(_form(c, FormType.raportIscir, '1'), firestoreId: 'f1');
    await svc.saveFormData(f, {'a': '1'}, markNeedsSync: false);
    Future<Object?> flag() async => (await db.query('forms', where: 'id = ?', whereArgs: [f])).single['needs_sync'];

    await svc.saveFormData(f, {'a': '1'});
    expect(await flag(), 0);
    await svc.saveFormData(f, {'a': '2'});
    expect(await flag(), 1);
  });

  group('search', () {
    final c = _client('Ștefan', street: 'Str. Fabricii 10', locality: 'Brașov');
    test('finds the street', () => expect(clientMatches(c, 'fabricii'), isTrue));
    test('ignores diacritics and case', () {
      expect(clientMatches(c, 'brasov'), isTrue);
      expect(clientMatches(c, 'STEFAN'), isTrue);
    });
    test('finds the full name in either order', () {
      expect(clientMatches(c, 'stefan pop'), isTrue);
      expect(clientMatches(c, 'pop stefan'), isTrue);
    });
    test('does not match something else', () => expect(clientMatches(c, 'zalau'), isFalse));
  });

  group('pages of clients', () {
    Future<ClientProvider> fill(int count) async {
      for (var i = 1; i <= count; i++) {
        await svc.createClient(_client('N${i.toString().padLeft(2, '0')}', at: DateTime(2026, 1, 1, 0, i)));
      }
      final provider = ClientProvider();
      await provider.loadClients();
      return provider;
    }

    test('15 per page, newest first', () async {
      final p = await fill(32);
      expect(p.pageCount, 3);
      expect(p.pageClients.length, 15);
      expect(p.pageClients.first.firstName, 'N32');
      p.goToPage(2);
      expect(p.pageClients.map((c) => c.firstName), ['N02', 'N01']);
      p.goToPage(9);
      expect(p.page, 2);
    });

    test('a client from a later page can still be opened', () async {
      final p = await fill(20);
      p.goToPage(1);
      final old = p.pageClients.last;
      expect(p.getClientById(old.id!)?.firstName, 'N01');
    });

    test('search results are paged and start at page one', () async {
      final p = await fill(40);
      p.goToPage(2);
      p.search('n'); // every name
      expect(p.page, 0);
      expect(p.pageCount, 3);
      p.search('n3');
      expect(p.matches.length, 10);
      expect(p.pageCount, 1);
      p.search('');
      expect(p.matches.length, 40);
    });

    test('deleting the only client of the last page goes back one page', () async {
      final p = await fill(16);
      p.goToPage(1);
      await p.deleteClient(p.pageClients.single.id!);
      expect(p.page, 0);
      expect(p.pageClients.length, 15);
    });
  });

  group('Excel register', () {
    Future<List<List<String>>> rows() async {
      final bytes = await ExcelGenerationService.instance.buildReport(year: 2026, trimester: 4);
      final sheet = Excel.decodeBytes(bytes)['Registru Aparate'];
      return [
        for (final row in sheet.rows.skip(3)) [for (final cell in row) cell?.value?.toString() ?? ''],
      ];
    }

    test('has only verification reports, from this device', () async {
      final c = await svc.createClient(_client('Ana', street: 'Lunga 1', holder: 'Ana SRL'));
      await svc.createForm(_form(c, FormType.raportIscir, '7'));
      await svc.createForm(_form(c, FormType.service, '1'));
      await svc.createForm(_form(c, FormType.pvConstatare, '1'));
      await svc.createForm(_form(c, FormType.raportIscir, '8', date: DateTime(2026, 3, 1))); // other trimester

      final result = await rows();

      expect(result.length, 1);
      expect(result.single[1], 'Ana SRL');
      expect(result.single[5], 'VTP');
      expect(result.single[10], '7/5.11.2026');
      expect(result.single[12], '5.11.2028');
    });
  });

  test('the contract does not repeat "str." before the street', () {
    String street(String typed) => ServiceDocuments.contractPrintValues(
          _form(1, FormType.service, '1'),
          _client('Ana', street: typed),
          const {},
        )['strada']!;
    expect(street('Str. Fabricii 10'), 'Fabricii 10');
    expect(street('strada Lungă 2'), 'Lungă 2');
    expect(street('Strungului 3'), 'Strungului 3');
  });

  test('Romanian counting', () {
    expect(countLabel(1, 'client', 'clienți'), '1 client');
    expect(countLabel(19, 'client', 'clienți'), '19 clienți');
    expect(countLabel(20, 'client', 'clienți'), '20 de clienți');
    expect(countLabel(101, 'client', 'clienți'), '101 clienți');
    expect(countLabel(120, 'client', 'clienți'), '120 de clienți');
  });
}

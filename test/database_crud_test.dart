// CRUD behaviour of the local database (and the sync bookkeeping built on it),
// on an in-memory SQLite through sqflite_common_ffi.
// On Windows: PATH="$PATH:/c/Python313/DLLs" flutter test test/database_crud_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:iscir_forms_app/models/client.dart';
import 'package:iscir_forms_app/models/form.dart';
import 'package:iscir_forms_app/services/database_service.dart';
import 'package:iscir_forms_app/services/sync_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

final _t0 = DateTime(2026, 1, 1);

Client _client(
  String first, {
  String last = 'Test',
  String email = '',
  String phone = '',
  String address = 'Baia Mare',
  String holder = 'Holder',
  String cif = '',
  String representative = '',
  DateTime? updatedAt,
}) =>
    Client(
      firstName: first,
      lastName: last,
      email: email,
      address: address,
      street: '',
      phone: phone,
      installationLocation: 'Bucătărie',
      holder: holder,
      cif: cif,
      representative: representative,
      createdAt: _t0,
      updatedAt: updatedAt ?? _t0,
    );

ISCIRForm _form(int clientId, String number, {DateTime? createdAt}) => ISCIRForm(
      clientId: '$clientId',
      reportNumber: number,
      reportDate: _t0,
      createdAt: createdAt ?? _t0,
      updatedAt: _t0,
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

  Future<Map<String, Object?>> row(String table, int id) async =>
      (await db.query(table, where: 'id = ?', whereArgs: [id])).single;

  group('clients: create', () {
    test('stores the user, flags it for upload and returns the id', () async {
      final id = await svc.createClient(_client('Ion', cif: 'RO1', representative: 'Vasile'));

      final r = await row('clients', id);
      expect(r['user_id'], 'userA');
      expect(r['needs_sync'], 1);
      expect(r['firestore_id'], isNull);
      expect(r['cif'], 'RO1');
      expect(r['representative'], 'Vasile');
    });

    test('a client downloaded from the cloud is stored as already synced', () async {
      final id = await svc.createClient(_client('Cloud'), firestoreId: 'abc');
      final r = await row('clients', id);
      expect(r['firestore_id'], 'abc');
      expect(r['needs_sync'], 0);
    });

    test('the same cloud id cannot be inserted twice (UNIQUE)', () async {
      await svc.createClient(_client('A'), firestoreId: 'dup');
      expect(() => svc.createClient(_client('B'), firestoreId: 'dup'), throwsA(anything));
    });

    test('ids are unique and increasing', () async {
      final a = await svc.createClient(_client('A'));
      final b = await svc.createClient(_client('B'));
      expect(b, greaterThan(a));
    });
  });

  group('clients: read', () {
    test('getClient returns the client, or null for an unknown id', () async {
      final id = await svc.createClient(_client('Ion'));
      expect((await svc.getClient(id))!.firstName, 'Ion');
      expect(await svc.getClient(9999), isNull);
    });

    test('getAllClients is sorted by first then last name', () async {
      await svc.createClient(_client('Zoe', last: 'A'));
      await svc.createClient(_client('Ana', last: 'Z'));
      await svc.createClient(_client('Ana', last: 'B'));

      final names = (await svc.getAllClients()).map((c) => '${c.firstName} ${c.lastName}').toList();
      expect(names, ['Ana B', 'Ana Z', 'Zoe A']);
    });

    test('getRecentClients: newest update first and honours the limit', () async {
      await svc.createClient(_client('Old', updatedAt: DateTime(2026, 1, 1)));
      await svc.createClient(_client('New', updatedAt: DateTime(2026, 6, 1)));
      await svc.createClient(_client('Mid', updatedAt: DateTime(2026, 3, 1)));

      expect((await svc.getRecentClients(limit: 10)).map((c) => c.firstName), ['New', 'Mid', 'Old']);
      expect((await svc.getRecentClients(limit: 2)).map((c) => c.firstName), ['New', 'Mid']);
    });

    test('an empty database returns empty lists', () async {
      expect(await svc.getAllClients(), isEmpty);
      expect(await svc.getRecentClients(), isEmpty);
      expect(await svc.searchClients('x'), isEmpty);
    });
  });

  group('clients: isolation between users', () {
    test('a user never sees, edits or deletes another user\'s clients', () async {
      final a = await svc.createClient(_client('Alice'));

      DatabaseService.debugUserId = 'userB';
      final b = await svc.createClient(_client('Bob'));

      expect((await svc.getAllClients()).map((c) => c.firstName), ['Bob']);
      expect(await svc.getClient(a), isNull);
      expect(await svc.searchClients('Alice'), isEmpty);

      // B tries to modify / delete A's client
      await svc.updateClient(Client.fromMap({...(await row('clients', a)), 'id': a.toString(), 'first_name': 'Hacked'}));
      await svc.deleteClient(a);

      DatabaseService.debugUserId = 'userA';
      final alice = (await svc.getClient(a))!;
      expect(alice.firstName, 'Alice');
      expect((await svc.getAllClients()).map((c) => c.firstName), ['Alice']);
      expect(b, isNot(a));
    });
  });

  group('clients: update', () {
    test('changes the data and flags a synced client for upload again', () async {
      final id = await svc.createClient(_client('Ion'), firestoreId: 'cloud-1');
      expect((await row('clients', id))['needs_sync'], 0);

      await svc.updateClient(Client.fromMap({
        ...(await row('clients', id)),
        'id': id.toString(),
        'first_name': 'Ionel',
        'cif': 'RO777',
        'representative': 'Rep',
      }));

      final r = await row('clients', id);
      expect(r['first_name'], 'Ionel');
      expect(r['cif'], 'RO777');
      expect(r['representative'], 'Rep');
      expect(r['needs_sync'], 1);
      expect(r['firestore_id'], 'cloud-1', reason: 'the cloud link must survive an edit');
    });

    test('a CIF can be removed again', () async {
      final id = await svc.createClient(_client('Ion', cif: 'RO1'));
      final c = (await svc.getClient(id))!;

      await svc.updateClient(c.copyWith(cif: ''));

      expect((await svc.getClient(id))!.cif, '');
    });

    test('an invalid id throws', () async {
      expect(() => svc.updateClient(_client('X').copyWith(id: 'abc')), throwsA(isA<Exception>()));
    });

    test('updating a client does not touch other clients', () async {
      final a = await svc.createClient(_client('A'));
      final b = await svc.createClient(_client('B'));
      await svc.updateClient((await svc.getClient(a))!.copyWith(firstName: 'A2'));
      expect((await svc.getClient(b))!.firstName, 'B');
    });
  });

  group('clients: search', () {
    setUp(() async {
      await svc.createClient(_client('Ion',
          last: 'Popescu', email: 'ion@mail.ro', phone: '0722111222', address: 'Baia Mare', holder: 'SC Alfa SRL'));
      await svc.createClient(_client('Maria',
          last: 'Ionescu', email: 'maria@x.ro', phone: '0733999888', address: 'Cluj', holder: 'Maria Ionescu',
          cif: 'RO45678901', representative: 'Gheorghe Vlad'));
    });

    Future<List<String>> find(String q) async => (await svc.searchClients(q)).map((c) => c.firstName).toList();

    test('by first/last name, case-insensitive', () async {
      expect(await find('popescu'), ['Ion']);
      expect(await find('MARIA'), ['Maria']);
      expect(await find('ion'), ['Ion', 'Maria'], reason: 'Ion + Ionescu');
    });

    test('by email, phone, address and holder', () async {
      expect(await find('maria@x'), ['Maria']);
      expect(await find('0722'), ['Ion']);
      expect(await find('cluj'), ['Maria']);
      expect(await find('alfa'), ['Ion']);
    });

    test('by the new CIF and representative fields', () async {
      expect(await find('45678901'), ['Maria']);
      expect(await find('RO4567'), ['Maria']);
      expect(await find('vlad'), ['Maria']);
    });

    test('clients that have no CIF are still found by other fields', () async {
      expect(await find('Popescu'), ['Ion']);
    });

    test('no match returns an empty list', () async {
      expect(await find('inexistent'), isEmpty);
    });

    test('a quote in the query does not break the SQL', () async {
      expect(await find("O'Brien"), isEmpty);
      expect(await find("'; DROP TABLE clients; --"), isEmpty);
      expect((await svc.getAllClients()).length, 2);
    });
  });

  group('clients: delete', () {
    test('removes the client, its forms and the form values - nothing else', () async {
      final a = await svc.createClient(_client('A'));
      final b = await svc.createClient(_client('B'));
      final fa1 = await svc.createForm(_form(a, '1'));
      final fa2 = await svc.createForm(_form(a, '2'));
      final fb = await svc.createForm(_form(b, '3'));
      await svc.saveFormData(fa1, {'x': '1', 'y': '2'});
      await svc.saveFormData(fa2, {'x': '3'});
      await svc.saveFormData(fb, {'x': '4'});

      await svc.deleteClient(a);

      expect(await svc.getClient(a), isNull);
      expect(await db.query('forms', where: 'client_id = ?', whereArgs: [a]), isEmpty);
      expect(await db.query('form_data', where: 'form_id IN (?, ?)', whereArgs: [fa1, fa2]), isEmpty,
          reason: 'form values of a deleted client must not be left behind');

      // the other client is intact
      expect((await svc.getClient(b))!.firstName, 'B');
      expect((await svc.getFormData(fb))['x'], '4');
      expect((await db.query('forms')).length, 1);
    });

    test('deleting an unknown id is harmless', () async {
      await svc.createClient(_client('A'));
      await svc.deleteClient(12345);
      expect((await svc.getAllClients()).length, 1);
    });

    test('a client with no forms can be deleted', () async {
      final a = await svc.createClient(_client('A'));
      await svc.deleteClient(a);
      expect(await svc.getAllClients(), isEmpty);
    });
  });

  group('forms', () {
    late int clientId;
    setUp(() async => clientId = await svc.createClient(_client('Ion')));

    test('create + getForm returns the form with its data', () async {
      final id = await svc.createForm(_form(clientId, '5'));
      await svc.saveFormData(id, {'producator': 'Bosch'});

      final f = (await svc.getForm(id))!;
      expect(f.reportNumber, '5');
      expect(f.clientId, '$clientId');
      expect(f.formData['producator'], 'Bosch');
    });

    test('getForm returns null for unknown ids and for another user\'s form', () async {
      final id = await svc.createForm(_form(clientId, '5'));
      expect(await svc.getForm(9999), isNull);

      DatabaseService.debugUserId = 'userB';
      expect(await svc.getForm(id), isNull);
    });

    test('getFormsByClientId lists only that client\'s forms, newest first', () async {
      final other = await svc.createClient(_client('Other'));
      await svc.createForm(_form(clientId, '1', createdAt: DateTime(2026, 1, 1)));
      await svc.createForm(_form(clientId, '2', createdAt: DateTime(2026, 5, 1)));
      await svc.createForm(_form(other, '3'));

      final forms = await svc.getFormsByClientId(clientId);
      expect(forms.map((f) => f.reportNumber), ['2', '1']);
      expect(await svc.getFormsByClientId(9999), isEmpty);
    });

    test('old forms keep loading as the (only) existing type', () async {
      final id = await svc.createForm(_form(clientId, '1'));
      // stored by older versions of the app
      await db.update('forms', {'form_type': 'Anexa 3'}, where: 'id = ?', whereArgs: [id]);

      expect((await svc.getForm(id))!.formType, FormType.raportIscir);
    });

    test('updateForm changes the report number and flags it', () async {
      final id = await svc.createForm(_form(clientId, '1'), firestoreId: 'f1');
      final f = (await svc.getForm(id))!;

      await svc.updateForm(f.copyWith(reportNumber: '99'));

      final r = await row('forms', id);
      expect(r['report_number'], '99');
      expect(r['needs_sync'], 1);
    });

    test('updateForm with an invalid id throws', () async {
      expect(() => svc.updateForm(_form(clientId, '1').copyWith(id: 'x')), throwsA(isA<Exception>()));
    });

    test('deleteForm removes the form and its values only', () async {
      final f1 = await svc.createForm(_form(clientId, '1'));
      final f2 = await svc.createForm(_form(clientId, '2'));
      await svc.saveFormData(f1, {'a': '1'});
      await svc.saveFormData(f2, {'a': '2'});

      await svc.deleteForm(f1);

      expect(await svc.getForm(f1), isNull);
      expect(await svc.getFormData(f1), isEmpty);
      expect((await svc.getFormData(f2))['a'], '2');
    });
  });

  group('form data', () {
    late int formId;
    setUp(() async {
      final c = await svc.createClient(_client('Ion'));
      formId = await svc.createForm(_form(c, '1'));
    });

    test('saving the same field again replaces the value (no duplicates)', () async {
      await svc.saveFormData(formId, {'tip': 'A'});
      await svc.saveFormData(formId, {'tip': 'B', 'model': 'M'});

      final data = await svc.getFormData(formId);
      expect(data, {'tip': 'B', 'model': 'M'});
      expect((await db.query('form_data', where: 'form_id = ?', whereArgs: [formId])).length, 2);
    });

    test('values are stored as text', () async {
      await svc.saveFormData(formId, {'n': 5, 'ok': true, 'f': 1.5});
      expect(await svc.getFormData(formId), {'n': '5', 'ok': 'true', 'f': '1.5'});
    });

    test('long values (signatures as base64) and unicode survive', () async {
      final big = 'A' * 200000;
      await svc.saveFormData(formId, {'sig': big, 'nume': 'Ștefan Țurcanu ăâîșț'});
      final data = await svc.getFormData(formId);
      expect(data['sig'], big);
      expect(data['nume'], 'Ștefan Țurcanu ăâîșț');
    });

    test('empty strings are kept as empty strings', () async {
      await svc.saveFormData(formId, {'x': ''});
      expect((await svc.getFormData(formId))['x'], '');
    });

    test('data of different forms never mixes', () async {
      final c = await svc.createClient(_client('Two'));
      final other = await svc.createForm(_form(c, '2'));
      await svc.saveFormData(formId, {'k': '1'});
      await svc.saveFormData(other, {'k': '2'});
      expect((await svc.getFormData(formId))['k'], '1');
      expect((await svc.getFormData(other))['k'], '2');
    });
  });

  group('report numbers', () {
    Future<int> make(String number, {String user = 'userA'}) async {
      DatabaseService.debugUserId = user;
      final c = await svc.createClient(_client('C$number$user'));
      return svc.createForm(_form(c, number));
    }

    test('no forms -> 0', () async {
      expect(await svc.getHighestReportNumber(), 0);
    });

    test('is the numeric maximum (10 beats 9)', () async {
      await make('9');
      await make('10');
      await make('2');
      expect(await svc.getHighestReportNumber(), 10);
    });

    test('a number entered by hand continues from there', () async {
      await make('1');
      await make('500');
      expect(await svc.getHighestReportNumber(), 500);
    });

    test('empty and non-numeric numbers are ignored', () async {
      await make('7');
      await make('');
      await make('abc');
      expect(await svc.getHighestReportNumber(), 7);
    });

    test('each user has their own sequence', () async {
      await make('30', user: 'userA');
      await make('5', user: 'userB');
      DatabaseService.debugUserId = 'userA';
      expect(await svc.getHighestReportNumber(), 30);
      DatabaseService.debugUserId = 'userB';
      expect(await svc.getHighestReportNumber(), 5);
    });
  });

  group('sync bookkeeping', () {
    final sync = SyncService.instance;

    test('everything synced -> nothing to upload', () async {
      final c = await svc.createClient(_client('A'), firestoreId: 'c1');
      await svc.createForm(_form(c, '1'), firestoreId: 'f1');

      final s = await sync.getUnsyncedSummary();
      expect(s['totalClients'], 0);
      expect(s['totalForms'], 0);
    });

    test('a new client with new forms is counted once, with its forms', () async {
      final c = await svc.createClient(_client('New'));
      await svc.createForm(_form(c, '1'));
      await svc.createForm(_form(c, '2'));

      final s = await sync.getUnsyncedSummary();
      expect(s['totalClients'], 1);
      expect(s['totalForms'], 2);
      final entry = (s['clients'] as List).single as Map;
      expect(entry['formCount'], 2);
      expect(entry['name'], 'New Test');
    });

    test('a synced client with ONE edited form shows up (the bug that lost edits)', () async {
      final c = await svc.createClient(_client('A'), firestoreId: 'c1');
      final f1 = await svc.createForm(_form(c, '1'), firestoreId: 'f1');
      await svc.createForm(_form(c, '2'), firestoreId: 'f2');

      await svc.saveFormData(f1, {'producator': 'Bosch'});

      final s = await sync.getUnsyncedSummary();
      expect(s['totalClients'], 1);
      expect(s['totalForms'], 1);
      expect(((s['clients'] as List).single as Map)['clientAlreadySynced'], isTrue);
    });

    test('an edited synced client is listed as needing upload', () async {
      final id = await svc.createClient(_client('A'), firestoreId: 'c1');
      await svc.updateClient((await svc.getClient(id))!.copyWith(cif: 'RO1'));

      expect((await sync.getUnsyncedSummary())['totalClients'], 1);
    });

    test('marking client and form as uploaded empties the summary again', () async {
      final c = await svc.createClient(_client('A'));
      final f = await svc.createForm(_form(c, '1'));

      await svc.updateClientFirestoreId(c, 'cloud-c');
      await svc.updateFormFirestoreId(f, 'cloud-f');

      final s = await sync.getUnsyncedSummary();
      expect(s['totalClients'], 0);
      expect(s['totalForms'], 0);
      expect((await row('clients', c))['firestore_id'], 'cloud-c');
    });

    test('only the current user\'s data is counted', () async {
      await svc.createClient(_client('Mine'));
      DatabaseService.debugUserId = 'userB';
      final b = await svc.createClient(_client('Theirs'));
      await svc.createForm(_form(b, '1'));

      DatabaseService.debugUserId = 'userA';
      final s = await sync.getUnsyncedSummary();
      expect(s['totalClients'], 1, reason: 'userB\'s client must not be offered for upload by userA');
      expect(s['totalForms'], 0);
    });
  });

  group('SyncService local operations', () {
    final sync = SyncService.instance;

    test('createClient / updateClient / deleteClient round trip', () async {
      final idStr = await sync.createClient(_client('Ion', cif: 'RO1'));
      final id = int.parse(idStr);

      expect(await sync.updateClient((await svc.getClient(id))!.copyWith(representative: 'R')), isTrue);
      expect((await svc.getClient(id))!.representative, 'R');

      expect(await sync.deleteClient(idStr), isTrue);
      expect(await svc.getClient(id), isNull);
    });

    test('non-numeric ids are rejected without touching data', () async {
      await svc.createClient(_client('Keep'));
      expect(await sync.deleteClient('not-a-number'), isFalse);
      expect(await sync.updateClient(_client('X').copyWith(id: 'zzz')), isFalse);
      expect((await svc.getAllClients()).length, 1);
    });

    test('createForm links the form to the local client id', () async {
      final c = await svc.createClient(_client('Ion'));
      final fid = int.parse(await sync.createForm(_form(0, '1'), c));
      expect((await svc.getForm(fid))!.clientId, '$c');
    });

    test('loadClients / searchClients go through the local database', () async {
      await sync.createClient(_client('Ion', cif: 'RO777'));
      expect((await sync.loadClients()).length, 1);
      expect((await sync.searchClients('RO777')).single.firstName, 'Ion');
    });
  });
}

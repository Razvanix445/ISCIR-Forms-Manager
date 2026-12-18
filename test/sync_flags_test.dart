// Runs sqflite on the desktop through sqflite_common_ffi.
// On Windows this needs sqlite3.dll to be reachable (e.g. on PATH):
//   PATH="$PATH:/c/Python313/DLLs" flutter test test/sync_flags_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:iscir_forms_app/models/client.dart';
import 'package:iscir_forms_app/models/form.dart';
import 'package:iscir_forms_app/services/database_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<int> _needsSync(Database db, int formId) async {
  final rows = await db.query('forms', columns: ['needs_sync'], where: 'id = ?', whereArgs: [formId]);
  return rows.first['needs_sync'] as int;
}

Future<String> _updatedAt(Database db, int formId) async {
  final rows = await db.query('forms', columns: ['updated_at'], where: 'id = ?', whereArgs: [formId]);
  return rows.first['updated_at'] as String;
}

void main() {
  late Database db;
  late int formId;
  final longAgo = DateTime(2020, 1, 1);

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    DatabaseService.debugUserId = 'test-user';
    db = await DatabaseService.debugOpenInMemory();

    // A client and a form that are ALREADY in the cloud (needs_sync = 0).
    final clientId = await DatabaseService.instance.createClient(
      Client(
        firstName: 'Ion',
        lastName: 'Popescu',
        email: '',
        address: '',
        street: '',
        phone: '',
        installationLocation: '',
        holder: '',
        createdAt: longAgo,
        updatedAt: longAgo,
      ),
      firestoreId: 'cloud-client-1',
    );

    formId = await DatabaseService.instance.createForm(
      ISCIRForm(
        clientId: clientId.toString(),
        reportNumber: '1',
        reportDate: longAgo,
        createdAt: longAgo,
        updatedAt: longAgo,
      ),
      firestoreId: 'cloud-form-1',
    );
  });

  tearDown(() async {
    await db.close();
    DatabaseService.debugUseDatabase(null);
    DatabaseService.debugUserId = null;
  });

  test('a form downloaded/uploaded earlier starts as synced', () async {
    expect(await _needsSync(db, formId), 0);
  });

  test('editing an already-synced form flags it for the next upload', () async {
    await DatabaseService.instance.saveFormData(formId, {'producator': 'Viessmann'});

    expect(await _needsSync(db, formId), 1);
    expect(await _updatedAt(db, formId), isNot(longAgo.toIso8601String()));
    expect((await DatabaseService.instance.getFormData(formId))['producator'], 'Viessmann');
  });

  test('saving a single field also flags the form', () async {
    await DatabaseService.instance.saveFormField(formId, 'model', 'Vitodens');

    expect(await _needsSync(db, formId), 1);
  });

  test('saving data coming FROM the cloud does not flag the form', () async {
    await DatabaseService.instance.saveFormData(formId, {'producator': 'Bosch'}, markNeedsSync: false);

    expect(await _needsSync(db, formId), 0);
    expect((await DatabaseService.instance.getFormData(formId))['producator'], 'Bosch');
  });

  test('saving nothing does not flag the form', () async {
    await DatabaseService.instance.saveFormData(formId, {});

    expect(await _needsSync(db, formId), 0);
  });

  test('marking the form as uploaded clears the flag again', () async {
    await DatabaseService.instance.saveFormData(formId, {'tip': 'A'});
    expect(await _needsSync(db, formId), 1);

    await DatabaseService.instance.updateFormFirestoreId(formId, 'cloud-form-1');

    expect(await _needsSync(db, formId), 0);
  });

  test('editing one form leaves the other forms untouched', () async {
    final otherId = await DatabaseService.instance.createForm(
      ISCIRForm(
        clientId: '1',
        reportNumber: '2',
        reportDate: longAgo,
        createdAt: longAgo,
        updatedAt: longAgo,
      ),
      firestoreId: 'cloud-form-2',
    );

    await DatabaseService.instance.saveFormData(formId, {'tip': 'A'});

    expect(await _needsSync(db, formId), 1);
    expect(await _needsSync(db, otherId), 0);
  });
}

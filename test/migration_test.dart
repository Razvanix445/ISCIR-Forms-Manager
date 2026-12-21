// Migrations run on real SQLite files through sqflite_common_ffi.
// On Windows: PATH="$PATH:/c/Python313/DLLs" flutter test test/migration_v7_test.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:iscir_forms_app/models/client.dart';
import 'package:iscir_forms_app/services/database_service.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const _iso = '2025-03-01T10:00:00.000';

/// The clients/forms/form_data schema exactly as version 6 created it.
Future<void> _createV6Schema(Database db) async {
  await db.execute('''
    CREATE TABLE clients (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      user_id TEXT NOT NULL,
      firestore_id TEXT UNIQUE,
      first_name TEXT, last_name TEXT, email TEXT, address TEXT, street TEXT,
      phone TEXT, installation_location TEXT, holder TEXT,
      created_at TEXT, updated_at TEXT,
      needs_sync INTEGER DEFAULT 1
    )''');
  await db.execute('''
    CREATE TABLE forms (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      user_id TEXT NOT NULL,
      firestore_id TEXT UNIQUE,
      client_id INTEGER,
      client_firestore_id TEXT,
      form_type TEXT, report_number TEXT, report_date TEXT,
      created_at TEXT, updated_at TEXT,
      needs_sync INTEGER DEFAULT 1,
      FOREIGN KEY (client_id) REFERENCES clients (id)
    )''');
  await db.execute('''
    CREATE TABLE form_data (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      form_id INTEGER, field_name TEXT, field_value TEXT,
      FOREIGN KEY (form_id) REFERENCES forms (id),
      UNIQUE(form_id, field_name)
    )''');
}

/// Version 5 had no needs_sync columns yet.
Future<void> _createV5Schema(Database db) async {
  await db.execute('''
    CREATE TABLE clients (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      user_id TEXT NOT NULL,
      firestore_id TEXT UNIQUE,
      first_name TEXT, last_name TEXT, email TEXT, address TEXT, street TEXT,
      phone TEXT, installation_location TEXT, holder TEXT,
      created_at TEXT, updated_at TEXT
    )''');
  await db.execute('''
    CREATE TABLE forms (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      user_id TEXT NOT NULL,
      firestore_id TEXT UNIQUE,
      client_id INTEGER,
      client_firestore_id TEXT,
      form_type TEXT, report_number TEXT, report_date TEXT,
      created_at TEXT, updated_at TEXT
    )''');
  await db.execute('''
    CREATE TABLE form_data (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      form_id INTEGER, field_name TEXT, field_value TEXT,
      UNIQUE(form_id, field_name)
    )''');
}

/// Creates a database file with [version]'s schema and some realistic rows.
Future<void> _buildOldDb(String path, int version) async {
  final db = await databaseFactoryFfi.openDatabase(
    path,
    options: OpenDatabaseOptions(
      version: version,
      onCreate: (db, _) => version == 6 ? _createV6Schema(db) : _createV5Schema(db),
    ),
  );

  Map<String, Object?> client(String first, String last, String user, {String? fid, int? needsSync}) => {
        'user_id': user,
        'firestore_id': fid,
        'first_name': first,
        'last_name': last,
        'email': '${first.toLowerCase()}@mail.ro',
        'address': 'Baia Mare',
        'street': 'Str. Florilor 3',
        'phone': '0722000111',
        'installation_location': 'Bucătărie',
        'holder': '$first $last',
        'created_at': _iso,
        'updated_at': _iso,
        if (needsSync != null) 'needs_sync': needsSync,
      };

  // 1: already in the cloud, 2: never uploaded, 3: belongs to another user
  await db.insert('clients', client('Ion', 'Popescu', 'userA', fid: 'cloud-1', needsSync: version == 6 ? 0 : null));
  await db.insert('clients', client('Maria', 'Ionescu', 'userA', needsSync: version == 6 ? 1 : null));
  await db.insert('clients', client('Andrei', 'Pop', 'userB', fid: 'cloud-3', needsSync: version == 6 ? 0 : null));

  Map<String, Object?> form(int clientId, String number, {String? fid, int? needsSync}) => {
        'user_id': 'userA',
        'firestore_id': fid,
        'client_id': clientId,
        'form_type': 'Anexa 3',
        'report_number': number,
        'report_date': _iso,
        'created_at': _iso,
        'updated_at': _iso,
        if (needsSync != null) 'needs_sync': needsSync,
      };

  final f1 = await db.insert('forms', form(1, '41', fid: 'cloud-form-1', needsSync: version == 6 ? 0 : null));
  final f2 = await db.insert('forms', form(2, '42', needsSync: version == 6 ? 1 : null));
  for (final f in [f1, f2]) {
    await db.insert('form_data', {'form_id': f, 'field_name': 'producator', 'field_value': 'Viessmann'});
    await db.insert('form_data', {'form_id': f, 'field_name': 'putere', 'field_value': '24'});
  }

  await db.close();
}

Future<int> _count(Database db, String table, [String? where]) async {
  final r = await db.rawQuery('SELECT COUNT(*) c FROM $table${where == null ? '' : ' WHERE $where'}');
  return r.first['c'] as int;
}

Future<List<String>> _columns(Database db, String table) async {
  final r = await db.rawQuery('PRAGMA table_info($table)');
  return r.map((row) => row['name'] as String).toList();
}

void main() {
  late Directory tmp;
  late String dbPath;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('iscir_mig_');
    dbPath = p.join(tmp.path, 'iscir_forms.db');
    DatabaseService.debugUserId = 'userA';
  });

  tearDown(() async {
    await DatabaseService.instance.database.then((d) => d.close()).catchError((_) {});
    DatabaseService.debugUseDatabase(null);
    DatabaseService.debugUserId = null;
    if (tmp.existsSync()) tmp.deleteSync(recursive: true);
  });

  group('v6 -> current (existing installation)', () {
    late Database db;

    setUp(() async {
      await _buildOldDb(dbPath, 6);
      db = await DatabaseService.debugOpenAtPath(dbPath);
    });

    test('schema is upgraded to the current version with the new columns', () async {
      expect(await db.getVersion(), 11);
      final cols = await _columns(db, 'clients');
      expect(cols, containsAll(['cif', 'representative', 'county', 'street_number', 'block', 'apartment', 'id_series', 'id_number', 'apparatus_manufacturer', 'apparatus_model', 'apparatus_serial', 'apparatus_type', 'apparatus_power', 'apparatus_fuel', 'apparatus_efficiency', 'apparatus_pressure', 'apparatus_air', 'apparatus_feed']));
    });

    test('no client, form or form value is lost', () async {
      expect(await _count(db, 'clients'), 3);
      expect(await _count(db, 'forms'), 2);
      expect(await _count(db, 'form_data'), 4);
    });

    test('existing clients get EMPTY (not null) cif and representative', () async {
      final rows = await db.query('clients');
      for (final row in rows) {
        expect(row['cif'], '');
        expect(row['representative'], '');
      }

      final clients = await DatabaseService.instance.getAllClients();
      expect(clients.map((c) => c.cif), everyElement(''));
      expect(clients.map((c) => c.representative), everyElement(''));
      expect(clients.map((c) => c.apparatusManufacturer), everyElement(''));
      expect(clients.every((c) => !c.hasApparatus), isTrue);
    });

    test('old values, ids, cloud ids and sync flags are untouched', () async {
      final ion = (await db.query('clients', where: 'first_name = ?', whereArgs: ['Ion'])).single;
      expect(ion['last_name'], 'Popescu');
      expect(ion['email'], 'ion@mail.ro');
      expect(ion['street'], 'Str. Florilor 3');
      expect(ion['installation_location'], 'Bucătărie');
      expect(ion['firestore_id'], 'cloud-1');
      expect(ion['needs_sync'], 0, reason: 'a synced client must stay synced');

      final maria = (await db.query('clients', where: 'first_name = ?', whereArgs: ['Maria'])).single;
      expect(maria['firestore_id'], isNull);
      expect(maria['needs_sync'], 1, reason: 'an unsynced client must stay unsynced');
    });

    test('forms and their data are still readable through the service', () async {
      final forms = await DatabaseService.instance.getFormsByClientId(1);
      expect(forms.single.reportNumber, '41');
      expect(forms.single.formData['producator'], 'Viessmann');
      expect(forms.single.formData['putere'], '24');
    });

    test('a backup of the v6 file was made BEFORE migrating, with the old data', () async {
      final backups = Directory(p.join(tmp.path, 'backups')).listSync().whereType<File>().toList();
      expect(backups.length, 1);
      expect(p.basename(backups.single.path), startsWith('iscir_forms_v6_before_v11_'));

      final old = await databaseFactoryFfi.openDatabase(
        backups.single.path,
        options: OpenDatabaseOptions(readOnly: true),
      );
      expect(await old.getVersion(), 6);
      expect(await _columns(old, 'clients'), isNot(contains('cif')));
      expect(await _count(old, 'clients'), 3);
      expect(await _count(old, 'forms'), 2);
      expect(await _count(old, 'form_data'), 4);
      await old.close();
    });

    test('reopening the migrated database does not migrate or back up again', () async {
      await db.close();
      DatabaseService.debugUseDatabase(null);

      final again = await DatabaseService.debugOpenAtPath(dbPath);

      expect(await again.getVersion(), 11);
      expect(await _count(again, 'clients'), 3);
      expect(Directory(p.join(tmp.path, 'backups')).listSync().length, 1);
    });

    test('old clients can be edited to add a CIF and saved/loaded back', () async {
      final ion = (await DatabaseService.instance.getAllClients()).firstWhere((c) => c.firstName == 'Ion');

      await DatabaseService.instance.updateClient(
        ion.copyWith(cif: 'RO12345678', representative: 'Vasile Pop'),
      );

      final reloaded = (await DatabaseService.instance.getClient(int.parse(ion.id!)))!;
      expect(reloaded.cif, 'RO12345678');
      expect(reloaded.representative, 'Vasile Pop');
      expect(reloaded.firstName, 'Ion');
      // editing flags it for upload, as for any other change
      final row = (await db.query('clients', where: 'id = ?', whereArgs: [ion.id])).single;
      expect(row['needs_sync'], 1);
      expect(row['firestore_id'], 'cloud-1');
    });
  });

  group('v5 -> current (chained migration)', () {
    test('runs every step; sync flags follow the cloud id; cif is empty', () async {
      await _buildOldDb(dbPath, 5);
      final db = await DatabaseService.debugOpenAtPath(dbPath);

      expect(await db.getVersion(), 11);
      expect(await _count(db, 'clients'), 3);

      final ion = (await db.query('clients', where: 'first_name = ?', whereArgs: ['Ion'])).single;
      final maria = (await db.query('clients', where: 'first_name = ?', whereArgs: ['Maria'])).single;
      expect(ion['needs_sync'], 0, reason: 'has a firestore_id -> already synced');
      expect(maria['needs_sync'], 1, reason: 'no firestore_id -> must be uploaded');
      expect(ion['cif'], '');

      final form1 = (await db.query('forms', where: 'report_number = ?', whereArgs: ['41'])).single;
      final form2 = (await db.query('forms', where: 'report_number = ?', whereArgs: ['42'])).single;
      expect(form1['needs_sync'], 0);
      expect(form2['needs_sync'], 1);

      final backup = Directory(p.join(tmp.path, 'backups')).listSync().single.path;
      expect(p.basename(backup), startsWith('iscir_forms_v5_before_v11_'));
    });
  });

  test('upgrading copies the data typed in an old contract to the client', () async {
    await _buildOldDb(dbPath, 6);
    final old = await databaseFactoryFfi.openDatabase(dbPath);
    final form = (await old.query('forms', where: 'report_number = ?', whereArgs: ['41'])).single;
    for (final e in {'beneficiar_nume': 'X', 'judet': 'Maramureș', 'nr': '12', 'buletin_seria': 'MM', 'strada': 'Alta'}.entries) {
      await old.insert('form_data', {'form_id': form['id'], 'field_name': e.key, 'field_value': e.value});
    }
    final before = (await old.query('clients', where: 'id = ?', whereArgs: [form['client_id']])).single;
    await old.close();

    final db = await DatabaseService.debugOpenAtPath(dbPath);
    final after = (await db.query('clients', where: 'id = ?', whereArgs: [form['client_id']])).single;

    expect(after['county'], 'Maramureș');
    expect(after['street_number'], '12');
    expect(after['id_series'], 'MM');
    expect(after['needs_sync'], 1);
    if ((before['street'] ?? '').toString().isNotEmpty) {
      expect(after['street'], before['street'], reason: 'values the client has are kept');
    }
  });

  group('fresh install', () {
    test('creates the current schema directly and makes no backup', () async {
      final db = await DatabaseService.debugOpenAtPath(dbPath);

      expect(await db.getVersion(), 11);
      expect(await _columns(db, 'clients'), containsAll(['cif', 'representative']));
      expect(await _count(db, 'clients'), 0);
      expect(Directory(p.join(tmp.path, 'backups')).existsSync(), isFalse);

      final id = await DatabaseService.instance.createClient(Client(
        firstName: 'Nou',
        lastName: 'Client',
        email: '',
        address: 'Cluj',
        street: '',
        phone: '',
        installationLocation: 'Pivniță',
        holder: 'Nou Client',
        cif: 'RO999',
        representative: 'Ana Rep',
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 1, 1),
      ));
      final saved = (await DatabaseService.instance.getClient(id))!;
      expect(saved.cif, 'RO999');
      expect(saved.representative, 'Ana Rep');
    });

    test('a client created WITHOUT cif/representative stores empty strings', () async {
      await DatabaseService.debugOpenAtPath(dbPath);
      final id = await DatabaseService.instance.createClient(Client(
        firstName: 'Fără',
        lastName: 'Firmă',
        email: '',
        address: 'Cluj',
        street: '',
        phone: '',
        installationLocation: 'x',
        holder: 'y',
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 1, 1),
      ));
      final db = await DatabaseService.instance.database;
      final row = (await db.query('clients', where: 'id = ?', whereArgs: [id])).single;
      expect(row['cif'], '');
      expect(row['representative'], '');
    });
  });
}

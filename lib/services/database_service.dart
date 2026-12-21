import 'dart:io';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../models/client.dart';
import '../models/client_search.dart';
import '../models/form.dart';
import 'db_backup_service.dart';

class DatabaseService {
  static final DatabaseService instance = DatabaseService._();
  static Database? _database;

  DatabaseService._();

  /// Tests only: pretend this user is logged in (avoids touching Firebase).
  @visibleForTesting
  static String? debugUserId;

  /// Tests only: use an already opened database instead of the app's file.
  @visibleForTesting
  static void debugUseDatabase(Database? db) => _database = db;

  /// Tests only: opens an empty in-memory database with the current schema and
  /// makes the service use it. Needs a `databaseFactory` to be set up first.
  @visibleForTesting
  static Future<Database> debugOpenInMemory() async {
    final db = await openDatabase(
      inMemoryDatabasePath,
      version: _dbVersion,
      onCreate: instance._onCreate,
    );
    _database = db;
    return db;
  }

  /// Get current user ID from Firebase Auth
  String? get _currentUserId => debugUserId ?? FirebaseAuth.instance.currentUser?.uid;

  /// The logged-in user; sync queries must be scoped to it so that accounts
  /// sharing one device never upload each other's data.
  String? get currentUserId => _currentUserId;

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  /// Current schema version. Bump it together with a new step in [_onUpgrade].
  /// Version 6 - added needs_sync column
  /// Version 7 - added clients.cif and clients.representative
  /// Version 8 - added the client's apparatus columns (apparatus_*)
  /// Version 9 - apparatus efficiency, pressure, air and feed type
  /// Version 10 - deleted_records, so deletions reach the cloud
  /// Version 11 - address parts and ID card data on the client
  static const int _dbVersion = 11;

  static const _contractColumns = ['county', 'street_number', 'block', 'apartment', 'id_series', 'id_number'];

  static const _apparatusColumnsV9 = [
    'apparatus_efficiency',
    'apparatus_pressure',
    'apparatus_air',
    'apparatus_feed',
  ];

  static const _apparatusColumns = [
    'apparatus_manufacturer',
    'apparatus_model',
    'apparatus_serial',
    'apparatus_type',
    'apparatus_power',
    'apparatus_fuel',
  ];

  Future<Database> _initDatabase() async {
    final dbPath = await getDatabasesPath();
    return _openAt(join(dbPath, 'iscir_forms.db'));
  }

  /// Tests only: opens the database file at [path] exactly like the app does
  /// (pre-migration backup + migrations) and makes the service use it.
  @visibleForTesting
  static Future<Database> debugOpenAtPath(String path) async {
    final db = await instance._openAt(path);
    _database = db;
    return db;
  }

  Future<Database> _openAt(String path) async {
    // Safety copy of the existing data BEFORE any migration touches it.
    await DbBackupService.backupBeforeMigration(
      dbFile: File(path),
      targetVersion: _dbVersion,
    );

    return await openDatabase(
      path,
      version: _dbVersion,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
  }

  Future<void> _onCreate(Database db, int version) async {
    /// Clients table
    await db.execute('''
      CREATE TABLE clients (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        user_id TEXT NOT NULL,
        firestore_id TEXT UNIQUE,
        first_name TEXT,
        last_name TEXT,
        email TEXT,
        address TEXT,
        street TEXT,
        phone TEXT,
        installation_location TEXT,
        holder TEXT,
        created_at TEXT,
        updated_at TEXT,
        needs_sync INTEGER DEFAULT 1,
        cif TEXT DEFAULT '',
        representative TEXT DEFAULT '',
        apparatus_manufacturer TEXT DEFAULT '',
        apparatus_model TEXT DEFAULT '',
        apparatus_serial TEXT DEFAULT '',
        apparatus_type TEXT DEFAULT '',
        apparatus_power TEXT DEFAULT '',
        apparatus_fuel TEXT DEFAULT '',
        apparatus_efficiency TEXT DEFAULT '',
        apparatus_pressure TEXT DEFAULT '',
        apparatus_air TEXT DEFAULT '',
        apparatus_feed TEXT DEFAULT '',
        county TEXT DEFAULT '',
        street_number TEXT DEFAULT '',
        block TEXT DEFAULT '',
        apartment TEXT DEFAULT '',
        id_series TEXT DEFAULT '',
        id_number TEXT DEFAULT ''
      )
    ''');

    /// Forms table
    await db.execute('''
      CREATE TABLE forms (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        user_id TEXT NOT NULL,
        firestore_id TEXT UNIQUE,
        client_id INTEGER,
        client_firestore_id TEXT,
        form_type TEXT,
        report_number TEXT,
        report_date TEXT,
        created_at TEXT,
        updated_at TEXT,
        needs_sync INTEGER DEFAULT 1,
        FOREIGN KEY (client_id) REFERENCES clients (id)
      )
    ''');

    /// Form data table
    await db.execute('''
      CREATE TABLE form_data (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        form_id INTEGER,
        field_name TEXT,
        field_value TEXT,
        FOREIGN KEY (form_id) REFERENCES forms (id),
        UNIQUE(form_id, field_name)
      )
    ''');

    await _createDeletedRecords(db);
  }

  /// Cloud records deleted on this device. `synced = 0` until the upload has
  /// marked them as deleted in the cloud.
  Future<void> _createDeletedRecords(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE deleted_records (
        user_id TEXT NOT NULL,
        kind TEXT NOT NULL,
        firestore_id TEXT NOT NULL,
        deleted_at TEXT,
        synced INTEGER DEFAULT 0,
        PRIMARY KEY (user_id, kind, firestore_id)
      )
    ''');
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      // Add user_id columns for multi-tenancy
      await db.execute('ALTER TABLE clients ADD COLUMN user_id TEXT');
      await db.execute('ALTER TABLE forms ADD COLUMN user_id TEXT');

      // Set default user_id for existing records
      final currentUser = FirebaseAuth.instance.currentUser;
      if (currentUser != null) {
        await db.update('clients', {'user_id': currentUser.uid});
        await db.update('forms', {'user_id': currentUser.uid});
      }
    }

    if (oldVersion < 3) {
      // Add firestore_id columns for cloud sync
      await db.execute('ALTER TABLE clients ADD COLUMN firestore_id TEXT UNIQUE');
      await db.execute('ALTER TABLE forms ADD COLUMN firestore_id TEXT UNIQUE');
    }

    if (oldVersion < 4) {
      // Add client_firestore_id to forms for easier lookups
      await db.execute('ALTER TABLE forms ADD COLUMN client_firestore_id TEXT');
    }

    if (oldVersion < 5) {
      // Remove sync_queue table if it exists
      await db.execute('DROP TABLE IF EXISTS sync_queue');
    }

    if (oldVersion < 6) {
      // Add needs_sync column for tracking modified clients
      await db.execute('ALTER TABLE clients ADD COLUMN needs_sync INTEGER DEFAULT 1');
      await db.execute('ALTER TABLE forms ADD COLUMN needs_sync INTEGER DEFAULT 1');

      // Mark existing clients without firestore_id as needing sync
      await db.execute('UPDATE clients SET needs_sync = 1 WHERE firestore_id IS NULL OR firestore_id = ""');
      await db.execute('UPDATE forms SET needs_sync = 1 WHERE firestore_id IS NULL OR firestore_id = ""');

      // Mark existing clients WITH firestore_id as synced
      await db.execute('UPDATE clients SET needs_sync = 0 WHERE firestore_id IS NOT NULL AND firestore_id != ""');
      await db.execute('UPDATE forms SET needs_sync = 0 WHERE firestore_id IS NOT NULL AND firestore_id != ""');
    }

    if (oldVersion < 7) {
      // Optional company data. Purely additive: existing clients keep every
      // value and simply get empty strings (DEFAULT fills the old rows), and
      // their needs_sync flag is left untouched.
      await db.execute("ALTER TABLE clients ADD COLUMN cif TEXT DEFAULT ''");
      await db.execute("ALTER TABLE clients ADD COLUMN representative TEXT DEFAULT ''");
    }

    if (oldVersion < 8) {
      // Apparatus data per client: additive, old rows get empty strings.
      for (final column in _apparatusColumns) {
        await db.execute("ALTER TABLE clients ADD COLUMN $column TEXT DEFAULT ''");
      }
    }

    if (oldVersion < 9) {
      // Same idea as v8: more optional apparatus values, empty for old rows.
      for (final column in _apparatusColumnsV9) {
        await db.execute("ALTER TABLE clients ADD COLUMN $column TEXT DEFAULT ''");
      }
    }

    if (oldVersion < 10) {
      await _createDeletedRecords(db);
    }

    if (oldVersion < 11) {
      for (final column in _contractColumns) {
        await db.execute("ALTER TABLE clients ADD COLUMN $column TEXT DEFAULT ''");
      }
      await _copyContractDataToClients(db);
      await _copyPvDataToClients(db);
    }
  }

  /// Same for the phone and apparatus typed in older PVs.
  Future<void> _copyPvDataToClients(Database db) async {
    const fields = {
      'telefon': 'phone',
      'marca': 'apparatus_manufacturer',
      'model': 'apparatus_model',
      'serie': 'apparatus_serial',
    };
    final reports = await db.rawQuery('SELECT DISTINCT f.id, f.client_id, f.updated_at FROM forms f '
        "JOIN form_data d ON d.form_id = f.id WHERE d.field_name = 'locatia' ORDER BY f.updated_at DESC");
    for (final report in reports) {
      await _fillClient(db, report, fields);
    }
  }

  /// Copies the values of one saved form to its client, only where it is empty.
  Future<void> _fillClient(Database db, Map<String, Object?> form, Map<String, String> fields) async {
    final clients = await db.query('clients', where: 'id = ?', whereArgs: [form['client_id']]);
    if (clients.isEmpty) return;
    final rows = await db.query('form_data', where: 'form_id = ?', whereArgs: [form['id']]);
    final data = {for (final r in rows) r['field_name']: (r['field_value'] ?? '').toString().trim()};
    final changes = <String, Object?>{};
    for (final field in fields.entries) {
      final value = data[field.key] ?? '';
      if (value.isNotEmpty && (clients.single[field.value] ?? '').toString().trim().isEmpty) {
        changes[field.value] = value;
      }
    }
    if (changes.isNotEmpty) {
      changes['needs_sync'] = 1;
      await db.update('clients', changes, where: 'id = ?', whereArgs: [form['client_id']]);
    }
  }

  /// The beneficiary data used to be typed in each service contract. Copies it
  /// to the client (newest contract first), filling only empty values.
  Future<void> _copyContractDataToClients(Database db) async {
    const fields = {
      'beneficiar_localitate': 'address',
      'strada': 'street',
      'judet': 'county',
      'nr': 'street_number',
      'bloc': 'block',
      'apartament': 'apartment',
      'buletin_seria': 'id_series',
      'buletin_numar': 'id_number',
      'cif': 'cif',
      'reprezentant': 'representative',
    };
    final contracts = await db.rawQuery('SELECT DISTINCT f.id, f.client_id, f.updated_at FROM forms f '
        "JOIN form_data d ON d.form_id = f.id WHERE d.field_name = 'beneficiar_nume' ORDER BY f.updated_at DESC");
    for (final contract in contracts) {
      await _fillClient(db, contract, fields);
    }
  }

  /// ============================================
  /// CLIENT OPERATIONS
  /// ============================================

  Future<int> createClient(Client client, {String? firestoreId}) async {
    if (_currentUserId == null) {
      throw Exception('No user logged in');
    }

    final db = await database;
    final clientMap = client.toMap();
    clientMap['user_id'] = _currentUserId;

    if (firestoreId != null) {
      clientMap['firestore_id'] = firestoreId;
      clientMap['needs_sync'] = 0;  // Already synced from cloud
    } else {
      clientMap['needs_sync'] = 1;  // Needs upload
    }

    return await db.insert('clients', clientMap);
  }

  Future<void> updateClient(Client client) async {
    if (_currentUserId == null) {
      throw Exception('No user logged in');
    }

    final db = await database;
    final localId = int.tryParse(client.id!);

    if (localId == null) {
      throw Exception('Invalid client ID');
    }

    final clientMap = client.toMap();
    clientMap['needs_sync'] = 1;  // Mark as needing sync

    await db.update(
      'clients',
      clientMap,
      where: 'id = ? AND user_id = ?',
      whereArgs: [localId, _currentUserId],
    );
  }

  Future<void> deleteClient(int localId) async {
    if (_currentUserId == null) {
      throw Exception('No user logged in');
    }

    final db = await database;

    await db.transaction((txn) async {
      final forms = await txn.query(
        'forms',
        columns: ['id'],
        where: 'client_id = ? AND user_id = ?',
        whereArgs: [localId, _currentUserId],
      );
      for (final form in forms) {
        await _deleteFormRows(txn, form['id'] as int);
      }

      await _recordDeletion(txn, 'clients', localId);
      await txn.delete(
        'clients',
        where: 'id = ? AND user_id = ?',
        whereArgs: [localId, _currentUserId],
      );
    });
  }

  /// Remembers that the row about to be deleted exists in the cloud too.
  Future<void> _recordDeletion(DatabaseExecutor db, String table, int localId) async {
    final rows = await db.query(
      table,
      columns: ['firestore_id'],
      where: 'id = ? AND user_id = ?',
      whereArgs: [localId, _currentUserId],
    );
    final cloudId = rows.isEmpty ? null : rows.first['firestore_id'] as String?;
    if (cloudId == null || cloudId.isEmpty) return;

    await db.insert(
      'deleted_records',
      {
        'user_id': _currentUserId,
        'kind': table,
        'firestore_id': cloudId,
        'deleted_at': DateTime.now().toIso8601String(),
        'synced': 0,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// One form and its field values (the field values first).
  Future<void> _deleteFormRows(DatabaseExecutor db, int formId) async {
    await _recordDeletion(db, 'forms', formId);
    final owned = await db.query(
      'forms',
      columns: ['id'],
      where: 'id = ? AND user_id = ?',
      whereArgs: [formId, _currentUserId],
    );
    if (owned.isEmpty) return;
    await db.delete('form_data', where: 'form_id = ?', whereArgs: [formId]);
    await db.delete('forms', where: 'id = ?', whereArgs: [formId]);
  }

  /// ============================================
  /// DELETIONS AND THE CLOUD
  /// ============================================

  /// Deletions not yet sent to the cloud: `kind` is 'clients' or 'forms'.
  Future<List<({String kind, String firestoreId})>> getPendingDeletions() async {
    if (_currentUserId == null) return [];
    final db = await database;
    final rows = await db.query(
      'deleted_records',
      where: 'user_id = ? AND synced = 0',
      whereArgs: [_currentUserId],
    );
    return [
      for (final r in rows) (kind: r['kind'] as String, firestoreId: r['firestore_id'] as String),
    ];
  }

  Future<void> markDeletionSynced(String kind, String firestoreId) async {
    final db = await database;
    await db.update(
      'deleted_records',
      {'synced': 1},
      where: 'user_id = ? AND kind = ? AND firestore_id = ?',
      whereArgs: [_currentUserId, kind, firestoreId],
    );
  }

  /// Cloud ids deleted on this device; a download must not bring them back.
  Future<Set<String>> getDeletedIds(String kind) async {
    if (_currentUserId == null) return {};
    final db = await database;
    final rows = await db.query(
      'deleted_records',
      where: 'user_id = ? AND kind = ?',
      whereArgs: [_currentUserId, kind],
    );
    return {for (final r in rows) r['firestore_id'] as String};
  }

  /// Removes local copies of records that another device deleted. A record
  /// with changes that were never uploaded is kept. Returns the local ids of
  /// the removed forms (their generated PDFs can be removed too) and the
  /// number of removed clients.
  Future<({List<int> formIds, int clients})> applyCloudDeletions({
    Set<String> clientIds = const {},
    Set<String> formIds = const {},
  }) async {
    if (_currentUserId == null) return (formIds: <int>[], clients: 0);
    final db = await database;
    final removedForms = <int>[];
    var removedClients = 0;

    await db.transaction((txn) async {
      Future<void> removeForm(int id) async {
        await txn.delete('form_data', where: 'form_id = ?', whereArgs: [id]);
        await txn.delete('forms', where: 'id = ?', whereArgs: [id]);
        removedForms.add(id);
      }

      final forms = await txn.query('forms',
          columns: ['id', 'firestore_id'], where: 'user_id = ? AND needs_sync = 0', whereArgs: [_currentUserId]);
      for (final f in forms) {
        if (formIds.contains(f['firestore_id'])) await removeForm(f['id'] as int);
      }

      final clients = await txn.query('clients',
          columns: ['id', 'firestore_id'], where: 'user_id = ? AND needs_sync = 0', whereArgs: [_currentUserId]);
      for (final c in clients) {
        if (!clientIds.contains(c['firestore_id'])) continue;
        final id = c['id'] as int;
        final own = await txn.query('forms',
            columns: ['id', 'needs_sync'], where: 'client_id = ? AND user_id = ?', whereArgs: [id, _currentUserId]);
        if (own.any((f) => f['needs_sync'] == 1)) continue;
        for (final f in own) {
          await removeForm(f['id'] as int);
        }
        await txn.delete('clients', where: 'id = ?', whereArgs: [id]);
        removedClients++;
      }
    });

    return (formIds: removedForms, clients: removedClients);
  }

  Future<Client?> getClient(int localId) async {
    if (_currentUserId == null) return null;

    final db = await database;
    final results = await db.query(
      'clients',
      where: 'id = ? AND user_id = ?',
      whereArgs: [localId, _currentUserId],
    );

    if (results.isEmpty) return null;
    return Client.fromMap(results.first);
  }

  Future<List<Client>> getAllClients() async {
    if (_currentUserId == null) return [];

    final db = await database;
    final results = await db.query(
      'clients',
      where: 'user_id = ?',
      whereArgs: [_currentUserId],
      orderBy: 'first_name ASC, last_name ASC',
    );

    return results.map((map) => Client.fromMap(map)).toList();
  }

  /// All clients, the most recently changed first.
  Future<List<Client>> getClientsByUpdate() async {
    if (_currentUserId == null) return [];

    final db = await database;
    final results = await db.query(
      'clients',
      where: 'user_id = ?',
      whereArgs: [_currentUserId],
      orderBy: 'updated_at DESC, id DESC',
    );

    return results.map((map) => Client.fromMap(map)).toList();
  }

  Future<List<Client>> getRecentClients({int limit = 15}) async {
    if (_currentUserId == null) return [];

    final db = await database;
    final results = await db.query(
      'clients',
      where: 'user_id = ?',
      whereArgs: [_currentUserId],
      orderBy: 'updated_at DESC',
      limit: limit,
    );

    return results.map((map) => Client.fromMap(map)).toList();
  }

  Future<List<Client>> searchClients(String query) async {
    final all = await getAllClients();
    return all.where((c) => clientMatches(c, query)).toList();
  }

  Future<void> updateClientFirestoreId(int localId, String firestoreId) async {
    if (_currentUserId == null) return;

    final db = await database;
    await db.update(
      'clients',
      {
        'firestore_id': firestoreId,
        'needs_sync': 0,  // Mark as synced
      },
      where: 'id = ? AND user_id = ?',
      whereArgs: [localId, _currentUserId],
    );
  }

  /// ============================================
  /// FORM OPERATIONS
  /// ============================================

  Future<int> createForm(ISCIRForm form, {String? firestoreId}) async {
    if (_currentUserId == null) {
      throw Exception('No user logged in');
    }

    final db = await database;
    final formMap = form.toMap();
    formMap['user_id'] = _currentUserId;

    if (firestoreId != null) {
      formMap['firestore_id'] = firestoreId;
      formMap['needs_sync'] = 0;  // Already synced from cloud
    } else {
      formMap['needs_sync'] = 1;  // Needs upload
    }

    return await db.insert('forms', formMap);
  }

  Future<void> updateForm(ISCIRForm form) async {
    if (_currentUserId == null) {
      throw Exception('No user logged in');
    }

    final db = await database;
    final localId = int.tryParse(form.id!);

    if (localId == null) {
      throw Exception('Invalid form ID');
    }

    final formMap = form.toMap();
    formMap['needs_sync'] = 1;  // Mark as needing sync

    await db.update(
      'forms',
      formMap,
      where: 'id = ? AND user_id = ?',
      whereArgs: [localId, _currentUserId],
    );
  }

  Future<void> deleteForm(int formId) async {
    if (_currentUserId == null) {
      throw Exception('No user logged in');
    }

    final db = await database;
    await db.transaction((txn) => _deleteFormRows(txn, formId));
  }

  /// Every form of the user with its field values (for the Excel register).
  Future<List<ISCIRForm>> getAllForms() async {
    if (_currentUserId == null) return [];
    final db = await database;
    final rows = await db.query('forms', columns: ['id'], where: 'user_id = ?', whereArgs: [_currentUserId]);
    final forms = <ISCIRForm>[];
    for (final row in rows) {
      final form = await getForm(row['id'] as int);
      if (form != null) forms.add(form);
    }
    return forms;
  }

  /// Gives a record its cloud id before it is written there, so that a retry
  /// after a lost connection overwrites the same document.
  Future<void> reserveFirestoreId(String table, int localId, String firestoreId) async {
    final db = await database;
    await db.update(table, {'firestore_id': firestoreId},
        where: 'id = ? AND user_id = ?', whereArgs: [localId, _currentUserId]);
  }

  Future<ISCIRForm?> getForm(int formId) async {
    if (_currentUserId == null) return null;

    final db = await database;
    final results = await db.query(
      'forms',
      where: 'id = ? AND user_id = ?',
      whereArgs: [formId, _currentUserId],
    );

    if (results.isEmpty) return null;

    final formMap = Map<String, dynamic>.from(results.first);

    // Load form data
    final formDataResults = await db.query(
      'form_data',
      where: 'form_id = ?',
      whereArgs: [formId],
    );

    final formData = <String, dynamic>{};
    for (var row in formDataResults) {
      final fieldName = row['field_name'] as String;
      final fieldValue = row['field_value'] as String;
      formData[fieldName] = fieldValue;
    }

    // Set formData as a Map, NOT as a JSON string
    formMap['formData'] = formData;

    return ISCIRForm.fromMap(formMap);
  }

  Future<List<ISCIRForm>> getFormsByClientId(int clientId) async {
    if (_currentUserId == null) return [];

    final db = await database;
    final results = await db.query(
      'forms',
      where: 'client_id = ? AND user_id = ?',
      whereArgs: [clientId, _currentUserId],
      orderBy: 'created_at DESC',
    );

    List<ISCIRForm> forms = [];

    for (var formMap in results) {
      final formId = formMap['id'] as int;

      // Load form data
      final formDataResults = await db.query(
        'form_data',
        where: 'form_id = ?',
        whereArgs: [formId],
      );

      final formData = <String, dynamic>{};
      for (var row in formDataResults) {
        final fieldName = row['field_name'] as String;
        final fieldValue = row['field_value'] as String;
        formData[fieldName] = fieldValue;
      }

      final completeFormMap = Map<String, dynamic>.from(formMap);
      // Set formData as a Map, NOT as a JSON string
      completeFormMap['formData'] = formData;

      forms.add(ISCIRForm.fromMap(completeFormMap));
    }

    return forms;
  }

  Future<void> updateFormFirestoreId(int localFormId, String firestoreId) async {
    if (_currentUserId == null) return;

    final db = await database;
    await db.update(
      'forms',
      {
        'firestore_id': firestoreId,
        'needs_sync': 0,  // Mark as synced
      },
      where: 'id = ? AND user_id = ?',
      whereArgs: [localFormId, _currentUserId],
    );
  }

  /// ============================================
  /// FORM DATA OPERATIONS
  /// ============================================

  /// Writes [formData] for [formId].
  ///
  /// By default the form is also flagged `needs_sync = 1`, so an edit to a
  /// form that was already uploaded gets picked up by the next upload. Pass
  /// `markNeedsSync: false` only when the data is a copy of what the cloud
  /// already has (i.e. while downloading).
  Future<void> saveFormData(int formId, Map<String, dynamic> formData,
      {bool markNeedsSync = true}) async {
    final db = await database;

    await db.transaction((txn) async {
      // Opening a form and leaving it saves the same values again; that must
      // not flag it as changed.
      final rows = await txn.query('form_data', where: 'form_id = ?', whereArgs: [formId]);
      final stored = {for (final r in rows) r['field_name']: r['field_value']};
      final changed = formData.entries.where((e) => stored[e.key] != e.value.toString()).toList();

      for (var entry in changed) {
        await txn.insert(
          'form_data',
          {
            'form_id': formId,
            'field_name': entry.key,
            'field_value': entry.value.toString(),
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }

      if (markNeedsSync && changed.isNotEmpty) {
        await _markFormEdited(txn, formId);
      }
    });
  }

  Future<Map<String, dynamic>> getFormData(int formId) async {
    final db = await database;
    final results = await db.query(
      'form_data',
      where: 'form_id = ?',
      whereArgs: [formId],
    );

    final formData = <String, dynamic>{};
    for (var row in results) {
      final fieldName = row['field_name'] as String;
      final fieldValue = row['field_value'] as String;
      formData[fieldName] = fieldValue;
    }

    return formData;
  }

  /// ============================================
  /// REPORT NUMBER OPERATIONS
  /// ============================================

  Future<int> getLastReportNumber([FormType type = FormType.raportIscir]) async {
    if (_currentUserId == null) return 0;

    final db = await database;
    // Old forms have 'Anexa 3' or no type at all: both are VTP.
    final others = FormType.values
        .where((t) => t != FormType.raportIscir)
        .map((t) => "'${t.code}'")
        .join(', ');
    final typeFilter = type == FormType.raportIscir
        ? "(form_type IS NULL OR form_type NOT IN ($others))"
        : "form_type = '${type.code}'";
    final result = await db.rawQuery('''
      SELECT report_number
      FROM forms 
      WHERE user_id = ? AND report_number IS NOT NULL AND report_number != ''
        AND $typeFilter
      ORDER BY CAST(report_number AS INTEGER) DESC
      LIMIT 1
    ''', [_currentUserId]);

    if (result.isEmpty) return 0;

    final reportNumber = result.first['report_number'] as String?;
    if (reportNumber == null || reportNumber.isEmpty) return 0;

    return int.tryParse(reportNumber) ?? 0;
  }

  /// Get highest report number for generating new report numbers
  /// Each type has its own counter (VTP, service contract, PV).
  Future<int> getHighestReportNumber([FormType type = FormType.raportIscir]) async {
    return await getLastReportNumber(type);
  }

  /// Save a single form field (used during form editing)
  Future<void> saveFormField(int formId, String fieldName, String fieldValue) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.insert(
        'form_data',
        {
          'form_id': formId,
          'field_name': fieldName,
          'field_value': fieldValue,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      await _markFormEdited(txn, formId);
    });
  }

  /// Flags a form as changed since its last upload.
  Future<void> _markFormEdited(DatabaseExecutor db, int formId) async {
    await db.update(
      'forms',
      {
        'needs_sync': 1,
        'updated_at': DateTime.now().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [formId],
    );
  }
}
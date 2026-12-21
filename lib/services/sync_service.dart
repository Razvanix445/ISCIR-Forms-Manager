import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'database_service.dart';
import 'firestore_service.dart';
import 'generated_documents_service.dart';
import '../models/client.dart';
import '../models/form.dart';

/// Outcome of [SyncService.manualUploadToCloud].
class UploadResult {
  int successClients = 0;
  int failClients = 0;
  int successForms = 0;
  int failForms = 0;
  int successDeletions = 0;
  int failDeletions = 0;

  /// Human readable description of every item that failed (name + reason).
  final List<String> errors = [];

  /// Clients/forms still marked as not synced AFTER the upload finished.
  int remainingClients = 0;
  int remainingForms = 0;
  int remainingDeletions = 0;

  bool get hasFailures => failClients > 0 || failForms > 0 || failDeletions > 0;

  /// True only when nothing failed and nothing is left to upload, i.e. it is
  /// safe to install an app update.
  bool get fullySynced =>
      !hasFailures && remainingClients == 0 && remainingForms == 0 && remainingDeletions == 0;
}

class SyncService {
  static final SyncService instance = SyncService._();

  SyncService._();

  final Connectivity _connectivity = Connectivity();

  /// Check if device is online
  Future<bool> isOnline() async {
    final connectivityResult = await _connectivity.checkConnectivity();
    return connectivityResult.contains(ConnectivityResult.mobile) ||
        connectivityResult.contains(ConnectivityResult.wifi);
  }

  /// ============================================
  /// CLIENT OPERATIONS (LOCAL ONLY)
  /// ============================================

  /// Create client locally (no cloud upload)
  Future<String> createClient(Client client) async {
    final localId = await DatabaseService.instance.createClient(client);
    return localId.toString();
  }

  /// Update client locally (no cloud upload)
  Future<bool> updateClient(Client client) async {
    final localId = int.tryParse(client.id!);
    if (localId == null) return false;

    await DatabaseService.instance.updateClient(client);
    return true;
  }

  /// Delete client locally; the next upload marks it deleted in the cloud
  Future<bool> deleteClient(String clientId) async {
    final localId = int.tryParse(clientId);
    if (localId == null) return false;

    final forms = await DatabaseService.instance.getFormsByClientId(localId);
    await DatabaseService.instance.deleteClient(localId);
    // the client's generated PDFs must not stay on the device
    for (final form in forms) {
      if (form.id == null) continue;
      try {
        await GeneratedDocumentsService.instance.deleteForForm('${form.id}');
      } catch (e) {
        debugPrint('Could not remove the PDFs of form ${form.id}: $e');
      }
    }
    return true;
  }

  /// Load clients from local database, newest changes first
  Future<List<Client>> loadClients() async {
    return await DatabaseService.instance.getClientsByUpdate();
  }

  /// Search clients in local database only
  Future<List<Client>> searchClients(String query) async {
    return await DatabaseService.instance.searchClients(query);
  }

  /// ============================================
  /// FORM OPERATIONS (LOCAL ONLY)
  /// ============================================

  /// Create form locally (no cloud upload)
  Future<String> createForm(ISCIRForm form, int localClientId) async {
    final formForLocal = form.copyWith(clientId: localClientId.toString());
    final localFormId = await DatabaseService.instance.createForm(formForLocal);
    return localFormId.toString();
  }

  /// Update form locally (no cloud upload)
  Future<bool> updateForm(ISCIRForm form) async {
    final localId = int.tryParse(form.id!);
    if (localId == null) return false;

    await DatabaseService.instance.updateForm(form);
    return true;
  }

  /// Delete form locally; the next upload marks it deleted in the cloud
  Future<bool> deleteForm(int formId) async {
    await DatabaseService.instance.deleteForm(formId);
    return true;
  }

  /// Load forms for a specific client
  Future<List<ISCIRForm>> loadFormsByClient(int clientId) async {
    return await DatabaseService.instance.getFormsByClientId(clientId);
  }

  /// Save form data locally (no cloud upload)
  Future<bool> saveFormData(int formId, Map<String, dynamic> formData,
      {bool markNeedsSync = true}) async {
    await DatabaseService.instance.saveFormData(formId, formData, markNeedsSync: markNeedsSync);
    return true;
  }

  /// ============================================
  /// MANUAL SYNC OPERATIONS
  /// ============================================

  /// Get summary of unsynced data (clients and their forms)
  Future<Map<String, dynamic>> getUnsyncedSummary() async {
    final userId = DatabaseService.instance.currentUserId;
    if (userId == null) {
      return {'clients': <Map<String, dynamic>>[], 'totalClients': 0, 'totalForms': 0, 'totalDeletions': 0};
    }

    final db = await DatabaseService.instance.database;

    // Get all clients that need syncing (needs_sync = 1)
    final unsyncedClientRows = await db.query(
      'clients',
      where: 'needs_sync = ? AND user_id = ?',
      whereArgs: [1, userId],
    );

    List<Map<String, dynamic>> unsyncedClientsWithForms = [];
    int totalForms = 0;

    for (var clientRow in unsyncedClientRows) {
      final clientId = clientRow['id'] as int;
      final clientName = '${clientRow['first_name']} ${clientRow['last_name']}';

      // Count forms that need syncing for this client
      final formsCount = await db.query(
        'forms',
        columns: ['COUNT(*) as count'],
        where: 'client_id = ? AND needs_sync = ? AND user_id = ?',
        whereArgs: [clientId, 1, userId],
      );

      final formCount = formsCount.first['count'] as int;
      totalForms += formCount;

      unsyncedClientsWithForms.add({
        'id': clientId,
        'name': clientName,
        'formCount': formCount,
      });
    }

    // ALSO check for synced clients with unsynced forms
    final syncedClientsWithUnsyncedForms = await db.rawQuery('''
      SELECT DISTINCT c.id, c.first_name, c.last_name, COUNT(f.id) as form_count
      FROM clients c
      INNER JOIN forms f ON c.id = f.client_id
      WHERE c.needs_sync = 0
        AND f.needs_sync = 1
        AND c.user_id = ?
        AND f.user_id = ?
      GROUP BY c.id, c.first_name, c.last_name
    ''', [userId, userId]);

    // Add these to the summary
    for (var row in syncedClientsWithUnsyncedForms) {
      final clientId = row['id'] as int;
      final clientName = '${row['first_name']} ${row['last_name']}';
      final formCount = row['form_count'] as int;

      totalForms += formCount;

      unsyncedClientsWithForms.add({
        'id': clientId,
        'name': clientName,
        'formCount': formCount,
        'clientAlreadySynced': true,
      });
    }

    return {
      'clients': unsyncedClientsWithForms,
      'totalClients': unsyncedClientsWithForms.length,
      'totalForms': totalForms,
      'totalDeletions': (await DatabaseService.instance.getPendingDeletions()).length,
    };
  }

  /// Manually upload all unsynced data to cloud
  Future<UploadResult> manualUploadToCloud() async {
    if (!await isOnline()) {
      throw Exception('Nu există conexiune la internet.');
    }

    final userId = DatabaseService.instance.currentUserId;
    if (userId == null) {
      throw Exception('Nu ești autentificat.');
    }

    final result = UploadResult();

    final db = await DatabaseService.instance.database;

    print('📤 Starting manual upload...');

    // ============================================
    // STEP 1: Upload clients that need syncing (needs_sync = 1)
    // ============================================
    final unsyncedClientRows = await db.query(
      'clients',
      where: 'needs_sync = ? AND user_id = ?',
      whereArgs: [1, userId],
    );

    print('📤 Found ${unsyncedClientRows.length} clients that need syncing');

    for (var clientRow in unsyncedClientRows) {
      final localClientId = clientRow['id'] as int;
      final client = Client.fromMap(Map<String, dynamic>.from(clientRow));
      final hasFirestoreId = clientRow['firestore_id'] as String?;

      try {
        String clientFirestoreId;

        if (hasFirestoreId != null && hasFirestoreId.isNotEmpty) {
          // ========================================
          // UPDATE existing client in Firebase
          // ========================================
          print('📤 Updating existing client: ${client.name}');

          final clientForFirebase = client.copyWith(id: hasFirestoreId);
          await FirestoreService.instance.updateClient(clientForFirebase);

          clientFirestoreId = hasFirestoreId;

          // Mark as synced
          await db.update(
            'clients',
            {'needs_sync': 0},
            where: 'id = ?',
            whereArgs: [localClientId],
          );

          print('✅ Client updated in Firebase');
        } else {
          // ========================================
          // CREATE new client in Firebase
          // ========================================
          print('📤 Creating new client: ${client.name}');

          clientFirestoreId = FirestoreService.instance.newClientId();
          await DatabaseService.instance.reserveFirestoreId('clients', localClientId, clientFirestoreId);
          await FirestoreService.instance.updateClient(client.copyWith(id: clientFirestoreId));

          // Mark as synced
          await DatabaseService.instance.updateClientFirestoreId(localClientId, clientFirestoreId);

          print('✅ Client created with Firestore ID: $clientFirestoreId');
        }

        result.successClients++;

        // Now upload all forms for this client that need syncing
        final clientForms = await db.query(
          'forms',
          where: 'client_id = ? AND needs_sync = ? AND user_id = ?',
          whereArgs: [localClientId, 1, userId],
        );

        print('📤 Uploading ${clientForms.length} forms for client...');

        for (var formRow in clientForms) {
          final localFormId = formRow['id'] as int;

          try {
            await _uploadForm(localFormId, clientFirestoreId);
            result.successForms++;
          } catch (e) {
            print('❌ Failed to upload form $localFormId: $e');
            result.failForms++;
            result.errors.add('Formular #$localFormId (${client.name}): ${_shortError(e)}');
          }
        }

      } catch (e) {
        print('❌ Failed to upload client $localClientId: $e');
        result.failClients++;
        result.errors.add('Client ${client.name}: ${_shortError(e)}');
      }
    }

    // ============================================
    // STEP 2: Upload unsynced forms for synced clients
    // ============================================
    print('📤 Checking for unsynced forms on synced clients...');

    final syncedClientsWithUnsyncedForms = await db.rawQuery('''
    SELECT DISTINCT c.id, c.firestore_id
    FROM clients c
    INNER JOIN forms f ON c.id = f.client_id
    WHERE c.needs_sync = 0
      AND c.firestore_id IS NOT NULL AND c.firestore_id != ''
      AND f.needs_sync = 1
      AND c.user_id = ?
      AND f.user_id = ?
  ''', [userId, userId]);

    print('📤 Found ${syncedClientsWithUnsyncedForms.length} synced clients with unsynced forms');

    for (var row in syncedClientsWithUnsyncedForms) {
      final localClientId = row['id'] as int;
      final clientFirestoreId = row['firestore_id'] as String;

      // Get all unsynced forms for this client
      final unsyncedForms = await db.query(
        'forms',
        where: 'client_id = ? AND needs_sync = ? AND user_id = ?',
        whereArgs: [localClientId, 1, userId],
      );

      print('📤 Uploading ${unsyncedForms.length} unsynced forms for client (firestore_id: $clientFirestoreId)...');

      for (var formRow in unsyncedForms) {
        final localFormId = formRow['id'] as int;

        try {
          await _uploadForm(localFormId, clientFirestoreId);
          result.successForms++;
        } catch (e) {
          print('❌ Failed to upload form $localFormId: $e');
          result.failForms++;
          result.errors.add('Formular #$localFormId: ${_shortError(e)}');
        }
      }
    }

    // ============================================
    // STEP 3: Mark what was deleted here as deleted in the cloud
    // ============================================
    for (final deletion in await DatabaseService.instance.getPendingDeletions()) {
      try {
        await FirestoreService.instance.markDeleted(deletion.kind, deletion.firestoreId);
        await DatabaseService.instance.markDeletionSynced(deletion.kind, deletion.firestoreId);
        result.successDeletions++;
      } catch (e) {
        result.failDeletions++;
        result.errors.add('Ștergere: ${_shortError(e)}');
      }
    }

    print('📊 Upload complete: ${result.successClients} clients, ${result.successForms} forms uploaded');

    // Re-check what is still not synced so the UI can say whether it is safe
    // to update the app.
    final remaining = await getUnsyncedSummary();
    result.remainingClients = remaining['totalClients'] as int;
    result.remainingForms = remaining['totalForms'] as int;
    result.remainingDeletions = remaining['totalDeletions'] as int;

    return result;
  }

  /// Uploads one local form to Firestore and marks it as synced.
  ///
  /// A form that already has a `firestore_id` is UPDATED in place; only a form
  /// that was never uploaded gets a new document. (Creating a new document for
  /// every re-upload used to duplicate forms in the cloud.)
  ///
  /// Throws if the form is missing locally or the upload fails; the local
  /// `needs_sync` flag is cleared only after the cloud write succeeded.
  Future<void> _uploadForm(int localFormId, String clientFirestoreId) async {
    final db = await DatabaseService.instance.database;

    final form = await DatabaseService.instance.getForm(localFormId);
    if (form == null) {
      throw Exception('Formularul nu a fost găsit local');
    }

    final rows = await db.query(
      'forms',
      columns: ['firestore_id'],
      where: 'id = ?',
      whereArgs: [localFormId],
    );
    final existingId = rows.isEmpty ? null : rows.first['firestore_id'] as String?;

    final formForCloud = form.copyWith(clientId: clientFirestoreId);

    final String firestoreId;
    if (existingId != null && existingId.isNotEmpty) {
      firestoreId = existingId;
    } else {
      firestoreId = FirestoreService.instance.newFormId();
      await DatabaseService.instance.reserveFirestoreId('forms', localFormId, firestoreId);
    }
    await FirestoreService.instance.upsertForm(firestoreId, formForCloud);

    await DatabaseService.instance.updateFormFirestoreId(localFormId, firestoreId);
  }

  /// Keeps error messages short enough for a dialog.
  String _shortError(Object e) {
    final text = e.toString().replaceFirst('Exception: ', '');
    return text.length > 140 ? '${text.substring(0, 140)}…' : text;
  }

  /// Manually download all data from cloud. Local data is only removed when
  /// another device deleted it and it has no changes here.
  Future<Map<String, int>> manualDownloadFromCloud() async {
    if (!await isOnline()) {
      throw Exception('Nu există conexiune la internet.');
    }

    int newClients = 0;
    int newForms = 0;

    final userId = DatabaseService.instance.currentUserId;
    if (userId == null) {
      throw Exception('Nu ești autentificat.');
    }

    print('📥 Starting manual download from cloud...');

    try {
      // Download all clients from Firestore
      final fetchedClients = await FirestoreService.instance.fetchClients();
      final fetchedForms = await FirestoreService.instance.fetchForms();

      final removed = await DatabaseService.instance.applyCloudDeletions(
        clientIds: fetchedClients.deleted,
        formIds: fetchedForms.deleted,
      );
      for (final id in removed.formIds) {
        await GeneratedDocumentsService.instance.deleteForForm('$id');
      }

      final deletedClientIds = await DatabaseService.instance.getDeletedIds('clients');
      final deletedFormIds = await DatabaseService.instance.getDeletedIds('forms');
      final cloudClients = fetchedClients.live.where((c) => !deletedClientIds.contains(c.id)).toList();
      print('📥 Found ${cloudClients.length} clients in cloud');

      final db = await DatabaseService.instance.database;

      // Get existing firestore_ids from local database
      final existingFirestoreIds = await db.query(
        'clients',
        columns: ['firestore_id'],
        where: 'firestore_id IS NOT NULL AND firestore_id != ? AND user_id = ?',
        whereArgs: ['', userId],
      );

      final localFirestoreIdSet = existingFirestoreIds
          .map((row) => row['firestore_id'] as String)
          .toSet();

      // Add clients that don't exist locally
      for (var cloudClient in cloudClients) {
        if (!localFirestoreIdSet.contains(cloudClient.id)) {
          await DatabaseService.instance.createClient(
            cloudClient,
            firestoreId: cloudClient.id,
          );
          newClients++;
          print('✅ Downloaded client: ${cloudClient.name}');
        }
      }

      // Download all forms from Firestore
      final cloudForms = fetchedForms.live.where((f) => !deletedFormIds.contains(f.id)).toList();
      print('📥 Found ${cloudForms.length} forms in cloud');

      // Get existing form firestore_ids from local database
      final existingFormIds = await db.query(
        'forms',
        columns: ['firestore_id'],
        where: 'firestore_id IS NOT NULL AND firestore_id != ? AND user_id = ?',
        whereArgs: ['', userId],
      );

      final localFormIdSet = existingFormIds
          .map((row) => row['firestore_id'] as String)
          .toSet();

      // Add forms that don't exist locally
      for (var cloudForm in cloudForms) {
        if (!localFormIdSet.contains(cloudForm.id)) {
          // Find local client by their firestore_id
          final localClientResult = await db.query(
            'clients',
            columns: ['id'],
            where: 'firestore_id = ? AND user_id = ?',
            whereArgs: [cloudForm.clientId, userId],
          );

          if (localClientResult.isEmpty) {
            print('⚠️ Client not found for form ${cloudForm.id}');
            continue;
          }

          final localClientId = localClientResult.first['id'] as int;

          // Create form with local client_id
          final formForLocal = cloudForm.copyWith(clientId: localClientId.toString());
          final localFormId = await DatabaseService.instance.createForm(
            formForLocal,
            firestoreId: cloudForm.id,
          );

          // Save form data if exists
          if (cloudForm.formData.isNotEmpty) {
            await DatabaseService.instance.saveFormData(
              localFormId,
              cloudForm.formData,
              markNeedsSync: false, // identical to the cloud copy
            );
          }

          newForms++;
          print('✅ Downloaded form: ${cloudForm.id}');
        }
      }

      print('📊 Download complete: $newClients new clients, $newForms new forms');

      return {
        'newClients': newClients,
        'newForms': newForms,
        'removedClients': removed.clients,
        'removedForms': removed.formIds.length,
      };
    } catch (e) {
      print('❌ Download failed: $e');
      rethrow;
    }
  }
}
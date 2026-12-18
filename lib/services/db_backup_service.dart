import 'dart:io';
import 'dart:typed_data';
import 'package:path/path.dart' as p;

/// Makes a safety copy of the local SQLite file right before a schema
/// migration runs, so a faulty migration can never destroy the only copy of
/// the data.
///
/// The schema version is read straight from the SQLite file header
/// (`PRAGMA user_version`, 4 bytes big-endian at offset 60) so the database
/// does not have to be opened - and therefore not migrated - to find out
/// whether a migration is about to happen.
class DbBackupService {
  DbBackupService._();

  static const int defaultKeepBackups = 3;
  static const String backupFolderName = 'backups';
  static const String _filePrefix = 'iscir_forms_v';
  static const int _headerSize = 100;
  static const int _userVersionOffset = 60;
  static const String _magic = 'SQLite format 3';

  /// Returns the schema version stored in [dbFile], or `null` when the file
  /// does not exist or is not a SQLite database.
  static Future<int?> readUserVersion(File dbFile) async {
    if (!await dbFile.exists()) return null;

    final raf = await dbFile.open();
    try {
      final header = await raf.read(_headerSize);
      if (header.length < _headerSize) return null;

      final magic = String.fromCharCodes(header.sublist(0, _magic.length));
      if (magic != _magic) return null;

      return ByteData.sublistView(Uint8List.fromList(header))
          .getUint32(_userVersionOffset, Endian.big);
    } finally {
      await raf.close();
    }
  }

  /// Copies [dbFile] into a `backups` folder next to it when its stored
  /// version is lower than [targetVersion] (i.e. a migration is about to run).
  ///
  /// Returns the backup file, or `null` when no backup was needed or when it
  /// could not be made. A failed backup never blocks the app from starting.
  static Future<File?> backupBeforeMigration({
    required File dbFile,
    required int targetVersion,
    Directory? backupDir,
    DateTime? now,
    int keep = defaultKeepBackups,
  }) async {
    try {
      final currentVersion = await readUserVersion(dbFile);

      // null / 0 = no database yet (fresh install): nothing to protect.
      if (currentVersion == null || currentVersion == 0) return null;
      if (currentVersion >= targetVersion) return null;

      final dir = backupDir ?? Directory(p.join(dbFile.parent.path, backupFolderName));
      await dir.create(recursive: true);

      final name =
          '$_filePrefix${currentVersion}_before_v${targetVersion}_${_stamp(now ?? DateTime.now())}.db';
      final backup = File(p.join(dir.path, name));
      await dbFile.copy(backup.path);

      // Pending journal files belong to the same snapshot.
      for (final suffix in const ['-wal', '-journal']) {
        final extra = File('${dbFile.path}$suffix');
        if (await extra.exists()) {
          await extra.copy('${backup.path}$suffix');
        }
      }

      await _prune(dir, keep);
      print('DB backup created before migration v$currentVersion -> v$targetVersion: ${backup.path}');
      return backup;
    } catch (e) {
      print('WARNING: Could not back up the database before migration: $e');
      return null;
    }
  }

  /// Lists existing backups, newest first.
  static Future<List<File>> listBackups(Directory dir) async {
    if (!await dir.exists()) return [];

    final backups = <File>[];
    await for (final entity in dir.list()) {
      if (entity is File) {
        final name = p.basename(entity.path);
        if (name.startsWith(_filePrefix) && name.endsWith('.db')) {
          backups.add(entity);
        }
      }
    }

    backups.sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));
    return backups;
  }

  static Future<void> _prune(Directory dir, int keep) async {
    final backups = await listBackups(dir);
    if (backups.length <= keep) return;

    for (final old in backups.skip(keep)) {
      for (final suffix in const ['', '-wal', '-journal']) {
        final f = File('${old.path}$suffix');
        if (await f.exists()) await f.delete();
      }
    }
  }

  static String _stamp(DateTime t) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${t.year}${two(t.month)}${two(t.day)}_${two(t.hour)}${two(t.minute)}${two(t.second)}';
  }
}

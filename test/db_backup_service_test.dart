import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:iscir_forms_app/services/db_backup_service.dart';
import 'package:path/path.dart' as p;

/// Writes a minimal file that looks like a SQLite database with the given
/// `user_version`, followed by [payload] so copies can be compared.
File _fakeDb(Directory dir, int userVersion, {String name = 'iscir_forms.db', List<int> payload = const [1, 2, 3, 4, 5]}) {
  final header = Uint8List(100);
  const magic = 'SQLite format 3';
  for (var i = 0; i < magic.length; i++) {
    header[i] = magic.codeUnitAt(i);
  }
  ByteData.sublistView(header).setUint32(60, userVersion, Endian.big);

  final file = File(p.join(dir.path, name));
  file.writeAsBytesSync([...header, ...payload]);
  return file;
}

void main() {
  late Directory tmp;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('iscir_backup_test_');
  });

  tearDown(() {
    if (tmp.existsSync()) tmp.deleteSync(recursive: true);
  });

  group('readUserVersion', () {
    test('reads the schema version from the SQLite header', () async {
      expect(await DbBackupService.readUserVersion(_fakeDb(tmp, 6)), 6);
      expect(await DbBackupService.readUserVersion(_fakeDb(tmp, 123456, name: 'b.db')), 123456);
    });

    test('returns null for a missing file', () async {
      expect(await DbBackupService.readUserVersion(File(p.join(tmp.path, 'nope.db'))), isNull);
    });

    test('returns null for a file that is not SQLite', () async {
      final f = File(p.join(tmp.path, 'junk.db'))..writeAsBytesSync(List.filled(200, 7));
      expect(await DbBackupService.readUserVersion(f), isNull);

      final short = File(p.join(tmp.path, 'short.db'))..writeAsBytesSync([1, 2, 3]);
      expect(await DbBackupService.readUserVersion(short), isNull);
    });
  });

  group('backupBeforeMigration', () {
    test('copies the database when a migration is about to run', () async {
      final db = _fakeDb(tmp, 6, payload: [9, 8, 7]);

      final backup = await DbBackupService.backupBeforeMigration(
        dbFile: db,
        targetVersion: 7,
        now: DateTime(2026, 12, 18, 9, 5, 3),
      );

      expect(backup, isNotNull);
      expect(p.basename(backup!.path), 'iscir_forms_v6_before_v7_20261218_090503.db');
      expect(p.basename(backup.parent.path), 'backups');
      expect(backup.readAsBytesSync(), db.readAsBytesSync());
      // original is untouched
      expect(db.existsSync(), isTrue);
    });

    test('does nothing when the schema is already current', () async {
      final db = _fakeDb(tmp, 7);
      expect(await DbBackupService.backupBeforeMigration(dbFile: db, targetVersion: 7), isNull);
      expect(Directory(p.join(tmp.path, 'backups')).existsSync(), isFalse);
    });

    test('does nothing on a fresh install (no file / version 0)', () async {
      expect(
        await DbBackupService.backupBeforeMigration(dbFile: File(p.join(tmp.path, 'none.db')), targetVersion: 7),
        isNull,
      );
      expect(await DbBackupService.backupBeforeMigration(dbFile: _fakeDb(tmp, 0), targetVersion: 7), isNull);
    });

    test('also copies a pending -wal file', () async {
      final db = _fakeDb(tmp, 6);
      File('${db.path}-wal').writeAsBytesSync([42, 42]);

      final backup = await DbBackupService.backupBeforeMigration(dbFile: db, targetVersion: 7);

      expect(File('${backup!.path}-wal').readAsBytesSync(), [42, 42]);
    });

    test('keeps only the newest backups', () async {
      final db = _fakeDb(tmp, 6);

      for (var i = 0; i < 5; i++) {
        final b = await DbBackupService.backupBeforeMigration(
          dbFile: db,
          targetVersion: 7,
          now: DateTime(2026, 12, 18, 9, 0, i),
          keep: 3,
        );
        // Make modification times strictly increasing.
        b!.setLastModifiedSync(DateTime(2026, 12, 18, 9, 0, i));
      }

      final left = await DbBackupService.listBackups(Directory(p.join(tmp.path, 'backups')));
      expect(left.length, 3);
      expect(left.map((f) => p.basename(f.path)).toList(), [
        'iscir_forms_v6_before_v7_20261218_090004.db',
        'iscir_forms_v6_before_v7_20261218_090003.db',
        'iscir_forms_v6_before_v7_20261218_090002.db',
      ]);
    });

    test('never throws, even if the backup folder cannot be created', () async {
      final db = _fakeDb(tmp, 6);
      // A FILE where the backup directory should go makes create() fail.
      File(p.join(tmp.path, 'backups')).writeAsStringSync('blocker');

      final result = await DbBackupService.backupBeforeMigration(dbFile: db, targetVersion: 7);

      expect(result, isNull);
      expect(db.existsSync(), isTrue);
    });
  });
}

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../pdf/export_document.dart';

/// A PDF that was generated for a report and kept on the device.
class GeneratedDocument {
  final String formId;
  final String label;
  final String fileName;
  final String path;
  final DateTime modified;

  const GeneratedDocument({
    required this.formId,
    required this.label,
    required this.fileName,
    required this.path,
    required this.modified,
  });

  Future<Uint8List> read() => File(path).readAsBytes();
}

/// Keeps the generated PDFs of each report (one folder per form) so they can
/// be opened again without going through the form. Generating again replaces
/// the previous files of that form. Local only: not synced to the cloud.
class GeneratedDocumentsService {
  GeneratedDocumentsService({Directory? baseDir}) : _baseDir = baseDir;

  static final GeneratedDocumentsService instance = GeneratedDocumentsService();

  Directory? _baseDir;

  /// Bumped whenever something is saved or deleted, so lists can refresh.
  final ValueNotifier<int> changes = ValueNotifier(0);

  static const _indexName = 'index.json';

  Future<Directory> _root() async {
    final base = _baseDir ?? Directory(p.join((await getApplicationDocumentsDirectory()).path, 'generated_reports'));
    if (!await base.exists()) await base.create(recursive: true);
    return base;
  }

  Future<Directory> _formDir(String formId) async => Directory(p.join((await _root()).path, _safe(formId)));

  static String _safe(String s) => s.replaceAll(RegExp(r'[^A-Za-z0-9_-]+'), '_');

  static String _safeFile(String s) {
    final name = p.basename(s).replaceAll(RegExp(r'[\\/:*?"<>|]+'), '_');
    return name.isEmpty ? 'document.pdf' : name;
  }

  /// Replaces the stored documents of [formId] with [documents].
  Future<void> save(String formId, List<ExportDocument> documents) async {
    final dir = await _formDir(formId);
    if (await dir.exists()) await dir.delete(recursive: true);
    if (documents.isEmpty) {
      changes.value++;
      return;
    }
    await dir.create(recursive: true);

    final index = <Map<String, String>>[];
    final used = <String>{};
    for (final doc in documents) {
      var name = _safeFile(doc.fileName);
      // two documents must never share a file
      while (!used.add(name)) {
        name = '${p.basenameWithoutExtension(name)}_2${p.extension(name)}';
      }
      await File(p.join(dir.path, name)).writeAsBytes(doc.bytes, flush: true);
      index.add({'label': doc.label, 'file': name});
    }
    await File(p.join(dir.path, _indexName)).writeAsString(json.encode(index), flush: true);
    changes.value++;
  }

  Future<List<GeneratedDocument>> listForForm(String formId) async {
    final dir = await _formDir(formId);
    final indexFile = File(p.join(dir.path, _indexName));
    if (!await indexFile.exists()) return const [];

    final result = <GeneratedDocument>[];
    try {
      final entries = json.decode(await indexFile.readAsString()) as List;
      for (final e in entries) {
        final file = File(p.join(dir.path, e['file'] as String));
        if (!await file.exists()) continue; // removed by hand: just skip it
        result.add(GeneratedDocument(
          formId: formId,
          label: e['label'] as String,
          fileName: e['file'] as String,
          path: file.path,
          modified: await file.lastModified(),
        ));
      }
    } catch (_) {
      return const [];
    }
    return result;
  }

  Future<void> deleteForForm(String formId) async {
    final dir = await _formDir(formId);
    if (await dir.exists()) {
      await dir.delete(recursive: true);
      changes.value++;
    }
  }
}

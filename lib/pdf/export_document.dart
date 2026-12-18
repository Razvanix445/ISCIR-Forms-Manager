import 'dart:typed_data';

/// One PDF shown/exported for a report.
class ExportDocument {
  final String label;
  final String fileName;
  final Uint8List bytes;

  const ExportDocument({required this.label, required this.fileName, required this.bytes});
}

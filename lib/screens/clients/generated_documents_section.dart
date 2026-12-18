import 'package:flutter/material.dart';

import '../../models/form.dart';
import '../../services/generated_documents_service.dart';
import '../pdf/generated_pdf_viewer_screen.dart';

/// "Rapoarte generate": the PDFs already produced for the client's reports,
/// ready to open without going through the forms again.
class GeneratedDocumentsSection extends StatefulWidget {
  final List<ISCIRForm> forms;
  final GeneratedDocumentsService? service;

  const GeneratedDocumentsSection({super.key, required this.forms, this.service});

  @override
  State<GeneratedDocumentsSection> createState() => _GeneratedDocumentsSectionState();
}

class _Entry {
  final ISCIRForm form;
  final GeneratedDocument document;
  const _Entry(this.form, this.document);
}

class _GeneratedDocumentsSectionState extends State<GeneratedDocumentsSection> {
  late GeneratedDocumentsService _service;
  Future<List<_Entry>>? _entries;

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? GeneratedDocumentsService.instance;
    _service.changes.addListener(_reload);
    _entries = _load();
  }

  @override
  void didUpdateWidget(covariant GeneratedDocumentsSection old) {
    super.didUpdateWidget(old);
    final before = old.forms.map((f) => f.id).join(',');
    final now = widget.forms.map((f) => f.id).join(',');
    if (before != now) _reload();
  }

  @override
  void dispose() {
    _service.changes.removeListener(_reload);
    super.dispose();
  }

  void _reload() {
    if (!mounted) return;
    final next = _load();
    setState(() {
      _entries = next;
    });
  }

  Future<List<_Entry>> _load() async {
    final entries = <_Entry>[];
    for (final form in widget.forms) {
      if (form.id == null) continue;
      for (final doc in await _service.listForForm(form.id!)) {
        entries.add(_Entry(form, doc));
      }
    }
    entries.sort((a, b) => b.document.modified.compareTo(a.document.modified));
    return entries;
  }

  static String _when(DateTime d) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.day)}.${two(d.month)}.${d.year} ${two(d.hour)}:${two(d.minute)}';
  }

  void _open(_Entry e) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => GeneratedPdfViewerScreen(
        document: e.document,
        subtitle: '${e.form.formType.shortName} nr. ${e.form.reportNumber}',
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('generated_section'),
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Colors.white, Colors.grey.shade50],
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(color: Colors.red.withOpacity(0.08), blurRadius: 20, offset: const Offset(0, 8)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: [Colors.red.shade600, Colors.red.shade400]),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(Icons.picture_as_pdf, color: Colors.white, size: 26),
              ),
              const SizedBox(width: 16),
              const Text('Rapoarte generate', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
            ],
          ),
          const SizedBox(height: 16),
          FutureBuilder<List<_Entry>>(
            future: _entries,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Padding(
                  padding: EdgeInsets.all(16),
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              final entries = snapshot.data ?? const <_Entry>[];
              if (entries.isEmpty) {
                return const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    'Niciun PDF generat încă. După ce generezi un raport, apare aici.',
                    key: Key('generated_empty'),
                    style: TextStyle(color: Colors.grey, fontSize: 15),
                  ),
                );
              }
              return Column(
                children: [for (final e in entries) _tile(e)],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _tile(_Entry e) {
    final type = e.form.formType;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: ListTile(
        key: Key('generated_${e.form.id}_${e.document.fileName}'),
        onTap: () => _open(e),
        leading: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: type.color.withOpacity(0.12), borderRadius: BorderRadius.circular(10)),
          child: Icon(Icons.picture_as_pdf, color: type.color),
        ),
        title: Text(e.document.label, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text('${type.shortName} nr. ${e.form.reportNumber} • ${_when(e.document.modified)}'),
        trailing: const Icon(Icons.chevron_right),
      ),
    );
  }
}

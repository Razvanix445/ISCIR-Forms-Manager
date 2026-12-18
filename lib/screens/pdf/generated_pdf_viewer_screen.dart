import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../../main.dart';
import '../../services/generated_documents_service.dart';
import '../../services/pdf_generation_service.dart';

/// Opens a PDF that was generated earlier: view, download, share, print.
class GeneratedPdfViewerScreen extends StatefulWidget {
  final GeneratedDocument document;
  final String subtitle;

  const GeneratedPdfViewerScreen({super.key, required this.document, this.subtitle = ''});

  @override
  State<GeneratedPdfViewerScreen> createState() => _GeneratedPdfViewerScreenState();
}

class _GeneratedPdfViewerScreenState extends State<GeneratedPdfViewerScreen> {
  late final Future<Uint8List> _bytes = widget.document.read();

  void _message(String text, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(text),
      backgroundColor: error ? Colors.red : Colors.green,
      behavior: SnackBarBehavior.floating,
    ));
  }

  Future<void> _download(Uint8List bytes) async {
    try {
      await SimplePdfGenerationService.instance.savePdfToDevice(bytes, widget.document.fileName);
      _message('PDF salvat!');
    } catch (e) {
      if (!e.toString().contains('cancelled')) _message('Eroare la salvare: $e', error: true);
    }
  }

  Future<void> _share(Uint8List bytes) async {
    try {
      await SimplePdfGenerationService.instance.sharePdf(bytes, widget.document.fileName);
    } catch (e) {
      _message('Eroare la partajare: $e', error: true);
    }
  }

  Future<void> _print(Uint8List bytes) async {
    try {
      await SimplePdfGenerationService.instance.printPdf(bytes, widget.document.fileName);
    } catch (e) {
      _message('Eroare la imprimare: $e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: GradientBackground(
        child: Column(
          children: [
            ModernHeader(title: widget.document.label, subtitle: widget.subtitle),
            Expanded(
              child: FutureBuilder<Uint8List>(
                future: _bytes,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (snapshot.hasError || snapshot.data == null) {
                    return const Center(child: Text('Fișierul nu mai poate fi deschis.'));
                  }
                  final bytes = snapshot.data!;
                  return Column(
                    children: [
                      Expanded(
                        child: PdfPreview(
                          build: (format) => bytes,
                          allowSharing: false,
                          allowPrinting: false,
                          canChangePageFormat: false,
                          canChangeOrientation: false,
                          canDebug: false,
                          useActions: false,
                          maxPageWidth: 700,
                        ),
                      ),
                      SafeArea(
                        child: Container(
                          padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                          color: Colors.white,
                          child: Row(
                            children: [
                              Expanded(
                                child: FilledButton.icon(
                                  key: const Key('viewer_download'),
                                  onPressed: () => _download(bytes),
                                  icon: const Icon(Icons.download),
                                  label: const Text('Descarcă'),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: OutlinedButton.icon(
                                  key: const Key('viewer_share'),
                                  onPressed: () => _share(bytes),
                                  icon: const Icon(Icons.share),
                                  label: const Text('Partajează'),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: OutlinedButton.icon(
                                  key: const Key('viewer_print'),
                                  onPressed: () => _print(bytes),
                                  icon: const Icon(Icons.print),
                                  label: const Text('Imprimă'),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/client.dart';
import '../../models/form.dart';
import '../../pdf/anexa1.dart';
import '../../pdf/pv_documents.dart';
import '../../pdf/service_documents.dart';
import '../../providers/form_provider.dart';
import '../../services/database_service.dart';
import '../pdf/pdf_export_screen.dart';
import 'widgets/drawing_signature_widget.dart';

/// Edit screen of a "Proces verbal de constatare".
class PvConstatareFormScreen extends StatefulWidget {
  final ISCIRForm form;
  final Client client;

  const PvConstatareFormScreen({super.key, required this.form, required this.client});

  @override
  State<PvConstatareFormScreen> createState() => _PvConstatareFormScreenState();
}

class _PvConstatareFormScreenState extends State<PvConstatareFormScreen> {
  static const _keys = [
    'report_no',
    'data',
    'nume',
    'locatia',
    'telefon',
    'marca',
    'model',
    'serie',
    'descriere',
    'cauze',
    'recomandari',
    'deviz_1_desc',
    'deviz_1_pret',
    'deviz_2_desc',
    'deviz_2_pret',
    'deviz_3_desc',
    'deviz_3_pret',
    'manopera_pret',
  ];

  static const _labels = {
    'report_no': 'Nr. PV',
    'data': 'Data',
    'nume': 'Nume beneficiar',
    'locatia': 'Locația',
    'telefon': 'Telefon',
    'marca': 'Marca aparat',
    'model': 'Model',
    'serie': 'Serie',
    'descriere': 'Descriere defecțiune',
    'cauze': 'Cauze',
    'recomandari': 'Recomandări',
    'manopera_pret': 'Manoperă (lei)',
  };

  final Map<String, TextEditingController> _c = {};
  Uint8List? _signature;
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    for (final k in _keys) {
      _c[k] = TextEditingController()..addListener(_refresh);
    }
    _load();
  }

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _refresh() {
    if (mounted && !_loading) setState(() {});
  }

  Future<void> _load() async {
    final saved = await DatabaseService.instance.getFormData(int.parse(widget.form.id!));
    final values = PvDocuments.values(widget.form, widget.client, saved);
    for (final e in _c.entries) {
      switch (e.key) {
        case 'report_no':
          e.value.text = PvDocuments.number(widget.form, saved);
        case 'data':
          e.value.text = ServiceDocuments.date(widget.form, saved);
        case 'deviz_1_pret' || 'deviz_2_pret' || 'deviz_3_pret' || 'manopera_pret':
          e.value.text = saved[e.key]?.toString() ?? '';
        default:
          e.value.text = values[e.key] ?? '';
      }
    }
    _signature = PvDocuments.signature(saved)['semnatura_beneficiar'];
    if (mounted) setState(() => _loading = false);
  }

  Map<String, dynamic> _collect() {
    final data = <String, dynamic>{for (final e in _c.entries) e.key: e.value.text.trim()};
    if (_signature != null) data['semnatura_beneficiar'] = base64Encode(_signature!);
    return data;
  }

  Future<Map<String, dynamic>?> _save() async {
    setState(() => _saving = true);
    final data = _collect();
    final ok = await context.read<FormProvider>().saveFormData(widget.form.id!, data);
    if (!mounted) return null;
    setState(() => _saving = false);
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nu s-a putut salva procesul verbal'), backgroundColor: Colors.red),
      );
      return null;
    }
    return data;
  }

  Future<void> _saveAndClose() async {
    final data = await _save();
    if (data != null && mounted) Navigator.pop(context);
  }

  Future<void> _generatePdf() async {
    final data = await _save();
    if (data == null || !mounted) return;
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => PdfExportScreen(
        form: widget.form,
        client: widget.client,
        formData: data,
        selectedPdfType: 'pv',
      ),
    ));
  }

  Widget _field(String key, {String? label, int maxLines = 1, TextInputType? type}) => TextField(
        key: Key('field_$key'),
        controller: _c[key],
        maxLines: maxLines,
        keyboardType: type,
        decoration: InputDecoration(labelText: label ?? _labels[key] ?? key, border: const OutlineInputBorder()),
      );

  Widget _row(List<Widget> children) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) const SizedBox(width: 12),
              Expanded(flex: children.length == 2 && i == 0 ? 3 : 1, child: children[i]),
            ],
          ],
        ),
      );

  Widget _heading(String text) => Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 12),
        child: Text(text, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
      );

  @override
  Widget build(BuildContext context) {
    const money = TextInputType.numberWithOptions(decimal: true);
    return Scaffold(
      appBar: AppBar(
        title: Text('Proces verbal de constatare - ${widget.client.name}'),
        backgroundColor: Colors.deepOrange,
        foregroundColor: Colors.white,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 900),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _row([_field('report_no', type: TextInputType.number), _field('data')]),
                    _row([_field('nume')]),
                    _row([_field('locatia'), _field('telefon')]),
                    _row([_field('marca'), _field('model'), _field('serie')]),
                    _row([_field('descriere', maxLines: 4)]),
                    _row([_field('cauze', maxLines: 3)]),
                    _row([_field('recomandari', maxLines: 3)]),
                    _heading('Deviz (max. ${PvDocuments.devizRows} poziții)'),
                    for (var i = 1; i <= PvDocuments.devizRows; i++)
                      _row([
                        _field('deviz_${i}_desc', label: 'Poziția $i'),
                        _field('deviz_${i}_pret', label: 'Preț (lei)', type: money),
                      ]),
                    _row([_field('manopera_pret', type: money)]),
                    Container(
                      key: const Key('pv_total'),
                      padding: const EdgeInsets.all(14),
                      margin: const EdgeInsets.only(bottom: 20),
                      decoration: BoxDecoration(
                        color: Colors.deepOrange.withOpacity(0.08),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        'Total deviz: ${Anexa1.lei(PvDocuments.devizTotal(_collect()))}',
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                      ),
                    ),
                    const Text('Semnătura beneficiarului', style: TextStyle(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 8),
                    DrawingSignatureField(
                      label: '',
                      signatureKey: 'semnatura_beneficiar',
                      existingSignature: _signature,
                      onSignatureChanged: (_, bytes) => _signature = bytes,
                      height: 120,
                    ),
                    const SizedBox(height: 24),
                    Row(
                      children: [
                        FilledButton.icon(
                          key: const Key('save_pv'),
                          onPressed: _saving ? null : _saveAndClose,
                          icon: const Icon(Icons.save),
                          label: const Text('Salvează'),
                        ),
                        const SizedBox(width: 12),
                        OutlinedButton.icon(
                          key: const Key('pdf_pv'),
                          onPressed: _saving ? null : _generatePdf,
                          icon: const Icon(Icons.picture_as_pdf),
                          label: const Text('Generează PDF'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}

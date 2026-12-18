import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/client.dart';
import '../../models/form.dart';
import '../../pdf/service_documents.dart';
import '../../providers/form_provider.dart';
import '../../services/database_service.dart';
import '../pdf/pdf_export_screen.dart';
import 'widgets/drawing_signature_widget.dart';

/// Edit screen of a service report: the contract data (and, later, the
/// annex and repair declaration that share its number).
class ServiceContractFormScreen extends StatefulWidget {
  final ISCIRForm form;
  final Client client;

  const ServiceContractFormScreen({super.key, required this.form, required this.client});

  @override
  State<ServiceContractFormScreen> createState() => _ServiceContractFormScreenState();
}

class _ServiceContractFormScreenState extends State<ServiceContractFormScreen> {
  static const _textKeys = [
    'beneficiar_nume',
    'beneficiar_localitate',
    'strada',
    'nr',
    'bloc',
    'apartament',
    'judet',
    'buletin_seria',
    'buletin_numar',
    'cif',
    'reprezentant',
    'servicii',
    'garantie_luni',
  ];

  static const _labels = {
    'report_no': 'Nr. contract',
    'beneficiar_nume': 'Beneficiar',
    'beneficiar_localitate': 'Localitate',
    'strada': 'Strada',
    'nr': 'Nr.',
    'bloc': 'Bloc',
    'apartament': 'Apartament',
    'judet': 'Județ',
    'buletin_seria': 'Buletin - seria',
    'buletin_numar': 'Buletin - număr',
    'cif': 'CIF',
    'reprezentant': 'Reprezentant',
    'servicii': 'Servicii prestate',
    'garantie_luni': 'Garanție (luni)',
  };

  final Map<String, TextEditingController> _c = {};
  Uint8List? _signature;
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    for (final k in ['report_no', 'data', ..._textKeys]) {
      _c[k] = TextEditingController();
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

  Future<void> _load() async {
    final saved = await DatabaseService.instance.getFormData(int.parse(widget.form.id!));
    final values = ServiceDocuments.contractValues(widget.form, widget.client, saved);
    for (final entry in _c.entries) {
      final key = entry.key == 'report_no' ? 'contract_nr' : entry.key;
      entry.value.text = values[key] ?? '';
    }
    _signature = ServiceDocuments.beneficiarySignature(saved)['semnatura_beneficiar'];
    if (mounted) setState(() => _loading = false);
  }

  Map<String, dynamic> _collect() {
    final data = <String, dynamic>{
      for (final e in _c.entries) e.key: e.value.text.trim(),
    };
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
        const SnackBar(content: Text('Nu s-a putut salva contractul'), backgroundColor: Colors.red),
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
        selectedPdfType: 'contract',
      ),
    ));
  }

  Widget _field(String key, {int maxLines = 1, TextInputType? type}) => TextField(
        key: Key('field_$key'),
        controller: _c[key],
        maxLines: maxLines,
        keyboardType: type,
        decoration: InputDecoration(
          labelText: _labels[key] ?? key,
          border: const OutlineInputBorder(),
        ),
      );

  Widget _row(List<Widget> children) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) const SizedBox(width: 12),
              Expanded(child: children[i]),
            ],
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Contract de service - ${widget.client.name}'),
        backgroundColor: Colors.teal,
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
                    _row([
                      _field('report_no', type: TextInputType.number),
                      TextField(
                        key: const Key('field_data'),
                        controller: _c['data'],
                        decoration: const InputDecoration(labelText: 'Data', border: OutlineInputBorder()),
                      ),
                    ]),
                    _row([_field('beneficiar_nume')]),
                    _row([_field('beneficiar_localitate'), _field('judet')]),
                    _row([_field('strada'), _field('nr'), _field('bloc'), _field('apartament')]),
                    _row([_field('buletin_seria'), _field('buletin_numar')]),
                    _row([_field('cif'), _field('reprezentant')]),
                    _row([_field('servicii', maxLines: 3)]),
                    _row([_field('garantie_luni', type: TextInputType.number)]),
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
                          key: const Key('save_contract'),
                          onPressed: _saving ? null : _saveAndClose,
                          icon: const Icon(Icons.save),
                          label: const Text('Salvează'),
                        ),
                        const SizedBox(width: 12),
                        OutlinedButton.icon(
                          key: const Key('pdf_contract'),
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

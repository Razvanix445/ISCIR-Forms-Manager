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
import '../../main.dart';
import 'widgets/drawing_signature_widget.dart';
import 'widgets/modern_form_widgets.dart';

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
    if (_saving) return; // a second tap or back press must not close twice
    final data = await _save();
    if (data != null && mounted) Navigator.pop(context);
  }

  Future<void> _autoSaveAndPop() async {
    if (_saving) return;
    if (_loading) {
      Navigator.pop(context);
      return;
    }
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

  static const _icons = {
    'report_no': Icons.tag,
    'data': Icons.calendar_today,
    'nume': Icons.person,
    'locatia': Icons.location_on,
    'telefon': Icons.phone,
    'marca': Icons.factory,
    'model': Icons.precision_manufacturing,
    'serie': Icons.tag,
    'descriere': Icons.report_problem,
    'cauze': Icons.search,
    'recomandari': Icons.lightbulb,
    'manopera_pret': Icons.payments,
  };

  Widget _field(String key, {String? label, int maxLines = 1, TextInputType? type, IconData? icon}) =>
      ModernTextField(
        fieldKey: 'field_$key',
        controller: _c[key]!,
        label: label ?? _labels[key] ?? key,
        icon: icon ?? _icons[key] ?? Icons.edit,
        keyboardType: type,
        maxLines: maxLines,
      );

  Widget _gap() => const SizedBox(height: 20);

  @override
  Widget build(BuildContext context) {
    const money = TextInputType.numberWithOptions(decimal: true);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _autoSaveAndPop();
      },
      child: Scaffold(
        backgroundColor: const Color(0xFFF8FAFC),
        body: GradientBackground(
          child: Column(
            children: [
              ModernHeader(
                title: 'Proces verbal de constatare',
                subtitle: '${widget.client.name} - Nr. ${_c['report_no']?.text ?? ''}',
              ),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(20, 20, 20, 120),
                        child: Column(
                          children: [
                            ModernCard(
                              title: 'Date proces verbal',
                              icon: Icons.assignment,
                              iconColor: Colors.deepOrange,
                              child: ModernRow(children: [
                                _field('report_no', type: TextInputType.number),
                                _field('data'),
                              ]),
                            ),
                            _gap(),
                            ModernCard(
                              title: 'Beneficiar',
                              icon: Icons.person,
                              iconColor: Colors.blue,
                              child: Column(children: [
                                ModernRow(children: [_field('nume')]),
                                ModernRow(children: [_field('locatia'), _field('telefon')]),
                              ]),
                            ),
                            _gap(),
                            ModernCard(
                              title: 'Aparat',
                              icon: Icons.precision_manufacturing,
                              iconColor: Colors.green,
                              child: Column(children: [
                                ModernRow(children: [_field('marca'), _field('model')]),
                                ModernRow(children: [_field('serie')]),
                              ]),
                            ),
                            _gap(),
                            ModernCard(
                              title: 'Constatare',
                              icon: Icons.report_problem,
                              iconColor: Colors.orange,
                              child: Column(children: [
                                ModernRow(children: [_field('descriere', maxLines: 4)]),
                                ModernRow(children: [_field('cauze', maxLines: 3)]),
                                ModernRow(children: [_field('recomandari', maxLines: 3)]),
                              ]),
                            ),
                            _gap(),
                            ModernCard(
                              title: 'Deviz (max. ${PvDocuments.devizRows} poziții)',
                              icon: Icons.request_quote,
                              iconColor: Colors.purple,
                              child: Column(children: [
                                for (var i = 1; i <= PvDocuments.devizRows; i++)
                                  ModernRow(children: [
                                    _field('deviz_${i}_desc', label: 'Poziția $i', icon: Icons.label),
                                    _field('deviz_${i}_pret', label: 'Preț (lei)', type: money, icon: Icons.payments),
                                  ]),
                                ModernRow(children: [_field('manopera_pret', type: money)]),
                                Container(
                                  key: const Key('pv_total'),
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(16),
                                  decoration: BoxDecoration(
                                    color: Colors.deepOrange.withOpacity(0.08),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    'Total deviz: ${Anexa1.lei(PvDocuments.devizTotal(_collect()))}',
                                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                                  ),
                                ),
                              ]),
                            ),
                            _gap(),
                            ModernCard(
                              title: 'Semnătura beneficiarului',
                              icon: Icons.draw,
                              iconColor: Colors.deepOrange,
                              child: DrawingSignatureField(
                                label: '',
                                signatureKey: 'semnatura_beneficiar',
                                existingSignature: _signature,
                                onSignatureChanged: (_, bytes) => _signature = bytes,
                                height: 120,
                              ),
                            ),
                          ],
                        ),
                      ),
              ),
            ],
          ),
        ),
        bottomNavigationBar: _loading ? null : _actionBar(),
      ),
    );
  }

  Widget _actionBar() => SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
          decoration: BoxDecoration(
            color: Colors.white,
            boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.08), blurRadius: 16, offset: const Offset(0, -4))],
          ),
          child: Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  key: const Key('save_pv'),
                  onPressed: _saving ? null : _saveAndClose,
                  icon: const Icon(Icons.save),
                  label: const Text('Salvează'),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  key: const Key('pdf_pv'),
                  onPressed: _saving ? null : _generatePdf,
                  icon: const Icon(Icons.picture_as_pdf),
                  label: const Text('Generează PDF'),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
}

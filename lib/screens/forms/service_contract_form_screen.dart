import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/client.dart';
import '../../models/form.dart';
import '../../models/form_flags.dart';
import '../../pdf/anexa1.dart';
import '../../pdf/service_documents.dart';
import '../../providers/form_provider.dart';
import '../../services/database_service.dart';
import '../pdf/pdf_export_screen.dart';
import '../../main.dart';
import 'widgets/drawing_signature_widget.dart';
import 'widgets/modern_form_widgets.dart';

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
    'aparat_reparat',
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
    'aparat_reparat': 'Aparat reparat (tip / model / serie)',
  };

  final Map<String, TextEditingController> _c = {};
  final Map<String, bool> _flags = {for (final n in Anexa1.flagNames) Anexa1.key(n): false};
  Uint8List? _signature;
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    for (final k in ['report_no', 'data', ..._textKeys]) {
      _c[k] = TextEditingController();
    }
    for (final n in Anexa1.inputNames) {
      _c[Anexa1.key(n)] = TextEditingController()..addListener(_refreshTotal);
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

  void _refreshTotal() {
    if (mounted && !_loading) setState(() {});
  }

  Future<void> _load() async {
    final saved = await DatabaseService.instance.getFormData(int.parse(widget.form.id!));
    final values = ServiceDocuments.contractValues(widget.form, widget.client, saved);
    for (final entry in _c.entries) {
      if (entry.key.startsWith('a1_')) {
        entry.value.text = saved[entry.key]?.toString() ?? '';
        continue;
      }
      if (entry.key == 'aparat_reparat') {
        entry.value.text = ServiceDocuments.pick(saved, 'aparat_reparat', ServiceDocuments.apparatusDefault(widget.client));
        continue;
      }
      final key = entry.key == 'report_no' ? 'contract_nr' : entry.key;
      entry.value.text = values[key] ?? '';
    }
    for (final k in _flags.keys.toList()) {
      _flags[k] = formFlag(saved[k]);
    }
    _signature = ServiceDocuments.beneficiarySignature(saved)['semnatura_beneficiar'];
    if (mounted) setState(() => _loading = false);
  }

  Map<String, dynamic> _collect() {
    final data = <String, dynamic>{
      for (final e in _c.entries) e.key: e.value.text.trim(),
    };
    for (final e in _flags.entries) {
      data[e.key] = e.value.toString();
    }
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
        selectedPdfType: 'contract',
      ),
    ));
  }

  static const _icons = {
    'report_no': Icons.tag,
    'data': Icons.calendar_today,
    'beneficiar_nume': Icons.person,
    'beneficiar_localitate': Icons.location_city,
    'judet': Icons.map,
    'strada': Icons.signpost,
    'nr': Icons.numbers,
    'bloc': Icons.apartment,
    'apartament': Icons.door_front_door,
    'buletin_seria': Icons.badge,
    'buletin_numar': Icons.badge_outlined,
    'cif': Icons.business,
    'reprezentant': Icons.supervisor_account,
    'servicii': Icons.handyman,
    'garantie_luni': Icons.verified_user,
    'aparat_reparat': Icons.precision_manufacturing,
  };

  Widget _field(String key, {int maxLines = 1, TextInputType? type}) => ModernTextField(
        fieldKey: 'field_$key',
        controller: _c[key]!,
        label: _labels[key] ?? key,
        icon: _icons[key] ?? Icons.edit,
        keyboardType: type,
        maxLines: maxLines,
      );

  Widget _qty(String name, String label, {TextInputType? type, IconData icon = Icons.pin}) => ModernTextField(
        fieldKey: 'field_a1_$name',
        controller: _c[Anexa1.key(name)]!,
        label: label,
        icon: icon,
        keyboardType: type ?? const TextInputType.numberWithOptions(decimal: true),
      );

  Widget _switch(String name, String title) => SwitchListTile(
        key: Key('switch_$name'),
        contentPadding: EdgeInsets.zero,
        title: Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
        value: _flags[Anexa1.key(name)]!,
        onChanged: (v) => setState(() => _flags[Anexa1.key(name)] = v),
      );

  Widget _gap() => const SizedBox(height: 20);

  List<Widget> _sections() {
    final data = _collect();
    return [
      ModernCard(
        title: 'Date contract',
        icon: Icons.description,
        iconColor: Colors.teal,
        child: ModernRow(children: [_field('report_no', type: TextInputType.number), _field('data')]),
      ),
      _gap(),
      ModernCard(
        title: 'Beneficiar',
        icon: Icons.person,
        iconColor: Colors.blue,
        child: Column(children: [
          ModernRow(children: [_field('beneficiar_nume')]),
          ModernRow(children: [_field('beneficiar_localitate'), _field('judet')]),
          ModernRow(children: [_field('strada'), _field('nr')]),
          ModernRow(children: [_field('bloc'), _field('apartament')]),
          ModernRow(children: [_field('buletin_seria'), _field('buletin_numar')]),
          ModernRow(children: [_field('cif'), _field('reprezentant')]),
        ]),
      ),
      _gap(),
      ModernCard(
        title: 'Servicii și garanție',
        icon: Icons.handyman,
        iconColor: Colors.orange,
        child: Column(children: [
          ModernRow(children: [_field('servicii', maxLines: 3)]),
          ModernRow(children: [_field('garantie_luni', type: TextInputType.number), _field('aparat_reparat')]),
        ]),
      ),
      _gap(),
      ModernCard(
        title: 'Anexa 1 - Verificări tehnice periodice',
        icon: Icons.fact_check,
        iconColor: Colors.green,
        child: Column(children: [
          for (final e in Anexa1.vtpRows.entries)
            ModernRow(children: [_qty(e.key, '${e.value.$1} (${Anexa1.lei(e.value.$2)})')]),
        ]),
      ),
      _gap(),
      ModernCard(
        title: 'Anexa 1 - Instalare / montaj',
        icon: Icons.build,
        iconColor: Colors.indigo,
        child: Column(children: [
          for (final e in Anexa1.installRows.entries)
            ModernRow(children: [_qty(e.key, '${e.value.$1} (${Anexa1.lei(e.value.$2)})')]),
        ]),
      ),
      _gap(),
      ModernCard(
        title: 'Anexa 1 - Lucrări de reparare',
        icon: Icons.settings,
        iconColor: Colors.deepOrange,
        child: Column(children: [
          _switch('rep_near', 'Constatare/deplasare până la 15 km (${Anexa1.lei(Anexa1.travelNear)})'),
          const SizedBox(height: 8),
          ModernRow(children: [_qty('km', 'Km deplasare peste 15 km (${Anexa1.number(Anexa1.perKm)} lei/km)')]),
          _switch('rep_half_hour', 'Tarif primele 30 minute (${Anexa1.lei(Anexa1.firstHalfHour)})'),
          const SizedBox(height: 8),
          ModernRow(children: [_qty('hours', 'Ore de lucru (${Anexa1.lei(Anexa1.perHour)}/oră)')]),
        ]),
      ),
      _gap(),
      ModernCard(
        title: 'Anexa 1 - Materiale folosite (max. ${Anexa1.materialRows})',
        icon: Icons.inventory_2,
        iconColor: Colors.purple,
        child: Column(children: [
          for (var i = 1; i <= Anexa1.materialRows; i++)
            ModernRow(children: [
              _qty('mat${i}_den', 'Denumire $i', type: TextInputType.text, icon: Icons.label),
              _qty('mat${i}_cod', 'Cod', type: TextInputType.text, icon: Icons.qr_code),
              _qty('mat${i}_cant', 'Cantitate'),
              _qty('mat${i}_pu', 'Preț unitar', icon: Icons.payments),
            ]),
          Container(
            key: const Key('anexa_total'),
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.teal.withOpacity(0.08),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              'Total Anexa 1: ${Anexa1.lei(Anexa1.grandTotal(data))}',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
          ),
        ]),
      ),
      _gap(),
      ModernCard(
        title: 'Semnătura beneficiarului',
        icon: Icons.draw,
        iconColor: Colors.teal,
        child: DrawingSignatureField(
          label: '',
          signatureKey: 'semnatura_beneficiar',
          existingSignature: _signature,
          onSignatureChanged: (_, bytes) => _signature = bytes,
          height: 120,
        ),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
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
                title: 'Contract de service',
                subtitle: '${widget.client.name} - Nr. ${_c['report_no']?.text ?? ''}',
              ),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(20, 20, 20, 120),
                        child: Column(children: _sections()),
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
                  key: const Key('save_contract'),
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
                  key: const Key('pdf_contract'),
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

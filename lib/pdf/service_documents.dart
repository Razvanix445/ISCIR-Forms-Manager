import 'dart:convert';
import 'dart:typed_data';

import '../models/client.dart';
import '../models/form.dart';
import 'anexa1.dart';
import 'export_document.dart';
import 'template_pdf.dart';
import 'vtp_documents.dart';

/// Documents of a service report (contract). Anexa 1 and the repair
/// declaration are added to [build] as they are implemented; they all use
/// the contract number.
class ServiceDocuments {
  ServiceDocuments._();

  static String _text(Map<String, dynamic> d, String key) => d[key]?.toString().trim() ?? '';

  /// What the user saved in the form, else the value taken from the client.
  static String pick(Map<String, dynamic> d, String key, String fallback) =>
      d.containsKey(key) ? _text(d, key) : fallback.trim();

  static String number(ISCIRForm form, Map<String, dynamic> d) {
    final typed = _text(d, 'report_no');
    return typed.isNotEmpty ? typed : form.reportNumber;
  }

  static String formatDate(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';

  static String date(ISCIRForm form, Map<String, dynamic> d) {
    final typed = _text(d, 'data');
    return typed.isNotEmpty ? typed : formatDate(form.reportDate);
  }

  /// Values the form screen starts with for a client (never saved yet).
  static Map<String, String> clientDefaults(Client c) => {
        'beneficiar_nume': c.holder.trim().isNotEmpty ? c.holder.trim() : c.name,
        'beneficiar_localitate': c.address.trim(),
        'strada': c.street.trim(),
        'cif': c.cif.trim(),
        'reprezentant': c.representative.trim(),
      };

  static Map<String, String> contractValues(ISCIRForm form, Client client, Map<String, dynamic> d) {
    final defaults = clientDefaults(client);
    String f(String key) => pick(d, key, defaults[key] ?? '');
    return {
      'contract_nr': number(form, d),
      'data': date(form, d),
      'beneficiar_nume': f('beneficiar_nume'),
      'beneficiar_localitate': f('beneficiar_localitate'),
      'strada': f('strada'),
      'nr': f('nr'),
      'bloc': f('bloc'),
      'apartament': f('apartament'),
      'judet': f('judet'),
      // ID card data is not kept in the app: stays blank on the paper
      'buletin_seria': f('buletin_seria'),
      'buletin_numar': f('buletin_numar'),
      'cif': f('cif'),
      'reprezentant': f('reprezentant'),
      'servicii': f('servicii'),
      'garantie_luni': f('garantie_luni'),
    };
  }

  /// The beneficiary signature (shared by the contract and Anexa 1).
  static Map<String, Uint8List> beneficiarySignature(Map<String, dynamic> d) {
    final raw = d['semnatura_beneficiar'];
    if (raw is Uint8List && raw.isNotEmpty) return {'semnatura_beneficiar': raw};
    if (raw is String && raw.isNotEmpty) {
      try {
        return {'semnatura_beneficiar': base64Decode(raw)};
      } catch (_) {}
    }
    return const {};
  }

  static String _fileSafe(String s) => s.replaceAll(RegExp(r'[^A-Za-z0-9ăâîșțĂÂÎȘȚ_-]+'), '_');

  /// What gets printed: the paper already has "str." in front of the line.
  /// The form keeps the street as typed.
  static Map<String, String> contractPrintValues(ISCIRForm form, Client client, Map<String, dynamic> d) {
    final values = contractValues(form, client, d);
    values['strada'] = values['strada']!.replaceFirst(RegExp(r'^(strada|str\.|str )\s*', caseSensitive: false), '');
    return values;
  }

  static Future<ExportDocument> contract(ISCIRForm form, Client client, Map<String, dynamic> d) async {
    final bytes = await TemplatePdf.renderSinglePage(
      'contract_servicii',
      values: contractPrintValues(form, client, d),
      images: beneficiarySignature(d),
    );
    return ExportDocument(
      label: 'Contract',
      fileName: 'Contract_${_fileSafe(client.name)}_${_fileSafe(number(form, d))}.pdf',
      bytes: bytes,
    );
  }

  static Map<String, String> anexa1Values(ISCIRForm form, Map<String, dynamic> d) => {
        ...Anexa1.values(d),
        'contract_nr': number(form, d),
        'data': date(form, d),
      };

  static Future<ExportDocument> anexa1(ISCIRForm form, Client client, Map<String, dynamic> d) async {
    final bytes = await TemplatePdf.renderSinglePage(
      'anexa1',
      values: anexa1Values(form, d),
      images: beneficiarySignature(d),
    );
    return ExportDocument(
      label: 'Anexa 1',
      fileName: 'Anexa1_${_fileSafe(client.name)}_${_fileSafe(number(form, d))}.pdf',
      bytes: bytes,
    );
  }

  /// "tip / model / serie" of the apparatus repaired, from the client's
  /// apparatus data until the user edits it in the form.
  static String apparatusDefault(Client c) => VtpDocuments.apparatusLine(c.apparatusFormData);

  static Map<String, String> declaratieValues(ISCIRForm form, Client client, Map<String, dynamic> d) => {
        'nr': number(form, d),
        'aparat': pick(d, 'aparat_reparat', apparatusDefault(client)),
        'locul_data': '${VtpDocuments.issuePlace}, ${date(form, d)}',
        'personal_rsl': VtpDocuments.rslPerson,
      };

  static Future<ExportDocument> declaratieReparare(ISCIRForm form, Client client, Map<String, dynamic> d) async {
    final bytes = await TemplatePdf.renderSinglePage(
      'declaratie_reparare',
      values: declaratieValues(form, client, d),
    );
    return ExportDocument(
      label: 'Declarație reparare',
      fileName: 'DeclaratieReparare_${_fileSafe(client.name)}_${_fileSafe(number(form, d))}.pdf',
      bytes: bytes,
    );
  }

  static Future<List<ExportDocument>> build({
    required ISCIRForm form,
    required Client client,
    required Map<String, dynamic> formData,
  }) async {
    return [
      await contract(form, client, formData),
      await anexa1(form, client, formData),
      await declaratieReparare(form, client, formData),
    ];
  }
}

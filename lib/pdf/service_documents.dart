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

  /// The beneficiary is the client. A value missing from the client is taken
  /// from what an older contract had saved.
  static Map<String, String> contractValues(ISCIRForm form, Client client, Map<String, dynamic> d) {
    final address = client.addressParts;
    String own(String key, String value) => value.trim().isNotEmpty ? value.trim() : _text(d, key);
    return {
      'contract_nr': number(form, d),
      'data': date(form, d),
      'beneficiar_nume': client.holder.trim().isNotEmpty ? client.holder.trim() : client.name,
      'beneficiar_localitate': own('beneficiar_localitate', client.address),
      'strada': own('strada', address.street),
      'nr': own('nr', address.number),
      'bloc': own('bloc', address.block),
      'apartament': own('apartament', address.apartment),
      'judet': own('judet', client.county),
      'buletin_seria': own('buletin_seria', client.idSeries),
      'buletin_numar': own('buletin_numar', client.idNumber),
      'cif': own('cif', client.cif),
      'reprezentant': own('reprezentant', client.representative),
      'servicii': _text(d, 'servicii'),
      'garantie_luni': _text(d, 'garantie_luni'),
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

  /// "tip / model / serie" of the apparatus repaired: the client's apparatus,
  /// or what an older contract had typed when the client has none.
  static String apparatusRepaired(Client c, Map<String, dynamic> d) {
    final line = VtpDocuments.apparatusLine(c.apparatusFormData);
    return line.trim().isNotEmpty ? line : _text(d, 'aparat_reparat');
  }

  static Map<String, String> declaratieValues(ISCIRForm form, Client client, Map<String, dynamic> d) => {
        'nr': number(form, d),
        'aparat': apparatusRepaired(client, d),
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

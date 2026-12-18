import 'dart:convert';
import 'dart:typed_data';


import '../models/client.dart';
import '../models/form.dart';
import '../models/form_flags.dart';
import '../services/pdf_generation_service.dart';
import 'template_pdf.dart';

/// One PDF shown/exported for a report.
class ExportDocument {
  final String label;
  final String fileName;
  final Uint8List bytes;

  const ExportDocument({required this.label, required this.fileName, required this.bytes});
}

/// The documents produced from a VTP report: the report itself and, when the
/// operation is "Admiterea funcționării", the apparatus booklet (livret) and
/// the installation declaration, both numbered with the VTP number.
class VtpDocuments {
  VtpDocuments._();

  static const rslPerson = 'Călăuz Adrian';
  static const issuePlace = 'Gardani';
  static const workingFluid = 'apă';

  static bool includesInstallationDocuments(Map<String, dynamic> formData) =>
      formFlag(formData['operatia_admitere']);

  static String _text(Map<String, dynamic> d, String key) => d[key]?.toString().trim() ?? '';

  /// The VTP number: what the user typed in the form, else the stored number.
  static String number(ISCIRForm form, Map<String, dynamic> formData) {
    final fromForm = _text(formData, 'report_no');
    return fromForm.isNotEmpty ? fromForm : form.reportNumber;
  }

  static String _date(ISCIRForm form, Map<String, dynamic> formData) {
    final today = _text(formData, 'today_date');
    if (today.isNotEmpty) return today;
    final d = form.reportDate;
    return '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';
  }

  static String _join(Iterable<String> parts, String separator) =>
      parts.where((p) => p.trim().isNotEmpty).map((p) => p.trim()).join(separator);

  /// "Vaillant ecoTEC / C12 / SN778" - empty parts are skipped.
  static String apparatusLine(Map<String, dynamic> d) => _join([
        _join([_text(d, 'producator'), _text(d, 'model')], ' '),
        _text(d, 'tip'),
        _text(d, 'serie_an_fabricatie'),
      ], ' / ');

  static Map<String, String> livretValues(ISCIRForm form, Client client, Map<String, dynamic> d) {
    final owner = client.holder.trim().isNotEmpty ? client.holder.trim() : client.name;
    return {
      'nr': number(form, d),
      'producator': _text(d, 'producator'),
      'tip': _text(d, 'tip'),
      'model': _text(d, 'model'),
      'serie': _text(d, 'serie_an_fabricatie'),
      'combustibil': _text(d, 'tip_combustibil'),
      'putere': _text(d, 'putere'),
      // optional: left blank when the user did not fill them in
      'randament': _text(d, 'randament'),
      'presiune': _text(d, 'presiune_nominala'),
      'fluid': workingFluid,
      'beneficiar': owner,
      'adresa': _join([client.address, client.street], ', '),
      'telefon': client.phone.trim(),
    };
  }

  static Map<String, String> declaratieValues(ISCIRForm form, Client client, Map<String, dynamic> d) {
    return {
      'nr': number(form, d),
      'aparat': apparatusLine(d),
      'locul_data': '$issuePlace, ${_date(form, d)}',
      'personal_rsl': rslPerson,
    };
  }

  /// The beneficiary ("utilizator") signature of the VTP, if there is one.
  static Map<String, Uint8List> beneficiarySignature(Map<String, dynamic> d) {
    final raw = d['page5_signatures'];
    try {
      final map = raw is String ? json.decode(raw) : raw;
      final value = (map is Map) ? map['semnatura_utilizator'] : null;
      if (value is String && value.isNotEmpty) {
        return {'semnatura_beneficiar': base64Decode(value)};
      }
    } catch (_) {}
    return const {};
  }

  static String _fileSafe(String s) => s.replaceAll(RegExp(r'[^A-Za-z0-9ăâîșțĂÂÎȘȚ_-]+'), '_');

  static Future<ExportDocument> livret(ISCIRForm form, Client client, Map<String, dynamic> d) async {
    final bytes = await TemplatePdf.renderSinglePage(
      'livret_aparat',
      values: livretValues(form, client, d),
      images: beneficiarySignature(d),
    );
    return ExportDocument(
      label: 'Livret',
      fileName: 'Livret_${_fileSafe(client.name)}_${_fileSafe(number(form, d))}.pdf',
      bytes: bytes,
    );
  }

  static Future<ExportDocument> declaratieInstalare(ISCIRForm form, Client client, Map<String, dynamic> d) async {
    final bytes = await TemplatePdf.renderSinglePage(
      'declaratie_instalare',
      values: declaratieValues(form, client, d),
    );
    return ExportDocument(
      label: 'Declarație instalare',
      fileName: 'DeclaratieInstalare_${_fileSafe(client.name)}_${_fileSafe(number(form, d))}.pdf',
      bytes: bytes,
    );
  }

  /// The VTP report first, then (for "Admiterea funcționării") the livret and
  /// the installation declaration.
  static Future<List<ExportDocument>> build({
    required ISCIRForm form,
    required Client client,
    required Map<String, dynamic> formData,
    required String reportFileName,
  }) async {
    final report = await SimplePdfGenerationService.instance.generateOfficialPdf(
      form: form,
      client: client,
      formData: formData,
      specificPdfType: 'raport_iscir',
    );
    final docs = <ExportDocument>[
      ExportDocument(label: 'Raport VTP', fileName: reportFileName, bytes: report),
    ];
    if (includesInstallationDocuments(formData)) {
      docs.add(await livret(form, client, formData));
      docs.add(await declaratieInstalare(form, client, formData));
    }
    return docs;
  }
}


import 'dart:convert';
import 'dart:typed_data';

import '../models/client.dart';
import '../models/form.dart';
import 'anexa1.dart';
import 'export_document.dart';
import 'service_documents.dart';
import 'template_pdf.dart';

/// "Proces verbal de constatare": own number counter and own signature.
class PvDocuments {
  PvDocuments._();

  static const devizRows = 3;

  static String _text(Map<String, dynamic> d, String key) => d[key]?.toString().trim() ?? '';

  static String number(ISCIRForm form, Map<String, dynamic> d) => ServiceDocuments.number(form, d);

  /// Beneficiary and apparatus always come from the client.
  static Map<String, String> clientDefaults(Client c) => {
        'nume': c.holder.trim().isNotEmpty ? c.holder.trim() : c.name,
        'locatia': [c.address, c.fullStreet].where((p) => p.trim().isNotEmpty).map((p) => p.trim()).join(', '),
        'telefon': c.phone.trim(),
        'marca': c.apparatusManufacturer.trim(),
        'model': c.apparatusModel.trim(),
        'serie': c.apparatusSerial.trim(),
      };

  static double devizTotal(Map<String, dynamic> d) {
    var sum = Anexa1.parse(d['manopera_pret']);
    for (var i = 1; i <= devizRows; i++) {
      sum += Anexa1.parse(d['deviz_${i}_pret']);
    }
    return (sum * 100).round() / 100;
  }

  static Map<String, String> values(ISCIRForm form, Client client, Map<String, dynamic> d) {
    final own = clientDefaults(client);
    // what an older PV had typed only fills what the client lacks
    String f(String key) => own[key]!.isNotEmpty ? own[key]! : _text(d, key);

    final v = <String, String>{
      'nr_data': '${number(form, d)} / ${ServiceDocuments.date(form, d)}',
      'nume': f('nume'),
      'locatia': f('locatia'),
      'telefon': f('telefon'),
      'marca': f('marca'),
      'model': f('model'),
      'serie': f('serie'),
      'descriere': _text(d, 'descriere'),
      'cauze': _text(d, 'cauze'),
      'recomandari': _text(d, 'recomandari'),
    };

    for (var i = 1; i <= devizRows; i++) {
      v['deviz_${i}_desc'] = _text(d, 'deviz_${i}_desc');
      final price = Anexa1.parse(d['deviz_${i}_pret']);
      if (price > 0) v['deviz_${i}_pret'] = Anexa1.lei(price);
    }
    final labor = Anexa1.parse(d['manopera_pret']);
    if (labor > 0) v['manopera_pret'] = Anexa1.lei(labor);
    final total = devizTotal(d);
    if (total > 0) v['total_pret'] = Anexa1.lei(total);
    return v;
  }

  static Map<String, Uint8List> signature(Map<String, dynamic> d) {
    final raw = d['semnatura_beneficiar'];
    if (raw is String && raw.isNotEmpty) {
      try {
        return {'semnatura_beneficiar': base64Decode(raw)};
      } catch (_) {}
    }
    return const {};
  }

  static Future<List<ExportDocument>> build({
    required ISCIRForm form,
    required Client client,
    required Map<String, dynamic> formData,
  }) async {
    final bytes = await TemplatePdf.renderSinglePage(
      'pv_constatare',
      values: values(form, client, formData),
      images: signature(formData),
    );
    final safe = client.name.replaceAll(RegExp(r'[^A-Za-z0-9ăâîșțĂÂÎȘȚ_-]+'), '_');
    final nr = number(form, formData).replaceAll(RegExp(r'[^A-Za-z0-9_-]+'), '_');
    return [ExportDocument(label: 'PV constatare', fileName: 'PV_${safe}_$nr.pdf', bytes: bytes)];
  }
}

import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'template_layout.dart';

/// Fills scanned A4 templates: each page is the template image with text,
/// check marks and signature images placed at the positions of its layout.
class TemplatePdf {
  TemplatePdf._();

  static const _fontAsset = 'assets/fonts/NotoSans-Regular.ttf';

  static Future<TemplateLayout> loadLayout(String name, {AssetBundle? bundle}) async {
    final b = bundle ?? rootBundle;
    final text = await b.loadString('assets/templates/layouts/$name.json');
    return TemplateLayout.parse(name, text);
  }

  /// One template page: [values] fills text fields, [checks] lists the check
  /// fields to mark, [images] holds signatures by field name. Fields that are
  /// missing, empty or not in the layout are skipped.
  static Future<pw.Page> buildPage(
    TemplateLayout layout, {
    Map<String, String> values = const {},
    Set<String> checks = const {},
    Map<String, Uint8List> images = const {},
    AssetBundle? bundle,
  }) async {
    final b = bundle ?? rootBundle;
    final template = pw.MemoryImage((await b.load(layout.image)).buffer.asUint8List());
    final font = pw.Font.ttf(await b.load(_fontAsset));

    final sx = PdfPageFormat.a4.width / layout.width;
    final sy = PdfPageFormat.a4.height / layout.height;

    final overlays = <pw.Widget>[];
    for (final entry in layout.fields.entries) {
      final f = entry.value;
      final widget = switch (f.type) {
        TemplateFieldType.text => _text(f, values[entry.key], font, sx, sy),
        TemplateFieldType.check => checks.contains(entry.key) ? _check(f, font, sx, sy) : null,
        TemplateFieldType.image => images[entry.key] == null ? null : _image(f, images[entry.key]!, sx, sy),
      };
      if (widget != null) overlays.add(widget);
    }

    return pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: pw.EdgeInsets.zero,
      build: (_) => pw.Stack(children: [
        pw.Positioned.fill(child: pw.Image(template, fit: pw.BoxFit.fill)),
        ...overlays,
      ]),
    );
  }

  static pw.Widget? _text(TemplateField f, String? value, pw.Font font, double sx, double sy) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return null;

    final alignment = switch (f.align) {
      'center' => pw.Alignment.center,
      'right' => pw.Alignment.centerRight,
      _ => pw.Alignment.centerLeft,
    };
    final style = pw.TextStyle(
      font: font,
      fontSize: f.fontSize,
      fontWeight: f.bold ? pw.FontWeight.bold : pw.FontWeight.normal,
      color: PdfColors.black,
    );

    final child = f.multiline
        ? pw.Text(text, style: style, textAlign: switch (f.align) {
            'center' => pw.TextAlign.center,
            'right' => pw.TextAlign.right,
            _ => pw.TextAlign.left,
          })
        : pw.FittedBox(
            fit: pw.BoxFit.scaleDown,
            alignment: alignment,
            child: pw.Text(text, style: style),
          );

    return pw.Positioned(
      left: f.x * sx,
      top: f.y * sy,
      child: pw.SizedBox(
        width: f.width * sx,
        height: f.height * sy,
        child: pw.Align(alignment: f.multiline ? pw.Alignment.topLeft : alignment, child: child),
      ),
    );
  }

  static pw.Widget _check(TemplateField f, pw.Font font, double sx, double sy) {
    return pw.Positioned(
      left: f.x * sx,
      top: f.y * sy,
      child: pw.SizedBox(
        width: f.width * sx,
        height: f.height * sy,
        child: pw.Center(
          child: pw.Text('X', style: pw.TextStyle(font: font, fontSize: f.fontSize, fontWeight: pw.FontWeight.bold)),
        ),
      ),
    );
  }

  static pw.Widget _image(TemplateField f, Uint8List bytes, double sx, double sy) {
    return pw.Positioned(
      left: f.x * sx,
      top: f.y * sy,
      child: pw.SizedBox(
        width: f.width * sx,
        height: f.height * sy,
        child: pw.Image(pw.MemoryImage(bytes), fit: pw.BoxFit.contain),
      ),
    );
  }

  /// Convenience: a single-page document.
  static Future<Uint8List> renderSinglePage(
    String layoutName, {
    Map<String, String> values = const {},
    Set<String> checks = const {},
    Map<String, Uint8List> images = const {},
    AssetBundle? bundle,
  }) async {
    final layout = await loadLayout(layoutName, bundle: bundle);
    final doc = pw.Document();
    doc.addPage(await buildPage(layout, values: values, checks: checks, images: images, bundle: bundle));
    return doc.save();
  }
}

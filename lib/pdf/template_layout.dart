import 'dart:convert';

/// How one field is drawn on a template page.
enum TemplateFieldType { text, check, image }

/// A rectangle on the template image (pixels of the template PNG, origin top
/// left) plus how its content is drawn.
class TemplateField {
  final double x;
  final double y;
  final double width;
  final double height;

  /// Font size in PDF points.
  final double fontSize;

  /// 'left', 'center' or 'right'.
  final String align;
  final bool bold;

  /// Wrap the text over several lines instead of shrinking it to one line.
  final bool multiline;
  final TemplateFieldType type;

  const TemplateField({
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    this.fontSize = 12.5,
    this.align = 'left',
    this.bold = false,
    this.multiline = false,
    this.type = TemplateFieldType.text,
  });

  factory TemplateField.fromJson(Map<String, dynamic> json) {
    double num_(String k, [double d = 0]) => (json[k] as num?)?.toDouble() ?? d;
    final typeName = (json['type'] ?? 'text').toString();
    return TemplateField(
      x: num_('x'),
      y: num_('y'),
      width: num_('w'),
      height: num_('h'),
      fontSize: num_('size', 12.5),
      align: (json['align'] ?? 'left').toString(),
      bold: json['bold'] == true,
      multiline: json['multiline'] == true,
      type: TemplateFieldType.values.firstWhere(
        (t) => t.name == typeName,
        orElse: () => throw FormatException('Unknown field type "$typeName"'),
      ),
    );
  }
}

/// Where every field of one template page goes. Loaded from
/// assets/templates/layouts/<name>.json, which is the single place to adjust
/// positions (the preview script and the app read the same file).
class TemplateLayout {
  final String name;

  /// Asset path of the template image.
  final String image;
  final double width;
  final double height;
  final Map<String, TemplateField> fields;

  const TemplateLayout({
    required this.name,
    required this.image,
    required this.width,
    required this.height,
    required this.fields,
  });

  factory TemplateLayout.fromJson(String name, Map<String, dynamic> json) {
    final raw = (json['fields'] as Map<String, dynamic>? ?? {});
    return TemplateLayout(
      name: name,
      image: json['image'] as String,
      width: (json['width'] as num? ?? 2480).toDouble(),
      height: (json['height'] as num? ?? 3507).toDouble(),
      fields: {
        for (final e in raw.entries)
          e.key: TemplateField.fromJson(e.value as Map<String, dynamic>),
      },
    );
  }

  factory TemplateLayout.parse(String name, String jsonText) =>
      TemplateLayout.fromJson(name, json.decode(jsonText) as Map<String, dynamic>);
}

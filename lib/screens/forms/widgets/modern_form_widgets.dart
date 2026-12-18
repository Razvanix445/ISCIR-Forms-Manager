import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Boiler makers offered in every form (VTP, client apparatus, ...).
const kBoilerManufacturers = [
  'Ariston', 'Baxi', 'Beretta', 'Bosch', 'Buderus',
  'Chaffoteaux', 'Ferroli', 'Immergas', 'Junkers', 'Motan',
  'Protherm', 'Riello', 'Saunier Duval', 'Vaillant',
  'Viessmann', 'Westen', 'Wolf', 'Altul',
];

const kOtherOption = 'Altul';

/// Which dropdown entry shows for a stored value, and what goes in the
/// free-text box next to it: known makers select themselves, anything else
/// is "Altul" with the text kept.
({String? selected, String custom}) splitManufacturer(String stored) {
  final value = stored.trim();
  if (value.isEmpty) return (selected: null, custom: '');
  if (kBoilerManufacturers.contains(value) && value != kOtherOption) {
    return (selected: value, custom: '');
  }
  return (selected: kOtherOption, custom: value == kOtherOption ? '' : value);
}

/// Section card in the look of the VTP form.
class ModernCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final Color iconColor;
  final Widget child;

  const ModernCard({
    super.key,
    required this.title,
    required this.icon,
    required this.iconColor,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Colors.white, Colors.grey.shade50],
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(color: iconColor.withOpacity(0.1), blurRadius: 20, offset: const Offset(0, 8)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: [iconColor, iconColor.withOpacity(0.7)]),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: Colors.white, size: 24),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.black87),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          child,
        ],
      ),
    );
  }
}

InputDecoration modernDecoration(
  BuildContext context, {
  required String hint,
  required IconData icon,
  Color? accent,
}) {
  final color = accent ?? Theme.of(context).colorScheme.primary;
  return InputDecoration(
    hintText: hint,
    prefixIcon: Container(
      margin: const EdgeInsets.all(8),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(color: color.withOpacity(0.1), borderRadius: BorderRadius.circular(8)),
      child: Icon(icon, color: color, size: 20),
    ),
    filled: true,
    fillColor: Colors.white,
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: BorderSide(color: accent == null ? Colors.grey.shade200 : color.withOpacity(0.4)),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: BorderSide(color: color, width: 2),
    ),
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
  );
}

const _labelStyle = TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Colors.black87);

BoxDecoration _shadow() => BoxDecoration(
      boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 10, offset: const Offset(0, 4))],
    );

/// Labelled text field in the look of the VTP form.
class ModernTextField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final IconData icon;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final int maxLines;
  final VoidCallback? onChanged;
  final String? fieldKey;

  const ModernTextField({
    super.key,
    required this.controller,
    required this.label,
    required this.icon,
    this.keyboardType,
    this.inputFormatters,
    this.maxLines = 1,
    this.onChanged,
    this.fieldKey,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: _labelStyle),
        const SizedBox(height: 8),
        Container(
          decoration: _shadow(),
          child: TextFormField(
            key: fieldKey == null ? null : Key(fieldKey!),
            controller: controller,
            keyboardType: keyboardType,
            inputFormatters: inputFormatters,
            maxLines: maxLines,
            onChanged: (_) => onChanged?.call(),
            decoration: modernDecoration(context, hint: 'Introduceți $label', icon: icon),
          ),
        ),
      ],
    );
  }
}

/// Maker picker: a list plus "Altul" with a free-text box. [controller] holds
/// the final value (the chosen maker or the typed text).
class ModernManufacturerField extends StatefulWidget {
  final TextEditingController controller;
  final String label;
  final VoidCallback? onChanged;

  const ModernManufacturerField({
    super.key,
    required this.controller,
    this.label = 'Producător',
    this.onChanged,
  });

  @override
  State<ModernManufacturerField> createState() => _ModernManufacturerFieldState();
}

class _ModernManufacturerFieldState extends State<ModernManufacturerField> {
  final _custom = TextEditingController();
  String? _selected;

  @override
  void initState() {
    super.initState();
    _syncFromController();
    widget.controller.addListener(_onControllerChanged);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    _custom.dispose();
    super.dispose();
  }

  String _lastValue = '';

  void _syncFromController() {
    final parts = splitManufacturer(widget.controller.text);
    _selected = parts.selected;
    _custom.text = parts.custom;
    _lastValue = widget.controller.text;
  }

  /// The value was set from outside (loading a client, prefill).
  void _onControllerChanged() {
    if (widget.controller.text == _lastValue) return;
    setState(_syncFromController);
  }

  void _publish(String value) {
    _lastValue = value;
    widget.controller.text = value;
    widget.onChanged?.call();
  }

  @override
  Widget build(BuildContext context) {
    final isOther = _selected == kOtherOption;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(widget.label, style: _labelStyle),
        const SizedBox(height: 8),
        Container(
          decoration: _shadow(),
          child: DropdownButtonFormField<String>(
            key: const Key('manufacturer_dropdown'),
            value: _selected,
            isExpanded: true,
            decoration: modernDecoration(context, hint: 'Selectează ${widget.label}', icon: Icons.factory),
            hint: Text('Selectează ${widget.label}'),
            items: [for (final o in kBoilerManufacturers) DropdownMenuItem(value: o, child: Text(o))],
            onChanged: (value) {
              setState(() => _selected = value);
              if (value == kOtherOption) {
                _publish(_custom.text.trim());
              } else {
                _custom.clear();
                _publish(value ?? '');
              }
            },
          ),
        ),
        if (isOther) ...[
          const SizedBox(height: 12),
          Container(
            decoration: _shadow(),
            child: TextFormField(
              key: const Key('manufacturer_custom'),
              controller: _custom,
              onChanged: (v) => _publish(v.trim()),
              decoration: modernDecoration(
                context,
                hint: 'Introduceți ${widget.label}',
                icon: Icons.edit,
                accent: Colors.orange,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// Two or three fields side by side.
class ModernRow extends StatelessWidget {
  final List<Widget> children;

  const ModernRow({super.key, required this.children});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const SizedBox(width: 16),
            Expanded(child: children[i]),
          ],
        ],
      ),
    );
  }
}

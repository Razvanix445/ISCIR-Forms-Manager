import 'package:flutter_test/flutter_test.dart';
import 'package:iscir_forms_app/models/form.dart';

ISCIRForm _f(String number, FormType type, {DateTime? created}) => ISCIRForm(
      id: '$type$number',
      clientId: '1',
      formType: type,
      reportNumber: number,
      reportDate: DateTime(2026),
      createdAt: created ?? DateTime(2026),
      updatedAt: DateTime(2026),
    );

void main() {
  group('groupFormsByType', () {
    test('empty list gives no groups', () {
      expect(groupFormsByType([]), isEmpty);
    });

    test('groups follow enum order and skip empty types', () {
      final g = groupFormsByType([
        _f('1', FormType.pvConstatare),
        _f('1', FormType.raportIscir),
      ]);
      expect(g.keys.toList(), [FormType.raportIscir, FormType.pvConstatare]);
    });

    test('newest number first, numerically (10 before 9)', () {
      final g = groupFormsByType([
        _f('9', FormType.raportIscir),
        _f('10', FormType.raportIscir),
        _f('2', FormType.raportIscir),
      ]);
      expect(g[FormType.raportIscir]!.map((f) => f.reportNumber), ['10', '9', '2']);
    });

    test('same or non-numeric numbers fall back to newest created first', () {
      final g = groupFormsByType([
        _f('', FormType.service, created: DateTime(2026, 1, 1)),
        _f('', FormType.service, created: DateTime(2026, 6, 1)),
      ]);
      expect(g[FormType.service]!.first.createdAt, DateTime(2026, 6, 1));
    });

    test('every form lands in exactly one group', () {
      final forms = [
        for (final t in FormType.values) ...[_f('1', t), _f('2', t)],
      ];
      final g = groupFormsByType(forms);
      expect(g.values.fold<int>(0, (a, l) => a + l.length), forms.length);
    });
  });

  group('FormType presentation', () {
    test('every type has a short name and distinct colour', () {
      expect(FormType.values.map((t) => t.shortName).every((s) => s.isNotEmpty), isTrue);
      expect(FormType.values.map((t) => t.color.value).toSet().length, FormType.values.length);
    });

    test('only VTP can be created until the other forms exist', () {
      expect(FormType.raportIscir.isImplemented, isTrue);
      expect(FormType.service.isImplemented, isFalse);
      expect(FormType.pvConstatare.isImplemented, isFalse);
    });
  });
}

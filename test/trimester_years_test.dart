import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iscir_forms_app/screens/excel/trimester_selection_dialog.dart';

void main() {
  group('reportYearOptions', () {
    test('goes past 2026 and lists newest first', () {
      expect(reportYearOptions(2026), [2030, 2029, 2028, 2027, 2026, 2025, 2024, 2023, 2022]);
    });

    test('always contains the current year (dropdown needs its selected value)', () {
      for (final year in [2024, 2026, 2031, 2040]) {
        expect(reportYearOptions(year), contains(year));
      }
    }, );

    test('has no duplicates and is strictly descending', () {
      final years = reportYearOptions(2026);
      expect(years.toSet().length, years.length);
      for (var i = 1; i < years.length; i++) {
        expect(years[i], lessThan(years[i - 1]));
      }
    });

    test('range can be customised', () {
      expect(reportYearOptions(2026, yearsBack: 1, yearsAhead: 2), [2028, 2027, 2026, 2025]);
      expect(reportYearOptions(2026, yearsBack: 0, yearsAhead: 0), [2026]);
    });
  });

  group('TrimesterSelectionDialog', () {
    testWidgets('year dropdown offers future years such as 2030', (tester) async {
      tester.view.physicalSize = const Size(1200, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: TrimesterSelectionDialog())));

      final thisYear = DateTime.now().year;
      expect(find.text('$thisYear'), findsWidgets); // selected value is shown

      await tester.tap(find.byType(DropdownButton<int>));
      await tester.pumpAndSettle();

      expect(find.text('${thisYear + 4}'), findsWidgets);
      expect(find.text('${thisYear - 4}'), findsWidgets);
    });

    testWidgets('a future year can be picked', (tester) async {
      tester.view.physicalSize = const Size(1200, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: TrimesterSelectionDialog())));

      final future = DateTime.now().year + 3;
      await tester.tap(find.byType(DropdownButton<int>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('$future').last);
      await tester.pumpAndSettle();

      expect(find.text('$future'), findsWidgets);
    });
  });
}

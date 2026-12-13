import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
      'AppCurrencyField updates text when initialPaise changes externally',
      (tester) async {
    int? currentInitial = 2500;
    int? lastEmitted;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: StatefulBuilder(
          builder: (context, setState) => Scaffold(
            body: Column(
              children: [
                AppCurrencyField(
                  label: 'Unit price',
                  initialPaise: currentInitial,
                  onChangedPaise: (p) => lastEmitted = p,
                ),
                TextButton(
                  onPressed: () => setState(() => currentInitial = 15000),
                  child: const Text('Switch to 150'),
                ),
                TextButton(
                  onPressed: () => setState(() => currentInitial = null),
                  child: const Text('Clear'),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    expect(find.text('25'), findsOneWidget);

    await tester.tap(find.text('Switch to 150'));
    await tester.pumpAndSettle();
    expect(find.text('150'), findsOneWidget);

    await tester.tap(find.text('Clear'));
    await tester.pumpAndSettle();
    expect(find.text('150'), findsNothing);

    // User typing updates callback normally.
    await tester.enterText(find.byType(TextField), '420');
    expect(lastEmitted, 42000);
  });
}

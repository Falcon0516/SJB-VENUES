import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrap(Widget child) {
  return MaterialApp(
    theme: AppTheme.light(),
    home: Scaffold(body: SingleChildScrollView(child: child)),
  );
}

void main() {
  testWidgets(
      'AiStructuredResponseView renders summary, metrics, bullets, slot_list, profile_card, clarification, and actions cleanly',
      (tester) async {
    AiClarificationOption? tappedOption;
    AiBlockItem? tappedAction;

    await tester.pumpWidget(
      _wrap(
        AiStructuredResponseView(
          blocks: const [
            AiBlockSection(
              kind: 'summary',
              title: 'Principal AI Decision Summary',
              body: 'Verified **Arjun Mehta** and free campus windows.',
              badges: ['Groq Verified'],
            ),
            AiBlockSection(
              kind: 'metrics',
              title: 'At a glance',
              items: [
                AiBlockItem(
                  label: 'Total bookings',
                  value: '12',
                  tone: AiBlockTone.green,
                ),
                AiBlockItem(
                  label: 'Cancellations',
                  value: '0',
                  tone: AiBlockTone.amber,
                ),
              ],
            ),
            AiBlockSection(
              kind: 'bullets',
              title: 'Key observations',
              items: [
                AiBlockItem(
                  label: 'Reliability',
                  detail: 'Zero prior rejections.',
                  subItems: ['On-time payment history'],
                ),
              ],
            ),
            AiBlockSection(
              kind: 'slot_list',
              title: 'Available slots',
              items: [
                AiBlockItem(
                  label: 'Main Auditorium',
                  value: '09:00–13:00',
                  detail: '1000 seats · Free all morning',
                  badge: 'Available',
                  tone: AiBlockTone.green,
                ),
              ],
            ),
            AiBlockSection(
              kind: 'profile_card',
              title: 'Arjun Mehta · SJBIT IEEE',
              badges: ['Verified User'],
              items: [
                AiBlockItem(label: 'Past events', value: '5'),
                AiBlockItem(label: 'Trust', value: 'High'),
              ],
            ),
            AiBlockSection(
              kind: 'clarification',
              title: 'Confirm activity & headcount',
              body: 'Are 60 participants playing indoor sports or attending a seminar?',
              items: [
                AiBlockItem(
                  label: 'Select option',
                  options: [
                    AiClarificationOption(
                      label: '60 players · Indoor Stadium',
                      intent: 'sports_indoor_stadium',
                    ),
                  ],
                ),
              ],
            ),
            AiBlockSection(
              kind: 'actions',
              items: [
                AiBlockItem(
                  label: 'Open venue calendar',
                  route: '/calendar',
                ),
              ],
            ),
          ],
          onClarificationSelected: (opt) => tappedOption = opt,
          onActionSelected: (act) => tappedAction = act,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Principal AI Decision Summary'), findsOneWidget);
    expect(find.text('Total bookings'), findsOneWidget);
    expect(find.text('12'), findsOneWidget);
    expect(find.textContaining('On-time payment history'), findsOneWidget);
    expect(find.text('Main Auditorium'), findsOneWidget);
    expect(find.text('Arjun Mehta · SJBIT IEEE'), findsOneWidget);

    final clarBtn = find.text('60 players · Indoor Stadium');
    await tester.ensureVisible(clarBtn);
    await tester.tap(clarBtn);
    await tester.pump();
    expect(tappedOption?.intent, 'sports_indoor_stadium');

    final actionBtn = find.text('Open venue calendar');
    await tester.ensureVisible(actionBtn);
    await tester.tap(actionBtn);
    await tester.pump();
    expect(tappedAction?.route, '/calendar');
  });

  test('AiBlockParser falls back from Markdown headings and bullets cleanly', () {
    final blocks = AiBlockParser.fromMarkdown(
      '### Indoor Stadium\n- **Capacity:** 800 seats\n- Suitable for badminton',
    );
    expect(blocks, hasLength(1));
    expect(blocks.first.title, 'Indoor Stadium');
    expect(blocks.first.items, hasLength(2));
    expect(blocks.first.items.first.label, 'Capacity');
  });
}

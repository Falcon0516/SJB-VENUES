import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:staff_console/features/shell/presentation/staff_shell.dart';
import 'package:staff_console/features/super_admin/super_admin.dart';

import 'staff_test_harness.dart';

Future<void> _pumpShellAt(
  WidgetTester tester, {
  required Size size,
  required Widget child,
}) async {
  await pumpStaffScreen(
    tester,
    authState: superAdminAuthState(),
    viewport: size,
    child: StaffConsoleShell(
      currentLocation: '/setup',
      onNavigate: (_) {},
      child: child,
    ),
  );
}

void main() {
  setUpAll(() async {
    await ensureDesignSystemTestFontsLoaded();
  });

  group('Staff Console layout polish audit', () {
    for (final width in [
      1024.0,
      1200.0,
      1280.0,
      1366.0,
      1440.0,
      1536.0,
      1920.0,
    ]) {
      testWidgets(
        'Top bar stays within viewport bounds with readable title at ${width.toInt()}px',
        (tester) async {
          await _pumpShellAt(
            tester,
            size: Size(width, 820),
            child: const CancellationPolicyScreen(),
          );

          expect(tester.takeException(), isNull);

          for (final finder in [
            find.byType(SjbHeritageLogosRow),
            find.byType(SjbHeritageTitleLockup),
            find.byKey(const ValueKey('staff-ai-advisor-btn')),
            find.byKey(const ValueKey('staff-avatar-menu')),
            find.text('Live'),
          ]) {
            expect(finder, findsOneWidget);
            final rect = tester.getRect(finder);
            expect(
              rect.left,
              greaterThanOrEqualTo(-0.5),
              reason: 'Left edge clipped for $finder at ${width}px: $rect',
            );
            expect(
              rect.right,
              lessThanOrEqualTo(width + 0.5),
              reason: 'Right edge clipped for $finder at ${width}px: $rect',
            );
          }

          final titleRect =
              tester.getRect(find.byType(SjbHeritageTitleLockup));
          final minTitleWidth = width <= 1024.0 ? 100.0 : 220.0;
          expect(
            titleRect.width,
            greaterThanOrEqualTo(minTitleWidth),
            reason:
                'Title lockup squeezed too narrow at ${width}px: $titleRect',
          );
        },
      );
    }

    testWidgets(
      'EscalationRulesScreen disables default drag handles and fits cleanly at 1024/1280/1440',
      (tester) async {
        for (final width in [1024.0, 1280.0, 1440.0]) {
          await _pumpShellAt(
            tester,
            size: Size(width, 900),
            child: const EscalationRulesScreen(),
          );
          expect(tester.takeException(), isNull);

          final list = tester.widget<ReorderableListView>(
            find.byType(ReorderableListView),
          );
          expect(
            list.buildDefaultDragHandles,
            isFalse,
            reason:
                'Default = drag handle must be disabled so it never overlaps On pill',
          );
          expect(
            find.byType(ReorderableDragStartListener),
            findsWidgets,
          );

          final testerRect = tester.getRect(find.text('LIVE RULE TESTER'));
          expect(
            testerRect.right,
            lessThanOrEqualTo(width + 0.5),
            reason: 'LIVE RULE TESTER clipped at ${width}px: $testerRect',
          );
        }
      },
    );

    testWidgets(
      'CancellationPolicyScreen shows both cards within bounds at 1024/1280/1440',
      (tester) async {
        for (final width in [1024.0, 1280.0, 1440.0]) {
          await _pumpShellAt(
            tester,
            size: Size(width, 900),
            child: const CancellationPolicyScreen(),
          );
          expect(tester.takeException(), isNull);

          for (final label in ['Refund tiers', 'LIVE EXAMPLE TABLE']) {
            final rect = tester.getRect(find.text(label));
            expect(
              rect.right,
              lessThanOrEqualTo(width + 0.5),
              reason: '$label clipped at ${width}px: $rect',
            );
          }
        }
      },
    );

    testWidgets(
      'Setup screens fit without overflow at 1024px and 1440px',
      (tester) async {
        for (final entry in <({String name, Widget widget})>[
          (name: 'Deposit', widget: const DepositPolicyScreen()),
          (name: 'AI & flags', widget: const AiFlagsScreen()),
          (
            name: 'Tax & invoices',
            widget: const TaxInvoiceScreen(initialTabIndex: 1),
          ),
          (name: 'System', widget: const SystemStatusScreen()),
        ]) {
          for (final width in [1024.0, 1440.0]) {
            await _pumpShellAt(
              tester,
              size: Size(width, 900),
              child: entry.widget,
            );
            expect(
              tester.takeException(),
              isNull,
              reason: '${entry.name} threw layout exception at ${width}px',
            );
          }
        }
      },
    );
  });
}

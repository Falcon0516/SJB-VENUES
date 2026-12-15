import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:staff_console/features/ai_assistant/principal_ai_panel.dart';

/// Full-page route (`/assistant`) for the Principal AI Advisor.
class PrincipalAiScreen extends ConsumerWidget {
  const PrincipalAiScreen({
    this.initialQuery,
    this.initialScope,
    this.bookingId,
    this.userId,
    this.date,
    this.month,
    this.onNavigate,
    super.key,
  });

  final String? initialQuery;
  final String? initialScope;
  final String? bookingId;
  final String? userId;
  final DateTime? date;
  final String? month;
  final ValueChanged<String>? onNavigate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    if (!auth.hasPermission(PermissionCode.bookingsView)) {
      return const Center(
        child: ForbiddenStateView(
          message:
              'Principal AI Advisor requires booking visibility permissions.',
        ),
      );
    }

    final s = context.space;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(s.lg, s.lg, s.lg, 0),
          child: const PageHeader(
            title: 'Principal AI Advisor',
            description:
                'Ask about open venue windows, verify requester history, or generate today and monthly briefings.',
          ),
        ),
        Expanded(
          child: PrincipalAiPanel(
            initialQuery: initialQuery,
            initialScope: initialScope,
            bookingId: bookingId,
            userId: userId,
            date: date,
            month: month,
            onNavigate:
                onNavigate ?? (route) => GoRouter.maybeOf(context)?.go(route),
          ),
        ),
      ],
    );
  }
}

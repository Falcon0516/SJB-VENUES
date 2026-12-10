import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:venue_booking_app/bootstrap/app_bootstrap.dart';
import 'package:venue_booking_app/features/auth/data/renter_auth_repository.dart';

final policyDocumentProvider =
    FutureProvider.family<String, String>((ref, key) async {
  return ref.read(renterAuthControllerProvider.notifier).fetchPolicyBody(key);
});

class PolicyViewerPage extends ConsumerWidget {
  const PolicyViewerPage({required this.policyKey, super.key});

  final String policyKey;

  String get _title => switch (policyKey) {
        'privacy' => 'Privacy notice',
        'cancellation' => 'Cancellation & refund policy',
        _ => 'Venue booking terms',
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final s = context.space;
    final t = context.text;
    final bodyAsync = ref.watch(policyDocumentProvider(policyKey));

    return Scaffold(
      backgroundColor: c.ivory50,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: s.renterContentMaxWidth),
            child: ListView(
              padding: EdgeInsets.all(s.lg),
              children: [
                PageHeader(
                  title: _title,
                  description: 'SJB Institute of Technology · Kengeri, Bengaluru',
                  primaryAction: AppSecondaryButton(
                    label: 'Back',
                    leadingIcon: AppIcons.back,
                    onPressed: () =>
                        context.canPop() ? context.pop() : context.go('/explore'),
                  ),
                ),
                AppAsyncView<String>(
                  value: bodyAsync,
                  onRetry: () => ref.invalidate(policyDocumentProvider(policyKey)),
                  data: (text) => LinenCard(
                    child: Text(
                      text,
                      style: t.bodyLarge,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

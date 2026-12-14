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

class PolicyViewerPage extends ConsumerStatefulWidget {
  const PolicyViewerPage({required this.policyKey, super.key});

  final String policyKey;

  @override
  ConsumerState<PolicyViewerPage> createState() => _PolicyViewerPageState();
}

class _PolicyViewerPageState extends ConsumerState<PolicyViewerPage> {
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  String get _title => switch (widget.policyKey) {
        'privacy' || 'privacy_policy' => 'Privacy notice',
        'cancellation' ||
        'cancellation_policy' =>
          'Cancellation & refund policy',
        'faq' || 'faqs' => 'Frequently asked questions',
        _ => 'Venue booking terms',
      };

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final t = context.text;
    final bodyAsync = ref.watch(policyDocumentProvider(widget.policyKey));
    final settings = ref.watch(publicSettingsProvider).valueOrNull;
    final brandingName = settings?.branding?.institutionName?.trim() ?? '';
    final settingsName = settings?.institutionName.trim() ?? '';
    final instName = brandingName.isNotEmpty
        ? brandingName
        : (settingsName.isNotEmpty
            ? settingsName
            : 'SJB Institute of Technology');
    final addr = settings?.branding?.address?.trim();
    final subtitle = (addr != null && addr.isNotEmpty)
        ? '$instName · $addr'
        : '$instName · Kengeri, Bengaluru';

    return Scaffold(
      backgroundColor: c.ivory50,
      body: SafeArea(
        child: Column(
          children: [
            ScrollProgressBar(controller: _scrollController),
            Expanded(
              child: Center(
                child: ConstrainedBox(
                  constraints:
                      BoxConstraints(maxWidth: s.renterContentMaxWidth),
                  child: ListView(
                    controller: _scrollController,
                    padding: EdgeInsets.all(s.lg),
                    children: [
                      ClipRRect(
                        borderRadius: context.radii.mdBorder,
                        child: const HeritageBannerArtwork(),
                      ),
                      SizedBox(height: s.lg),
                      PageHeader(
                        title: _title,
                        description: subtitle,
                        primaryAction: AppSecondaryButton(
                          label: 'Back',
                          leadingIcon: AppIcons.back,
                          onPressed: () => context.canPop()
                              ? context.pop()
                              : context.go('/explore'),
                        ),
                      ),
                      AppAsyncView<String>(
                        value: bodyAsync,
                        onRetry: () => ref.invalidate(
                          policyDocumentProvider(widget.policyKey),
                        ),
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
          ],
        ),
      ),
    );
  }
}

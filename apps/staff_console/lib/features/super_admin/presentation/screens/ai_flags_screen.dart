import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:staff_console/bootstrap/app_bootstrap.dart';
import 'package:staff_console/features/admin/presentation/widgets/admin_shared_widgets.dart';
import 'package:staff_console/features/super_admin/domain/super_admin_models.dart';
import 'package:staff_console/features/super_admin/presentation/super_admin_providers.dart';

/// Super Admin — AI Scoring Weights, Budget & Feature Flags (prompt 14 §3.8).
class AiFlagsScreen extends ConsumerStatefulWidget {
  const AiFlagsScreen({super.key});

  @override
  ConsumerState<AiFlagsScreen> createState() => _AiFlagsScreenState();
}

class _AiFlagsScreenState extends ConsumerState<AiFlagsScreen> {
  AiWeightsConfig? _draftAi;

  List<({String name, int score})> _sampleRanking(AiWeightsConfig w) {
    final norm = w.normalized();
    // Sample query: "Annual day for 400 students next Saturday, stage & mic, budget 40,000"
    final venues = [
      (
        name: 'Main Auditorium',
        cap: 0.96,
        fac: 0.95,
        bud: 0.78,
        avail: 0.90,
        ext: 0.90,
      ),
      (
        name: 'Indoor Stadium',
        cap: 0.92,
        fac: 0.72,
        bud: 0.88,
        avail: 0.95,
        ext: 0.70,
      ),
      (
        name: 'SJBIT Gallery',
        cap: 0.35,
        fac: 0.65,
        bud: 0.98,
        avail: 0.95,
        ext: 0.65,
      ),
    ];
    final scored = [
      for (final v in venues)
        (
          name: v.name,
          score: ((v.cap * norm.capacity +
                      v.fac * norm.facilities +
                      v.bud * norm.budget +
                      v.avail * norm.availability +
                      v.ext * norm.extras) *
                  100)
              .round(),
        ),
    ]..sort((a, b) => b.score.compareTo(a.score));
    return scored;
  }

  @override
  Widget build(BuildContext context) {
    final s = context.space;
    final c = context.colors;

    return AdminPermissionGate(
      viewPermission: PermissionCode.configAi,
      editPermission: PermissionCode.configAi,
      builder: (context, {required canEdit}) {
        final asyncAi = ref.watch(aiWeightsConfigProvider);
        final asyncFlags = ref.watch(featureFlagsProvider);

        return StaffAsyncView<AiWeightsConfig>(
          value: asyncAi,
          onRetry: () => ref.invalidate(aiWeightsConfigProvider),
          data: (ai) {
            _draftAi ??= ai;
            final w = _draftAi!;
            final norm = w.normalized();
            final ranking = _sampleRanking(norm);

            return ListView(
              padding: EdgeInsets.all(s.lg),
              children: [
                const PageHeader(
                  title: 'AI Weights & Feature Flags',
                  description:
                      'Adjust Customiser recommendation priorities, set monthly LLM budget caps, and toggle platform capabilities.',
                ),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final weightsCard = LinenCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          ToggleWithDescription(
                            title: 'Enable AI Customiser',
                            description:
                                'When off or over monthly budget, deterministic rule-based matching continues seamlessly.',
                            value: w.enabled,
                            enabled: canEdit,
                            onChanged: (v) =>
                                setState(() => _draftAi = w.copyWith(enabled: v)),
                          ),
                          SizedBox(height: s.sm),
                          Text(
                            'Scoring weights (normalised automatically to 100%)',
                            style: context.text.h3,
                          ),
                          SizedBox(height: s.sm),
                          _WeightSlider(
                            label: 'Capacity fit',
                            value: w.capacity,
                            normalizedPct: (norm.capacity * 100).round(),
                            enabled: canEdit,
                            onChanged: (v) => setState(
                              () => _draftAi = w.copyWith(capacity: v),
                            ),
                          ),
                          _WeightSlider(
                            label: 'Facilities match',
                            value: w.facilities,
                            normalizedPct: (norm.facilities * 100).round(),
                            enabled: canEdit,
                            onChanged: (v) => setState(
                              () => _draftAi = w.copyWith(facilities: v),
                            ),
                          ),
                          _WeightSlider(
                            label: 'Budget proximity',
                            value: w.budget,
                            normalizedPct: (norm.budget * 100).round(),
                            enabled: canEdit,
                            onChanged: (v) => setState(
                              () => _draftAi = w.copyWith(budget: v),
                            ),
                          ),
                          _WeightSlider(
                            label: 'Slot availability',
                            value: w.availability,
                            normalizedPct: (norm.availability * 100).round(),
                            enabled: canEdit,
                            onChanged: (v) => setState(
                              () => _draftAi = w.copyWith(availability: v),
                            ),
                          ),
                          _WeightSlider(
                            label: 'Add-ons & extras',
                            value: w.extras,
                            normalizedPct: (norm.extras * 100).round(),
                            enabled: canEdit,
                            onChanged: (v) => setState(
                              () => _draftAi = w.copyWith(extras: v),
                            ),
                          ),
                          SizedBox(height: s.sm),
                          AppCurrencyField(
                            label: 'Monthly LLM spend cap',
                            initialPaise: w.monthlyBudgetPaise,
                            enabled: canEdit,
                            onChangedPaise: (p) => _draftAi =
                                w.copyWith(monthlyBudgetPaise: p),
                          ),
                          SizedBox(height: s.xs),
                          Text(
                            'Spent this month: ${formatInrFromPaise(w.spentThisMonthPaise)} of ${formatInrFromPaise(w.monthlyBudgetPaise)}',
                            style: context.text.caption.tabular,
                          ),
                          if (canEdit) ...[
                            SizedBox(height: s.md),
                            AppPrimaryButton(
                              label: 'Save AI weights',
                              leadingIcon: AppIcons.check,
                              onPressed: () async {
                                final res = await ref
                                    .read(superAdminRepositoryProvider)
                                    .saveAiConfig(_draftAi!);
                                if (!context.mounted) return;
                                res.fold(
                                  ok: (saved) {
                                    setState(() => _draftAi = saved);
                                    ref.invalidate(aiWeightsConfigProvider);
                                    AppToast.show(
                                      context,
                                      message: 'Saved normalised AI weights.',
                                      tone: AppToastTone.success,
                                    );
                                  },
                                  err: (f) => AppToast.show(
                                    context,
                                    message: f.message,
                                    tone: AppToastTone.danger,
                                  ),
                                );
                              },
                            ),
                          ],
                        ],
                      ),
                    );
                    final sideColumn = Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SummaryCard(
                          overline: 'Live ranking preview',
                          title:
                              'Sample: "Annual day 400 students, stage & mic, ₹40,000"',
                          child: Column(
                            children: [
                              for (var i = 0; i < ranking.length; i++)
                                Container(
                                  padding: EdgeInsets.symmetric(vertical: s.sm),
                                  decoration: BoxDecoration(
                                    border: Border(
                                      bottom: BorderSide(color: c.line),
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Text(
                                        '#${i + 1}',
                                        style: context.text.h3.tabular,
                                      ),
                                      SizedBox(width: s.md),
                                      Expanded(
                                        child: Text(
                                          ranking[i].name,
                                          style: context.text.body.semibold,
                                        ),
                                      ),
                                      CircularGauge(
                                        percentage: ranking[i].score,
                                        size: 44,
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ),
                        SizedBox(height: s.md),
                        SummaryCard(
                          overline: 'Platform toggles',
                          title: 'Feature flags',
                          child: Column(
                            children: [
                              for (final flag in asyncFlags.valueOrNull ??
                                  const <FeatureFlagItem>[])
                                ToggleWithDescription(
                                  title: flag.title,
                                  description: flag.description,
                                  value: flag.enabled,
                                  enabled: canEdit,
                                  onChanged: (val) async {
                                    await ref
                                        .read(superAdminRepositoryProvider)
                                        .saveFeatureFlag(
                                          flag.copyWith(enabled: val),
                                        );
                                    ref.invalidate(featureFlagsProvider);
                                  },
                                ),
                            ],
                          ),
                        ),
                      ],
                    );
                    if (constraints.maxWidth >= 920) {
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(flex: 6, child: weightsCard),
                          SizedBox(width: s.lg),
                          Expanded(flex: 5, child: sideColumn),
                        ],
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        weightsCard,
                        SizedBox(height: s.lg),
                        sideColumn,
                      ],
                    );
                  },
                ),
              ],
            );
          },
        );
      },
    );
  }
}

class _WeightSlider extends StatelessWidget {
  const _WeightSlider({
    required this.label,
    required this.value,
    required this.normalizedPct,
    required this.enabled,
    required this.onChanged,
  });

  final String label;
  final double value;
  final int normalizedPct;
  final bool enabled;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text(label, style: context.text.body)),
            Text(
              '$normalizedPct%',
              style: context.text.body.semibold.tabular,
            ),
          ],
        ),
        Slider(
          value: value.clamp(0.0, 1.0),
          onChanged: enabled ? onChanged : null,
        ),
      ],
    );
  }
}

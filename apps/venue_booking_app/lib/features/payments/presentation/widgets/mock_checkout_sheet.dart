import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:venue_booking_app/features/payments/models/payment_models.dart';

/// In-app mock checkout sheet for local dev/demo (`provider == 'mock'`),
/// supporting all 4 backend mock checkout actions (`upi_success`, `card_success`,
/// `pending_then_success`, `failure`) without hardcoding amounts client-side.
class MockCheckoutSheet extends StatefulWidget {
  const MockCheckoutSheet({
    required this.order,
    required this.onOutcomeSelected,
    super.key,
  });

  final PaymentOrderInfo order;
  final ValueChanged<MockCheckoutOutcome> onOutcomeSelected;

  static Future<MockCheckoutOutcome?> show(
    BuildContext context, {
    required PaymentOrderInfo order,
  }) {
    return showModalBottomSheet<MockCheckoutOutcome>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => AppBottomSheet(
        title: 'SJB Local Mock Checkout',
        subtitle:
            'Order ${order.orderId} · Server amount ${formatInrFromPaise(order.amountPaise)}',
        child: MockCheckoutSheet(
          order: order,
          onOutcomeSelected: (outcome) => Navigator.of(ctx).pop(outcome),
        ),
      ),
    );
  }

  @override
  State<MockCheckoutSheet> createState() => _MockCheckoutSheetState();
}

class _MockCheckoutSheetState extends State<MockCheckoutSheet> {
  MockCheckoutOutcome _selected = MockCheckoutOutcome.upiSuccess;

  AppIcons _iconFor(MockCheckoutOutcome o) => switch (o) {
        MockCheckoutOutcome.upiSuccess => AppIcons.upi,
        MockCheckoutOutcome.cardSuccess => AppIcons.card,
        MockCheckoutOutcome.pendingThenSuccess => AppIcons.bank,
        MockCheckoutOutcome.failure => AppIcons.alert,
      };

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        PlasterCard(
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'PAYABLE AMOUNT',
                      style: t.overline.withColor(c.brass500),
                    ),
                    SizedBox(height: s.xxs),
                    Text(
                      formatInrFromPaise(widget.order.amountPaise),
                      style: t.h1.tabular.withColor(c.onNavy),
                    ),
                    Text(
                      'Receipt ${widget.order.receipt}',
                      style: t.caption.tabular.withColor(c.onNavyMuted),
                    ),
                  ],
                ),
              ),
              const StatusPill(
                label: 'Mock mode',
                tone: StatusTone.brass,
                icon: AppIcons.shieldCheck,
              ),
            ],
          ),
        ),
        SizedBox(height: s.md),
        Text(
          'Choose a local checkout outcome to test:',
          style: t.caption.semibold,
        ),
        SizedBox(height: s.sm),
        for (final outcome in MockCheckoutOutcome.values) ...[
          InkWell(
            onTap: () => setState(() => _selected = outcome),
            borderRadius: r.mdBorder,
            child: AnimatedContainer(
              duration:
                  context.motionPrefs.effectiveDuration(context.motion.fast),
              padding: EdgeInsets.all(s.md),
              decoration: BoxDecoration(
                color: _selected == outcome ? c.saffron100 : c.surface,
                borderRadius: r.mdBorder,
                border: Border.all(
                  color: _selected == outcome ? c.saffron600 : c.line,
                  width: _selected == outcome ? 1.5 : 1,
                ),
              ),
              child: Row(
                children: [
                  AppIcon(
                    _iconFor(outcome),
                    size: 20,
                    color: outcome == MockCheckoutOutcome.failure
                        ? c.danger
                        : (c.isDark ? c.saffron400 : c.navy900),
                  ),
                  SizedBox(width: s.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(outcome.label, style: t.body.semibold),
                        Text(outcome.description, style: t.caption),
                      ],
                    ),
                  ),
                  if (_selected == outcome)
                    AppIcon(
                      AppIcons.checkCircle,
                      size: 18,
                      color: c.saffron600,
                    ),
                ],
              ),
            ),
          ),
          SizedBox(height: s.xs),
        ],
        SizedBox(height: s.md),
        AppPrimaryButton(
          label: _selected == MockCheckoutOutcome.failure
              ? 'Simulate payment decline'
              : 'Complete payment (${formatInrFromPaise(widget.order.amountPaise)})',
          leadingIcon: _selected == MockCheckoutOutcome.failure
              ? AppIcons.alert
              : AppIcons.check,
          expanded: true,
          onPressed: () => widget.onOutcomeSelected(_selected),
        ),
      ],
    );
  }
}

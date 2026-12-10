import 'package:design_system/theme/app_theme.dart';
import 'package:design_system/tokens/typography.dart';
import 'package:flutter/widgets.dart';

enum DeviceFramePreset { phone, tablet, desktop }

/// Simulated device viewport frame for Admin "Preview as renter" & Gallery responsive previews.
class DeviceFrame extends StatelessWidget {
  const DeviceFrame({
    required this.preset,
    required this.child,
    this.label,
    super.key,
  });

  final DeviceFramePreset preset;
  final Widget child;
  final String? label;

  Size get _size => switch (preset) {
        DeviceFramePreset.phone => const Size(390, 844),
        DeviceFramePreset.tablet => const Size(768, 1024),
        DeviceFramePreset.desktop => const Size(1280, 800),
      };

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final r = context.radii;
    final targetSize = _size;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (label != null) ...[
          Text(
            '$label (${targetSize.width.toInt()}×${targetSize.height.toInt()})',
            style: context.text.caption.tabular.withColor(c.inkMuted),
          ),
          SizedBox(height: s.xs),
        ],
        Container(
          width: targetSize.width,
          height: targetSize.height,
          decoration: BoxDecoration(
            color: c.ivory50,
            borderRadius: r.lgBorder,
            border: Border.all(color: c.navy900, width: 3),
            boxShadow: context.elevation.e3,
          ),
          clipBehavior: Clip.antiAlias,
          child: MediaQuery(
            data: MediaQuery.of(context).copyWith(size: targetSize),
            child: child,
          ),
        ),
      ],
    );
  }
}

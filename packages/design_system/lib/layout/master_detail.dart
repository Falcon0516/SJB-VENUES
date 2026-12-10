import 'package:core/core.dart';
import 'package:design_system/theme/app_theme.dart';
import 'package:flutter/material.dart';

/// Master-detail split on medium/expanded screens; single active pane on compact.
class MasterDetail extends StatelessWidget {
  const MasterDetail({
    required this.master,
    required this.detail,
    this.showDetailOnCompact = false,
    this.masterFlex = 4,
    this.detailFlex = 6,
    super.key,
  });

  final Widget master;
  final Widget detail;
  final bool showDetailOnCompact;
  final int masterFlex;
  final int detailFlex;

  @override
  Widget build(BuildContext context) {
    final bp = context.breakpoint;
    final c = context.colors;

    if (bp == AppBreakpoint.compact) {
      return showDetailOnCompact ? detail : master;
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(flex: masterFlex, child: master),
        VerticalDivider(color: c.line, width: 1),
        Expanded(flex: detailFlex, child: detail),
      ],
    );
  }
}

import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:staff_console/features/admin/presentation/widgets/broadcast_sms_panel.dart';
import 'package:staff_console/features/super_admin/presentation/screens/ai_flags_screen.dart';
import 'package:staff_console/features/super_admin/presentation/screens/approval_policies_screen.dart';
import 'package:staff_console/features/super_admin/presentation/screens/audit_log_screen.dart';
import 'package:staff_console/features/super_admin/presentation/screens/cancellation_policy_screen.dart';
import 'package:staff_console/features/super_admin/presentation/screens/deposit_policy_screen.dart';
import 'package:staff_console/features/super_admin/presentation/screens/escalation_rules_screen.dart';
import 'package:staff_console/features/super_admin/presentation/screens/integrations_status_screen.dart';
import 'package:staff_console/features/super_admin/presentation/screens/roles_permissions_screen.dart';
import 'package:staff_console/features/super_admin/presentation/screens/system_status_screen.dart';
import 'package:staff_console/features/super_admin/presentation/screens/tax_invoice_screen.dart';

enum SetupSection {
  invoiceAndTax,
  escalation,
  approvalFlows,
  cancellation,
  deposit,
  roles,
  integrations,
  aiAndFlags,
  notificationCentre,
  auditLog,
  system,
}

/// Super Admin "Setup" Panel integrating all 11 system governance & notification tools.
class SetupHubScreen extends StatefulWidget {
  const SetupHubScreen({
    this.initialSection = SetupSection.invoiceAndTax,
    super.key,
  });

  final SetupSection initialSection;

  @override
  State<SetupHubScreen> createState() => _SetupHubScreenState();
}

class _SetupHubScreenState extends State<SetupHubScreen> {
  late SetupSection _section;

  @override
  void initState() {
    super.initState();
    _section = widget.initialSection;
  }

  @override
  void didUpdateWidget(covariant SetupHubScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialSection != oldWidget.initialSection &&
        widget.initialSection != _section) {
      _section = widget.initialSection;
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.space;
    final c = context.colors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          color: c.surface,
          padding: EdgeInsets.symmetric(horizontal: s.lg, vertical: s.xs),
          child: AppTabs(
            tabs: const [
              'Tax & invoices',
              'Escalation rules',
              'Approval flows',
              'Cancellation',
              'Deposit',
              'Roles',
              'Integrations',
              'AI & flags',
              'Notification centre',
              'Audit log',
              'System',
            ],
            selectedIndex: _section.index,
            onSelected: (i) =>
                setState(() => _section = SetupSection.values[i]),
          ),
        ),
        Expanded(
          child: switch (_section) {
            SetupSection.invoiceAndTax => const TaxInvoiceScreen(),
            SetupSection.escalation => const EscalationRulesScreen(),
            SetupSection.approvalFlows => const ApprovalPoliciesScreen(),
            SetupSection.cancellation => const CancellationPolicyScreen(),
            SetupSection.deposit => const DepositPolicyScreen(),
            SetupSection.roles => const RolesPermissionsScreen(),
            SetupSection.integrations => const IntegrationsStatusScreen(),
            SetupSection.aiAndFlags => const AiFlagsScreen(),
            SetupSection.notificationCentre =>
              const BroadcastSmsPanel(showHodDirectory: true),
            SetupSection.auditLog => const AuditLogScreen(),
            SetupSection.system => const SystemStatusScreen(),
          },
        ),
      ],
    );
  }
}

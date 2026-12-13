import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:staff_console/features/admin/presentation/screens/branding_admin_screen.dart';
import 'package:staff_console/features/admin/presentation/screens/catalog_admin_screen.dart';
import 'package:staff_console/features/admin/presentation/screens/contact_admin_screen.dart';
import 'package:staff_console/features/admin/presentation/screens/content_admin_screen.dart';
import 'package:staff_console/features/admin/presentation/screens/forms_admin_screen.dart';
import 'package:staff_console/features/admin/presentation/screens/notifications_admin_screen.dart';
import 'package:staff_console/features/admin/presentation/screens/pricing_admin_screen.dart';
import 'package:staff_console/features/admin/presentation/screens/users_admin_screen.dart';
import 'package:staff_console/features/admin/presentation/screens/venues_admin_screen.dart';

enum AdminSection {
  venues,
  catalog,
  pricing,
  forms,
  content,
  contact,
  notifications,
  users,
  branding,
}

/// Unified Admin Panel workspace switching seamlessly across all 9 Admin sections.
class AdminHubScreen extends StatefulWidget {
  const AdminHubScreen({
    this.initialSection = AdminSection.venues,
    this.onOpenAiWeights,
    super.key,
  });

  final AdminSection initialSection;
  final VoidCallback? onOpenAiWeights;

  @override
  State<AdminHubScreen> createState() => _AdminHubScreenState();
}

class _AdminHubScreenState extends State<AdminHubScreen> {
  late AdminSection _section;
  bool _openBroadcastTab = false;
  String? _lastSectionParam;

  @override
  void initState() {
    super.initState();
    _section = widget.initialSection;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final sectionParam = _querySection(context);
    if (sectionParam != null && sectionParam != _lastSectionParam) {
      _lastSectionParam = sectionParam;
      if (sectionParam == 'broadcast') {
        _section = AdminSection.notifications;
        _openBroadcastTab = true;
      }
    }
  }

  String? _querySection(BuildContext context) {
    try {
      return GoRouterState.of(context).uri.queryParameters['section'];
    } catch (_) {
      return null;
    }
  }

  @override
  void didUpdateWidget(covariant AdminHubScreen oldWidget) {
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
              'Venues & modes',
              'Catalogue',
              'Pricing & rules',
              'Forms',
              'Content',
              'Contact',
              'Notifications',
              'Users',
              'Branding',
            ],
            selectedIndex: _section.index,
            onSelected: (i) =>
                setState(() => _section = AdminSection.values[i]),
          ),
        ),
        Expanded(
          child: switch (_section) {
            AdminSection.venues => VenuesAdminScreen(
                onOpenPricing: () =>
                    setState(() => _section = AdminSection.pricing),
              ),
            AdminSection.catalog => const CatalogAdminScreen(),
            AdminSection.pricing => const PricingAdminScreen(),
            AdminSection.forms => FormsAdminScreen(
                onOpenAiWeights: widget.onOpenAiWeights,
              ),
            AdminSection.content => const ContentAdminScreen(),
            AdminSection.contact => const ContactAdminScreen(),
            AdminSection.notifications => NotificationsAdminScreen(
                initialShowBroadcast: _openBroadcastTab,
              ),
            AdminSection.users => const UsersAdminScreen(),
            AdminSection.branding => const BrandingAdminScreen(),
          },
        ),
      ],
    );
  }
}

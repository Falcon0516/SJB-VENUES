"""Canonical RBAC roles and permission definitions matching docs/contracts/permissions.md."""

from app.core.enums import PermissionCode, StaffRoleName

PERMISSION_DESCRIPTIONS: dict[PermissionCode, tuple[str, str]] = {
    PermissionCode.BOOKINGS_VIEW: ("bookings", "View booking requests, details, calendar, notes, and call logs"),
    PermissionCode.BOOKINGS_APPROVE: ("bookings", "Approve, approve with conditions, request changes, reject, or forward requests"),
    PermissionCode.BOOKINGS_OVERRIDE: ("bookings", "Override existing bookings"),
    PermissionCode.BOOKINGS_INTERNAL_CREATE: ("bookings", "Create internal bookings and maintenance/institute blocks"),
    PermissionCode.BOOKINGS_CANCEL: ("bookings", "Cancel bookings as staff"),
    PermissionCode.VENUES_VIEW: ("venues", "View all venues including hidden/maintenance venues"),
    PermissionCode.VENUES_EDIT: ("venues", "Create, edit, archive venues, media, operating hours, and rules"),
    PermissionCode.VENUES_BOOKING_MODE: ("venues", "Toggle per-venue instant/request booking mode and approval flow"),
    PermissionCode.CATALOG_EDIT: ("catalog", "Manage facilities and add-ons catalogues"),
    PermissionCode.PRICING_EDIT: ("pricing", "Manage venue rate cards and pricing rules"),
    PermissionCode.CONTENT_EDIT: ("content", "Manage CMS banners, FAQs, policies, and empty states"),
    PermissionCode.FORMS_EDIT: ("forms", "Manage customiser and profile dynamic form schemas"),
    PermissionCode.NOTIFICATIONS_EDIT: ("notifications", "Manage notification templates and channel routing"),
    PermissionCode.CONTACT_EDIT: ("contact", "Manage admin contact info, callback hours, and meeting slots"),
    PermissionCode.BRANDING_EDIT: ("branding", "Manage institution branding, logo, and limited accent colour"),
    PermissionCode.PAYMENTS_VIEW: ("payments", "View transactions, payment deadlines, and reconciliation"),
    PermissionCode.PAYMENTS_REFUND: ("payments", "Issue payment refunds"),
    PermissionCode.DEPOSITS_RELEASE: ("deposits", "Release security deposits with optional itemised deductions"),
    PermissionCode.INVOICES_VIEW: ("invoices", "View and download issued tax invoices and credit notes"),
    PermissionCode.INVOICES_REISSUE: ("invoices", "Reissue invoices and generate credit notes"),
    PermissionCode.USERS_VIEW: ("users", "View renter and staff users, profiles, and documents"),
    PermissionCode.USERS_MANAGE: ("users", "Verify/block renters, verify documents, manage staff, revoke sessions"),
    PermissionCode.ROLES_MANAGE: ("rbac", "View and edit the role-permission matrix"),
    PermissionCode.REPORTS_VIEW: ("reports", "View operational utilisation and revenue reports"),
    PermissionCode.REPORTS_EXECUTIVE: ("reports", "View Principal executive overview reports"),
    PermissionCode.PRIORITY_RESERVE: ("bookings", "Create institute priority reservations"),
    PermissionCode.AUDIT_VIEW: ("audit", "View the append-only audit log"),
    PermissionCode.CONFIG_ESCALATION: ("config", "Manage escalation rules and run rule tester"),
    PermissionCode.CONFIG_APPROVAL_WORKFLOWS: ("config", "Manage approval workflow policies"),
    PermissionCode.CONFIG_CANCELLATION: ("config", "Manage cancellation tiers and reschedule settings"),
    PermissionCode.CONFIG_DEPOSIT: ("config", "Manage global security deposit rules"),
    PermissionCode.CONFIG_TAX_INVOICE: ("config", "Manage GST tax configuration, numbering, and invoice templates"),
    PermissionCode.CONFIG_INTEGRATIONS: ("config", "View integrations status and adapter configuration"),
    PermissionCode.CONFIG_AI: ("config", "Manage AI customiser enablement, weights, and monthly budget"),
    PermissionCode.CONFIG_FLAGS: ("config", "Toggle platform feature flags"),
    PermissionCode.SETTINGS_EDIT: ("settings", "Edit general operational platform settings"),
}

_ALL_PERMS = [p.value for p in PermissionCode]
_ADMIN_EXCLUDED = {
    PermissionCode.ROLES_MANAGE.value,
    PermissionCode.BOOKINGS_OVERRIDE.value,
    PermissionCode.PRIORITY_RESERVE.value,
    PermissionCode.REPORTS_EXECUTIVE.value,
}

DEFAULT_ROLE_DEFINITIONS: dict[StaffRoleName, tuple[str, str, list[str]]] = {
    StaffRoleName.SUPER_ADMIN: (
        "Super Admin",
        "Full system governance, configuration, integrations, roles, and audit log.",
        _ALL_PERMS,
    ),
    StaffRoleName.ADMINISTRATION: (
        "College Administration",
        "Day-to-day operations, request review, calendar, venues, pricing, content, and users.",
        [
            p
            for p in _ALL_PERMS
            if not p.startswith("config.") and p not in _ADMIN_EXCLUDED
        ],
    ),
    StaffRoleName.PRINCIPAL: (
        "Principal",
        "Request approvals, overrides, priority reservations, and executive reports.",
        [
            PermissionCode.BOOKINGS_VIEW.value,
            PermissionCode.BOOKINGS_APPROVE.value,
            PermissionCode.BOOKINGS_OVERRIDE.value,
            PermissionCode.PRIORITY_RESERVE.value,
            PermissionCode.REPORTS_VIEW.value,
            PermissionCode.REPORTS_EXECUTIVE.value,
            PermissionCode.VENUES_VIEW.value,
            PermissionCode.AUDIT_VIEW.value,
        ],
    ),
    StaffRoleName.FINANCE: (
        "Finance",
        "Payments, refunds, security deposit releases, invoices, and financial reports.",
        [
            PermissionCode.PAYMENTS_VIEW.value,
            PermissionCode.PAYMENTS_REFUND.value,
            PermissionCode.DEPOSITS_RELEASE.value,
            PermissionCode.INVOICES_VIEW.value,
            PermissionCode.INVOICES_REISSUE.value,
            PermissionCode.REPORTS_VIEW.value,
        ],
    ),
    StaffRoleName.VENUE_COORDINATOR: (
        "Venue Coordinator",
        "Assigned venue viewing, calendar, and internal event/block creation.",
        [
            PermissionCode.BOOKINGS_VIEW.value,
            PermissionCode.VENUES_VIEW.value,
            PermissionCode.BOOKINGS_INTERNAL_CREATE.value,
        ],
    ),
}

# Canonical Permissions & RBAC Contract

> **Owner:** A01 (`backend/app/modules/rbac`). All FastAPI staff/admin routes must enforce permissions via `require_permission(...)` or `require_any_permission(...)`. Venue-scoped roles (`venue_coordinator`) additionally require `require_venue_access`.

## 1. Canonical Permission Strings (36)

### Bookings & Priority
- `bookings.view` — View booking requests, details, calendar, notes, and call logs
- `bookings.approve` — Approve, approve with conditions, request changes, reject, or forward requests
- `bookings.override` — Override existing bookings (Principal power)
- `bookings.internal_create` — Create internal bookings and venue maintenance/institute blocks
- `bookings.cancel` — Cancel bookings as staff
- `priority.reserve` — Create institute priority reservations that may affect overlapping bookings

### Venues
- `venues.view` — View all venues including hidden/maintenance venues and venue configuration
- `venues.edit` — Create, edit, archive venues, media, operating hours, and venue rules
- `venues.booking_mode` — Toggle per-venue `booking_mode` (`instant` vs `request`) and assign approval policy

### Catalogue, Pricing & Operations Content
- `catalog.edit` — Manage facilities and add-ons catalogues
- `pricing.edit` — Manage venue rate cards and pricing rules
- `content.edit` — Manage CMS banners, FAQs, policies, and empty states
- `forms.edit` — Manage customiser and profile dynamic form schemas
- `notifications.edit` — Manage notification templates and per-event channel routing
- `contact.edit` — Manage admin contact details, callback hours, and meeting slots
- `branding.edit` — Manage institution branding, logo, and limited accent colour

### Finance, Deposits & Invoices
- `payments.view` — View transactions, payment deadlines, and reconciliation reports
- `payments.refund` — Issue payment refunds
- `deposits.release` — Release security deposits in full or with itemised deductions
- `invoices.view` — View and download issued invoices and credit notes
- `invoices.reissue` — Reissue invoices and generate credit notes

### Users, Roles & Audit
- `users.view` — View renter and staff user lists, profiles, and documents
- `users.manage` — Verify/block renters, verify documents, manage staff accounts, revoke sessions
- `roles.manage` — View and edit the role-permission matrix (Super Admin)
- `audit.view` — View the append-only audit log

### Reports
- `reports.view` — View utilisation, revenue, turnaround, and operational reports
- `reports.executive` — View Principal executive overview reports

### System Configuration (Super Admin)
- `config.escalation` — Manage escalation rules and run rule tester
- `config.approval_workflows` — Manage approval policies
- `config.cancellation` — Manage global cancellation tiers and reschedule rules
- `config.deposit` — Manage global security deposit rules
- `config.tax_invoice` — Manage GST/tax configuration, invoice numbering, and invoice template designer
- `config.integrations` — View integration health/configuration status
- `config.ai` — Manage AI customiser enablement, weights, and monthly budget
- `config.flags` — Toggle feature flags
- `settings.edit` — Edit general operational settings (e.g. `booking.*` defaults)

## 2. Seeded Roles & Default Permission Grants

| Role | Display Name | Default Grants | Venue Scope |
|---|---|---|---|
| `super_admin` | Super Admin | All 36 permissions | All venues |
| `administration` | College Administration | All permissions **except** `config.*` (8), `roles.manage`, `bookings.override`, `priority.reserve`, `reports.executive` (24 permissions) | All venues |
| `principal` | Principal | `bookings.view`, `bookings.approve`, `bookings.override`, `priority.reserve`, `reports.view`, `reports.executive`, `venues.view`, `audit.view` (8 permissions) | All venues |
| `finance` | Finance | `payments.view`, `payments.refund`, `deposits.release`, `invoices.view`, `invoices.reissue`, `reports.view` (6 permissions) | All venues |
| `venue_coordinator` | Venue Coordinator | `bookings.view`, `venues.view`, `bookings.internal_create` (3 permissions) | Assigned venues only (`user_venue_assignments`) |

## 3. Effective Entitlements (`GET /staff/me`)

`GET /staff/me` returns the authenticated staff member's profile, `roles`, `permissions` (sorted deduplicated effective list), `assigned_venue_ids` (for `venue_coordinator`, or `null` for unrestricted roles), and `navigation` entitlements map so App B only renders permitted sections while backend endpoints enforce permissions independently.

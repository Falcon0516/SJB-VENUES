# Canonical Settings Keys Contract

> **Owner:** A01 (`backend/app/modules/settings`). Every `[configurable]` platform setting is stored in `settings`, validated against a strict Pydantic schema in the settings registry, versioned in `settings_versions`, cached in Redis with explicit invalidation, and audit-logged on every change.

## 1. Settings Catalogue

| Key | Type / Schema | Default | Required Write Permission | Public (`GET /settings/public`) |
|---|---|---|---|---|
| `booking.advance_window_days` | `int` (1..365) | `30` | `settings.edit` | Yes |
| `booking.min_lead_hours` | `int` (0..720) | `24` | `settings.edit` | Yes |
| `booking.max_duration_hours` | `int` (1..720) | `72` | `settings.edit` | Yes |
| `booking.hold_minutes` | `int` (5..120) | `15` | `settings.edit` | Yes |
| `booking.payment_deadline_hours` | `int` (1..336) | `24` | `settings.edit` | Yes |
| `booking.default_buffer_minutes` | `int` (0..240) | `30` | `settings.edit` | Yes |
| `booking.operating_hours_default` | `OperatingHoursConfig` | Mon–Sat `08:00`–`20:00`, Sun closed | `settings.edit` | Yes |
| `booking.default_approval_policy_id` | `UUID \| null` | Seeded Standard (`any_one`) policy UUID | `config.approval_workflows` | No |
| `cancellation.tiers` | `CancellationConfig` | `>168h: 100%`, `>=48h: 50%`, `>=0h: 0%`; reschedule allowed `>=48h`, max 1 | `config.cancellation` | Yes |
| `deposit.policy` | `DepositPolicyConfig` | `enabled: true, mode: fixed, fixed_paise: 500000, percent: 10, min_paise: 200000, max_paise: 2500000, release_after_hours: 72, allow_deductions: true` | `config.deposit` | Yes (summary fields) |
| `tax.config` | `TaxConfig` | `gst_enabled: true, gstin: "", legal_name: "SJB Institute of Technology", state_code: "29", state_name: "Karnataka", price_entry_mode: "exclusive", lines: [rental/addons/cleaning @ 18%], deposit_taxable: false, split_cgst_sgst_when_same_state: true, rounding: "nearest_rupee_on_total"` | `config.tax_invoice` | Yes (rates & mode) |
| `invoice.numbering` | `InvoiceNumberingConfig` | `{ "pattern": "SJB/{FY}/{SEQ:5}", "fy_start_month": 4 }` | `config.tax_invoice` | No |
| `contact.admin` | `ContactAdminConfig` | Campus office phones, email, callback hours, meeting slots, link template, auto-reply | `contact.edit` | Yes |
| `branding` | `BrandingConfig` | Logo URL, accent colour (`navy` \| `brass` \| `deep_navy`), institution name, address, GST header/footer | `branding.edit` | Yes |
| `ai.enabled` | `bool` | `true` | `config.ai` | Yes |
| `ai.weights` | `AIWeightsConfig` | `{ "capacity": 0.30, "facilities": 0.25, "budget": 0.20, "availability": 0.15, "extras": 0.10 }` | `config.ai` | No |
| `ai.monthly_budget_paise` | `int` (>= 0) | `500000` (Rs 5,000) | `config.ai` | No |
| `notifications.channels_per_event` | `dict[NotificationEvent, ChannelToggle]` | `email+push+in_app` enabled for all; `sms` enabled for payment/hold/reminders | `notifications.edit` | No |
| `flags.ai_customiser_enabled` | `bool` | `true` | `config.flags` | Yes |
| `flags.instant_booking_enabled` | `bool` | `true` | `config.flags` | Yes |
| `flags.reviews_enabled` | `bool` | `true` | `config.flags` | Yes |
| `flags.reschedule_enabled` | `bool` | `true` | `config.flags` | Yes |
| `flags.callback_requests_enabled` | `bool` | `true` | `config.flags` | Yes |
| `flags.maintenance_mode` | `bool` | `false` | `config.flags` | Yes |

> Any additional `flags.<name>` key matching `^flags\.[a-z][a-z0-9_]{1,60}$` is accepted as a `bool` setting gated by `config.flags` and exposed in `/settings/public`.

## 2. Value Validation & Error Behaviour

- Invalid keys or values failing Pydantic validation raise `AppError(code="CONFIG_INVALID", status=422)`.
- `tax.config` defaults carry `"notes": "Placeholder GST/SAC values — to be confirmed with the college accounts office."` for UI display.
- All monetary values in settings are integer paise (`*_paise`).

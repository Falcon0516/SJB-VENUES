# Canonical Enums Contract

> **Owner:** A01 (`backend/app/core/enums.py`). All backend modules and Flutter packages must use these exact string values. Do not invent new enum values without updating this contract and `enums.py`.

## 1. Environment & Adapter Modes

| Enum | Values | Notes |
|---|---|---|
| `AppEnv` | `local`, `staging`, `production` | `production` refuses dev adapters |
| `AuthMode` | `dev`, `firebase` | `dev` accepts `dev:<provider>:<identifier>` tokens |
| `PaymentProviderType` | `mock`, `razorpay` | `mock` refused in `production` |
| `SMSProviderType` | `console`, `msg91`, `twilio` | `console` refused in `production` |
| `EmailProviderType` | `smtp`, `sendgrid`, `ses` | `smtp` targets Mailpit locally |
| `StorageProviderType` | `minio`, `s3`, `cloudinary` | `minio` is local S3-compatible store |
| `LLMProviderType` | `none`, `gemini`, `openai`, `anthropic` | `none` uses deterministic rule fallback |

## 2. Identity, Auth & Roles

| Enum | Values | Notes |
|---|---|---|
| `UserRoleType` | `renter`, `staff` | Top-level account classification |
| `RenterType` | `external_organisation`, `external_individual` | App A external renter types (no student clubs/internal depts) |
| `RenterCategory` | `external_organisation`, `external_individual`, `internal` | Used in `rate_cards` and `bookings.renter_type` (`internal` is staff-created only) |
| `AuthProvider` | `firebase_google`, `firebase_phone`, `email_otp`, `phone_otp`, `password` | Recorded in `users.auth_providers` |
| `StaffRoleName` | `super_admin`, `administration`, `principal`, `venue_coordinator`, `finance` | Seeded RBAC roles |

## 3. Venues, Catalog & Availability

| Enum | Values | Notes |
|---|---|---|
| `VenueStatus` | `active`, `hidden`, `maintenance` | Public visibility and availability status |
| `BookingMode` | `request`, `instant` | Per-venue booking flow |
| `MediaKind` | `photo`, `video`, `360`, `floorplan` | `venue_media.kind` |
| `AddonUnit` | `piece`, `hour`, `event` | `addons.unit` |
| `BlockReason` | `maintenance`, `institute`, `exam`, `holiday`, `priority_reservation` | `blocks.reason` |

## 4. Pricing, Deposits & Tax

| Enum | Values | Notes |
|---|---|---|
| `PricingRuleScope` | `global`, `venue`, `category` | `pricing_rules.scope` |
| `PricingRuleType` | `discount`, `surcharge`, `deposit`, `cleaning`, `tax` | `pricing_rules.type` |
| `DepositMode` | `fixed`, `percent_of_rental`, `per_venue` | `deposit.policy.mode` |
| `DepositStatus` | `held`, `released`, `partially_released`, `forfeited` | `deposits.status` |
| `TaxPriceEntryMode` | `exclusive`, `inclusive` | `tax.config.price_entry_mode` |
| `TaxRoundingMode` | `nearest_rupee_on_total`, `nearest_paise`, `half_up_paise` | `tax.config.rounding` |

## 5. Booking Lifecycle & Approvals

### `BookingStatus`
Values:
- `draft`
- `requested`
- `under_review`
- `needs_changes`
- `approved`
- `payment_pending`
- `confirmed`
- `completed`
- `rejected`
- `expired`
- `cancelled`

Derived sets:
- **Slot-blocking statuses:** `requested`, `under_review`, `needs_changes`, `approved`, `payment_pending`, `confirmed`
- **Non-terminal statuses:** `draft`, `requested`, `under_review`, `needs_changes`, `approved`, `payment_pending`, `confirmed`
- **Terminal statuses:** `completed`, `rejected`, `expired`, `cancelled`

### Allowed Transitions (`BookingStatus`)

| From | To | Actor |
|---|---|---|
| `draft` | `requested` | `renter` (request mode) |
| `draft` | `payment_pending` | `renter` (instant mode) |
| `requested` | `under_review` | `staff` |
| `requested`, `under_review` | `approved` | `staff` (policy satisfied) |
| `requested`, `under_review` | `needs_changes` | `staff` |
| `needs_changes` | `requested` | `renter` |
| `requested`, `under_review`, `needs_changes` | `rejected` | `staff` (reason mandatory) |
| `requested`, `under_review`, `needs_changes` | `expired` | `system` (`auto_expire_hours`) |
| `approved` | `confirmed` | `system` (payment webhook captured) |
| `approved` | `expired` | `system` (`payment_deadline` passed) |
| `payment_pending` | `confirmed` | `system` (payment webhook captured) |
| `payment_pending` | `expired` | `system` (`hold_expires_at` passed) |
| `confirmed` | `completed` | `system` (`ends_at` passed) |
| Any non-terminal | `cancelled` | `renter` or `staff` |

### Approval & Escalation Enums

| Enum | Values | Notes |
|---|---|---|
| `ApprovalPolicyMode` | `any_one`, `sequential`, `all_required` | `approval_policies.mode` |
| `ApprovalDecision` | `approve`, `approve_with_conditions`, `request_changes`, `reject`, `forward` | Staff decision actions |
| `EscalationMatchMode` | `all`, `any` | `escalation_rules.match` |
| `EscalationOperator` | `eq`, `neq`, `in`, `not_in`, `gt`, `gte`, `lt`, `lte`, `between` | Rule condition operators |
| `EscalationField` | `venue_id`, `venue_tag`, `renter_type`, `attendees`, `duration_hours`, `duration_days`, `total_paise`, `addons_total_paise`, `days_ahead`, `is_weekend`, `event_type` | Rule condition fields |
| `BookingEventType` | `created`, `submitted`, `opened_for_review`, `approved`, `approved_with_conditions`, `changes_requested`, `resubmitted`, `rejected`, `forwarded`, `payment_initiated`, `payment_captured`, `payment_failed`, `confirmed`, `completed`, `expired`, `cancelled`, `rescheduled`, `note_added`, `call_logged`, `callback_requested`, `priority_affected`, `deposit_released`, `refund_issued` | `booking_events.type` |

## 6. Payments, Refunds & Invoices

| Enum | Values | Notes |
|---|---|---|
| `PaymentStatus` | `created`, `authorized`, `captured`, `failed`, `refunded`, `partially_refunded` | `payments.status` |
| `PaymentMethod` | `upi`, `card`, `netbanking`, `wallet`, `mock`, `other` | `payments.method` |
| `RefundStatus` | `pending`, `processed`, `failed` | `refunds.status` |
| `InvoiceKind` | `tax_invoice`, `credit_note` | `invoices.kind` |
| `PaperSize` | `A4`, `Letter` | Invoice template page size |

## 7. Notifications, CMS, Forms & Reviews

| Enum | Values | Notes |
|---|---|---|
| `NotificationEvent` | `booking_requested`, `request_received_staff`, `needs_changes`, `approved_pay_now`, `rejected`, `payment_received`, `payment_failed`, `hold_expiring`, `reminder_24h`, `reminder_2h`, `post_event_review`, `cancelled`, `refund_issued`, `deposit_released`, `rescheduled`, `priority_reservation_affected`, `callback_requested`, `request_waiting_too_long`, `invoice_ready` | 19 canonical notification events |
| `NotificationChannel` | `email`, `sms`, `push`, `in_app` | Delivery channels |
| `NotificationDeliveryStatus` | `queued`, `sent`, `delivered`, `failed`, `skipped` | `notification_log.status` |
| `VersionedDocStatus` | `draft`, `published`, `archived` | `invoice_templates`, `form_definitions`, `cms_blocks` |
| `FormKey` | `customiser`, `profile` | Dynamic form keys |
| `ReviewStatus` | `pending`, `published`, `hidden` | `reviews.status` |
| `DocumentKind` | `id_proof`, `org_letter`, `gst_certificate`, `event_permit`, `other` | `documents.kind` |
| `DocumentStatus` | `pending`, `verified`, `rejected` | `documents.status` |
| `CallbackStatus` | `pending`, `scheduled`, `completed`, `cancelled` | `callback_requests.status` |
| `Locale` | `en` | English only in v1; ARB scaffolding retained |

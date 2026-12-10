# SJB Venue Hub — TRAI DLT SMS Template Registry

> **Status:** Seeded placeholder DLT Template IDs pending final registration on the college's TRAI DLT portal (`SMS_DLT_ENTITY_ID`).
> **Sender / Header:** `SJBVHB` (Service Implicit / Transactional).
> **Note:** In DLT registration, each `{{variable}}` placeholder maps to `{#var#}` (up to 30 characters per variable).

| Event | Placeholder DLT Template ID | Category | Registered DLT Text (`{#var#}`) | Backend Template (`{{variable}}`) |
|---|---|---|---|---|
| `booking_requested` | `1107160000000000001` | Service Implicit | `SJB Venue Hub: Request {#var#} for {#var#} on {#var#} has been received. We will notify you once reviewed.` | `SJB Venue Hub: Request {{ booking_ref }} for {{ venue }} on {{ date }} has been received. We will notify you once reviewed.` |
| `request_received_staff` | `1107160000000000002` | Service Implicit | `SJB Venue Desk: New request {#var#} for {#var#} on {#var#} from {#var#} awaits review.` | `SJB Venue Desk: New request {{ booking_ref }} for {{ venue }} on {{ date }} from {{ renter_name }} awaits review.` |
| `needs_changes` | `1107160000000000003` | Service Implicit | `SJB Venue Hub: Update needed on request {#var#} for {#var#}. Note: {#var#}. Please edit and resubmit.` | `SJB Venue Hub: Update needed on request {{ booking_ref }} for {{ venue }}. Note: {{ reason }}. Please edit and resubmit.` |
| `approved_pay_now` | `1107160000000000004` | Service Implicit | `SJB Venue Hub: Request {#var#} for {#var#} approved. Pay {#var#} by {#var#} to confirm: {#var#}` | `SJB Venue Hub: Request {{ booking_ref }} for {{ venue }} approved. Pay {{ amount }} by {{ deadline }} to confirm: {{ pay_link }}` |
| `rejected` | `1107160000000000005` | Service Implicit | `SJB Venue Hub: Request {#var#} for {#var#} on {#var#} was declined. Reason: {#var#}.` | `SJB Venue Hub: Request {{ booking_ref }} for {{ venue }} on {{ date }} was declined. Reason: {{ reason }}.` |
| `payment_received` | `1107160000000000006` | Transactional | `SJB Venue Hub: Payment of {#var#} received. Booking {#var#} for {#var#} on {#var#} is confirmed.` | `SJB Venue Hub: Payment of {{ amount }} received. Booking {{ booking_ref }} for {{ venue }} on {{ date }} is confirmed.` |
| `payment_failed` | `1107160000000000007` | Transactional | `SJB Venue Hub: Payment for {#var#} ({#var#}) failed. Try again before {#var#}: {#var#}` | `SJB Venue Hub: Payment for {{ booking_ref }} ({{ amount }}) failed. Try again before {{ deadline }}: {{ pay_link }}` |
| `hold_expiring` | `1107160000000000008` | Service Implicit | `SJB Venue Hub: Hold for {#var#} ({#var#}) expires at {#var#}. Pay {#var#} now: {#var#}` | `SJB Venue Hub: Hold for {{ booking_ref }} ({{ venue }}) expires at {{ deadline }}. Pay {{ amount }} now: {{ pay_link }}` |
| `reminder_24h` | `1107160000000000009` | Service Implicit | `SJB Venue Hub Reminder: Your booking {#var#} at {#var#} starts on {#var#}. Keep your QR pass ready.` | `SJB Venue Hub Reminder: Your booking {{ booking_ref }} at {{ venue }} starts on {{ date }}. Keep your QR pass ready.` |
| `reminder_2h` | `1107160000000000010` | Service Implicit | `SJB Venue Hub: Your booking {#var#} at {#var#} begins in 2 hours ({#var#}).` | `SJB Venue Hub: Your booking {{ booking_ref }} at {{ venue }} begins in 2 hours ({{ date }}).` |
| `post_event_review` | `1107160000000000011` | Service Implicit | `SJB Venue Hub: Thank you for using {#var#} ({#var#}). Share a quick review in the app.` | `SJB Venue Hub: Thank you for using {{ venue }} ({{ booking_ref }}). Share a quick review in the app.` |
| `cancelled` | `1107160000000000012` | Service Implicit | `SJB Venue Hub: Booking {#var#} for {#var#} has been cancelled. Reason: {#var#}.` | `SJB Venue Hub: Booking {{ booking_ref }} for {{ venue }} has been cancelled. Reason: {{ reason }}.` |
| `refund_issued` | `1107160000000000013` | Transactional | `SJB Venue Hub: Refund of {#var#} issued for {#var#}. It will reflect in 5-7 working days.` | `SJB Venue Hub: Refund of {{ refund_amount }} issued for {{ booking_ref }}. It will reflect in 5-7 working days.` |
| `deposit_released` | `1107160000000000014` | Transactional | `SJB Venue Hub: Security deposit for {#var#} settled. Released amount: {#var#}.` | `SJB Venue Hub: Security deposit for {{ booking_ref }} settled. Released amount: {{ refund_amount }}.` |
| `rescheduled` | `1107160000000000015` | Service Implicit | `SJB Venue Hub: Booking {#var#} for {#var#} rescheduled to {#var#}.` | `SJB Venue Hub: Booking {{ booking_ref }} for {{ venue }} rescheduled to {{ date }}.` |
| `priority_reservation_affected` | `1107160000000000016` | Service Implicit | `SJB Venue Hub Urgent: Institute priority event affects {#var#} ({#var#}). Check app for reschedule or full refund options.` | `SJB Venue Hub Urgent: Institute priority event affects {{ booking_ref }} ({{ venue }}). Check app for reschedule or full refund options.` |
| `callback_requested` | `1107160000000000017` | Service Implicit | `SJB Venue Desk: Callback request from {#var#} for {#var#} has been logged.` | `SJB Venue Desk: Callback request from {{ renter_name }} for {{ callback_slot }} has been logged.` |
| `request_waiting_too_long` | `1107160000000000018` | Service Implicit | `SJB Venue Desk SLA: Request {#var#} ({#var#}) has awaited review for {#var#}h.` | `SJB Venue Desk SLA: Request {{ booking_ref }} ({{ venue }}) has awaited review for {{ hours_waiting }}h.` |
| `invoice_ready` | `1107160000000000019` | Service Implicit | `SJB Venue Hub: Tax invoice {#var#} ({#var#}) for {#var#} is ready in your account.` | `SJB Venue Hub: Tax invoice {{ invoice_number }} ({{ amount }}) for {{ booking_ref }} is ready in your account.` |

## OTP Authentication Template (managed by `auth` module)
- **OTP Verification (`otp_login`)**: `Your SJB Venue Hub verification code is {#var#}. Valid for 5 minutes. Do not share this code.`

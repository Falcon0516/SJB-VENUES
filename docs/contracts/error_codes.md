# Canonical Error Codes Contract

> **Owner:** A01 (`backend/app/core/errors.py`, `backend/app/core/enums.py`). All API errors return the single canonical JSON envelope:
>
> ```json
> {
>   "code": "SLOT_UNAVAILABLE",
>   "message": "Human-readable explanation.",
>   "details": {}
> }
> ```

## 1. Error Codes Registry

| Code | HTTP Status | Description |
|---|---|---|
| `VALIDATION_ERROR` | `422` | Request payload, query, or path failed Pydantic/FastAPI validation (`details.errors` contains field errors) |
| `UNAUTHENTICATED` | `401` | Missing, malformed, expired, or revoked authentication credentials |
| `FORBIDDEN` | `403` | Authenticated user lacks required permission or venue access |
| `NOT_FOUND` | `404` | Requested entity does not exist or is not visible to caller |
| `CONFLICT` | `409` | Generic resource conflict (duplicate email/slug/unique constraint) |
| `SLOT_UNAVAILABLE` | `409` | Requested time range overlaps an active booking or maintenance/priority block |
| `OUTSIDE_OPERATING_HOURS` | `422` | Requested start/end falls outside venue operating hours |
| `OUTSIDE_BOOKING_WINDOW` | `422` | Requested date exceeds `max_advance_days` / `booking.advance_window_days` |
| `LEAD_TIME_TOO_SHORT` | `422` | Requested start is sooner than `min_lead_hours` |
| `BLACKOUT_DATE` | `422` | Requested date falls on a configured blackout date or block |
| `CAPACITY_EXCEEDED` | `422` | Requested attendee count exceeds venue capacity |
| `DURATION_EXCEEDED` | `422` | Booking duration exceeds `max_duration_hours` |
| `INVALID_TRANSITION` | `409` | Booking state machine transition is not allowed from current status |
| `VERSION_CONFLICT` | `409` | Optimistic locking mismatch (`version` changed concurrently) |
| `ALREADY_DECIDED` | `409` | Approval step or booking already decided (first valid action wins) |
| `APPROVAL_STEP_NOT_ALLOWED` | `403` | Current role/user cannot act on this approval step or escalation blocks admin-only approval |
| `ADDON_STOCK` | `409` | Requested add-on quantity exceeds available stock or min/max limits |
| `PRICE_CHANGED` | `409` | Client quoted price differs from current server calculation |
| `PAYMENT_FAILED` | `402` | Payment order/capture failed at gateway |
| `PAYMENT_SIGNATURE_INVALID` | `400` | Razorpay/webhook HMAC signature verification failed |
| `REFUND_NOT_ALLOWED` | `409` | Refund requested when booking/payment/deposit state or tier disallows it |
| `RATE_LIMITED` | `429` | Redis token-bucket limit exceeded (includes `Retry-After` header) |
| `OTP_INVALID` | `400` | Submitted OTP code does not match or max attempts exceeded |
| `OTP_EXPIRED` | `400` | OTP has expired (5-minute TTL) or was not requested |
| `TWO_FACTOR_REQUIRED` | `401` | Staff login succeeded password check; 2FA verification required with temporary token |
| `ACCOUNT_BLOCKED` | `403` | User account is blocked by staff/admin |
| `IDEMPOTENCY_CONFLICT` | `409` | Same `Idempotency-Key` reused with a different request payload hash |
| `UPLOAD_INVALID` | `422` | Uploaded file fails MIME, size, or dimension validation |
| `TEMPLATE_INVALID` | `422` | Notification or invoice template syntax/schema is invalid |
| `CONFIG_INVALID` | `422` | Setting key unknown or setting value failed schema validation |
| `INTERNAL_ERROR` | `500` | Unexpected unhandled server error (no stack trace leaked in response) |
| `SERVICE_UNAVAILABLE` | `503` | Readiness dependency (DB, Redis, Storage) is unavailable |

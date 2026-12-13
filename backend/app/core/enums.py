"""Canonical enumerations and contract constants mirroring docs/contracts/."""

from enum import StrEnum


class AppEnv(StrEnum):
    LOCAL = "local"
    STAGING = "staging"
    PRODUCTION = "production"


class AuthMode(StrEnum):
    DEV = "dev"
    FIREBASE = "firebase"


class PaymentProviderType(StrEnum):
    MOCK = "mock"
    RAZORPAY = "razorpay"


class SMSProviderType(StrEnum):
    CONSOLE = "console"
    MSG91 = "msg91"
    TWILIO = "twilio"
    WEBHOOK = "webhook"
    TERMUX = "termux"
    WS_RELAY = "ws_relay"


class EmailProviderType(StrEnum):
    SMTP = "smtp"
    SENDGRID = "sendgrid"
    SES = "ses"


class StorageProviderType(StrEnum):
    MINIO = "minio"
    S3 = "s3"
    CLOUDINARY = "cloudinary"


class LLMProviderType(StrEnum):
    NONE = "none"
    GEMINI = "gemini"
    OPENAI = "openai"
    ANTHROPIC = "anthropic"
    GROK = "grok"
    GROQ = "groq"


class UserRoleType(StrEnum):
    RENTER = "renter"
    STAFF = "staff"


class RenterType(StrEnum):
    EXTERNAL_ORGANISATION = "external_organisation"
    EXTERNAL_INDIVIDUAL = "external_individual"


class RenterCategory(StrEnum):
    EXTERNAL_ORGANISATION = "external_organisation"
    EXTERNAL_INDIVIDUAL = "external_individual"
    INTERNAL = "internal"


class AuthProvider(StrEnum):
    FIREBASE_GOOGLE = "firebase_google"
    FIREBASE_PHONE = "firebase_phone"
    EMAIL_OTP = "email_otp"
    PHONE_OTP = "phone_otp"
    PASSWORD = "password"


class StaffRoleName(StrEnum):
    SUPER_ADMIN = "super_admin"
    ADMINISTRATION = "administration"
    PRINCIPAL = "principal"
    VENUE_COORDINATOR = "venue_coordinator"
    FINANCE = "finance"


class PermissionCode(StrEnum):
    BOOKINGS_VIEW = "bookings.view"
    BOOKINGS_APPROVE = "bookings.approve"
    BOOKINGS_OVERRIDE = "bookings.override"
    BOOKINGS_INTERNAL_CREATE = "bookings.internal_create"
    BOOKINGS_CANCEL = "bookings.cancel"

    VENUES_VIEW = "venues.view"
    VENUES_EDIT = "venues.edit"
    VENUES_BOOKING_MODE = "venues.booking_mode"

    CATALOG_EDIT = "catalog.edit"
    PRICING_EDIT = "pricing.edit"
    CONTENT_EDIT = "content.edit"
    FORMS_EDIT = "forms.edit"
    NOTIFICATIONS_EDIT = "notifications.edit"
    CONTACT_EDIT = "contact.edit"
    BRANDING_EDIT = "branding.edit"

    PAYMENTS_VIEW = "payments.view"
    PAYMENTS_REFUND = "payments.refund"
    DEPOSITS_RELEASE = "deposits.release"
    INVOICES_VIEW = "invoices.view"
    INVOICES_REISSUE = "invoices.reissue"

    USERS_VIEW = "users.view"
    USERS_MANAGE = "users.manage"
    ROLES_MANAGE = "roles.manage"

    REPORTS_VIEW = "reports.view"
    REPORTS_EXECUTIVE = "reports.executive"
    PRIORITY_RESERVE = "priority.reserve"
    AUDIT_VIEW = "audit.view"

    CONFIG_ESCALATION = "config.escalation"
    CONFIG_APPROVAL_WORKFLOWS = "config.approval_workflows"
    CONFIG_CANCELLATION = "config.cancellation"
    CONFIG_DEPOSIT = "config.deposit"
    CONFIG_TAX_INVOICE = "config.tax_invoice"
    CONFIG_INTEGRATIONS = "config.integrations"
    CONFIG_AI = "config.ai"
    CONFIG_FLAGS = "config.flags"
    SETTINGS_EDIT = "settings.edit"


class VenueStatus(StrEnum):
    ACTIVE = "active"
    HIDDEN = "hidden"
    MAINTENANCE = "maintenance"


class BookingMode(StrEnum):
    REQUEST = "request"
    INSTANT = "instant"


class MediaKind(StrEnum):
    PHOTO = "photo"
    VIDEO = "video"
    TOUR_360 = "360"
    FLOORPLAN = "floorplan"


class AddonUnit(StrEnum):
    PIECE = "piece"
    HOUR = "hour"
    EVENT = "event"


class BlockReason(StrEnum):
    MAINTENANCE = "maintenance"
    INSTITUTE = "institute"
    EXAM = "exam"
    HOLIDAY = "holiday"
    PRIORITY_RESERVATION = "priority_reservation"


class PricingRuleScope(StrEnum):
    GLOBAL = "global"
    VENUE = "venue"
    CATEGORY = "category"


class PricingRuleType(StrEnum):
    DISCOUNT = "discount"
    SURCHARGE = "surcharge"
    DEPOSIT = "deposit"
    CLEANING = "cleaning"
    TAX = "tax"


class DepositMode(StrEnum):
    FIXED = "fixed"
    PERCENT_OF_RENTAL = "percent_of_rental"
    PER_VENUE = "per_venue"


class DepositStatus(StrEnum):
    HELD = "held"
    RELEASED = "released"
    PARTIALLY_RELEASED = "partially_released"
    FORFEITED = "forfeited"


class TaxPriceEntryMode(StrEnum):
    EXCLUSIVE = "exclusive"
    INCLUSIVE = "inclusive"


class TaxRoundingMode(StrEnum):
    NEAREST_RUPEE_ON_TOTAL = "nearest_rupee_on_total"
    NEAREST_PAISE = "nearest_paise"
    HALF_UP_PAISE = "half_up_paise"


class BookingStatus(StrEnum):
    DRAFT = "draft"
    REQUESTED = "requested"
    UNDER_REVIEW = "under_review"
    NEEDS_CHANGES = "needs_changes"
    APPROVED = "approved"
    PAYMENT_PENDING = "payment_pending"
    CONFIRMED = "confirmed"
    COMPLETED = "completed"
    REJECTED = "rejected"
    EXPIRED = "expired"
    CANCELLED = "cancelled"


SLOT_BLOCKING_BOOKING_STATUSES: frozenset[BookingStatus] = frozenset(
    {
        BookingStatus.REQUESTED,
        BookingStatus.UNDER_REVIEW,
        BookingStatus.NEEDS_CHANGES,
        BookingStatus.APPROVED,
        BookingStatus.PAYMENT_PENDING,
        BookingStatus.CONFIRMED,
    }
)

TERMINAL_BOOKING_STATUSES: frozenset[BookingStatus] = frozenset(
    {
        BookingStatus.COMPLETED,
        BookingStatus.REJECTED,
        BookingStatus.EXPIRED,
        BookingStatus.CANCELLED,
    }
)


class ApprovalPolicyMode(StrEnum):
    ANY_ONE = "any_one"
    SEQUENTIAL = "sequential"
    ALL_REQUIRED = "all_required"


class ApprovalDecision(StrEnum):
    APPROVE = "approve"
    APPROVE_WITH_CONDITIONS = "approve_with_conditions"
    REQUEST_CHANGES = "request_changes"
    REJECT = "reject"
    FORWARD = "forward"


class EscalationMatchMode(StrEnum):
    ALL = "all"
    ANY = "any"


class EscalationOperator(StrEnum):
    EQ = "eq"
    NEQ = "neq"
    IN = "in"
    NOT_IN = "not_in"
    GT = "gt"
    GTE = "gte"
    LT = "lt"
    LTE = "lte"
    BETWEEN = "between"


class EscalationField(StrEnum):
    VENUE_ID = "venue_id"
    VENUE_TAG = "venue_tag"
    RENTER_TYPE = "renter_type"
    ATTENDEES = "attendees"
    DURATION_HOURS = "duration_hours"
    DURATION_DAYS = "duration_days"
    TOTAL_PAISE = "total_paise"
    ADDONS_TOTAL_PAISE = "addons_total_paise"
    DAYS_AHEAD = "days_ahead"
    IS_WEEKEND = "is_weekend"
    EVENT_TYPE = "event_type"


class BookingEventType(StrEnum):
    CREATED = "created"
    SUBMITTED = "submitted"
    OPENED_FOR_REVIEW = "opened_for_review"
    APPROVED = "approved"
    APPROVED_WITH_CONDITIONS = "approved_with_conditions"
    CHANGES_REQUESTED = "changes_requested"
    RESUBMITTED = "resubmitted"
    REJECTED = "rejected"
    FORWARDED = "forwarded"
    PAYMENT_INITIATED = "payment_initiated"
    PAYMENT_CAPTURED = "payment_captured"
    PAYMENT_FAILED = "payment_failed"
    CONFIRMED = "confirmed"
    COMPLETED = "completed"
    EXPIRED = "expired"
    CANCELLED = "cancelled"
    RESCHEDULED = "rescheduled"
    NOTE_ADDED = "note_added"
    CALL_LOGGED = "call_logged"
    CALLBACK_REQUESTED = "callback_requested"
    PRIORITY_AFFECTED = "priority_affected"
    DEPOSIT_RELEASED = "deposit_released"
    REFUND_ISSUED = "refund_issued"


class PaymentStatus(StrEnum):
    CREATED = "created"
    AUTHORIZED = "authorized"
    CAPTURED = "captured"
    FAILED = "failed"
    REFUNDED = "refunded"
    PARTIALLY_REFUNDED = "partially_refunded"


class PaymentMethod(StrEnum):
    UPI = "upi"
    CARD = "card"
    NETBANKING = "netbanking"
    WALLET = "wallet"
    MOCK = "mock"
    OTHER = "other"


class RefundStatus(StrEnum):
    PENDING = "pending"
    PROCESSED = "processed"
    FAILED = "failed"


class InvoiceKind(StrEnum):
    TAX_INVOICE = "tax_invoice"
    CREDIT_NOTE = "credit_note"


class PaperSize(StrEnum):
    A4 = "A4"
    LETTER = "Letter"


class NotificationEvent(StrEnum):
    BOOKING_REQUESTED = "booking_requested"
    REQUEST_RECEIVED_STAFF = "request_received_staff"
    NEEDS_CHANGES = "needs_changes"
    APPROVED_PAY_NOW = "approved_pay_now"
    REJECTED = "rejected"
    PAYMENT_RECEIVED = "payment_received"
    PAYMENT_FAILED = "payment_failed"
    HOLD_EXPIRING = "hold_expiring"
    REMINDER_24H = "reminder_24h"
    REMINDER_2H = "reminder_2h"
    POST_EVENT_REVIEW = "post_event_review"
    CANCELLED = "cancelled"
    REFUND_ISSUED = "refund_issued"
    DEPOSIT_RELEASED = "deposit_released"
    RESCHEDULED = "rescheduled"
    PRIORITY_RESERVATION_AFFECTED = "priority_reservation_affected"
    CALLBACK_REQUESTED = "callback_requested"
    REQUEST_WAITING_TOO_LONG = "request_waiting_too_long"
    INVOICE_READY = "invoice_ready"


class NotificationChannel(StrEnum):
    EMAIL = "email"
    SMS = "sms"
    PUSH = "push"
    IN_APP = "in_app"


class NotificationDeliveryStatus(StrEnum):
    QUEUED = "queued"
    SENT = "sent"
    DELIVERED = "delivered"
    FAILED = "failed"
    SKIPPED = "skipped"


class VersionedDocStatus(StrEnum):
    DRAFT = "draft"
    PUBLISHED = "published"
    ARCHIVED = "archived"


class FormKey(StrEnum):
    CUSTOMISER = "customiser"
    PROFILE = "profile"


class ReviewStatus(StrEnum):
    PENDING = "pending"
    PUBLISHED = "published"
    HIDDEN = "hidden"


class DocumentKind(StrEnum):
    ID_PROOF = "id_proof"
    ORG_LETTER = "org_letter"
    GST_CERTIFICATE = "gst_certificate"
    EVENT_PERMIT = "event_permit"
    OTHER = "other"


class DocumentStatus(StrEnum):
    PENDING = "pending"
    VERIFIED = "verified"
    REJECTED = "rejected"


class CallbackStatus(StrEnum):
    PENDING = "pending"
    SCHEDULED = "scheduled"
    COMPLETED = "completed"
    CANCELLED = "cancelled"


class Locale(StrEnum):
    EN = "en"


class ErrorCode(StrEnum):
    VALIDATION_ERROR = "VALIDATION_ERROR"
    UNAUTHENTICATED = "UNAUTHENTICATED"
    FORBIDDEN = "FORBIDDEN"
    NOT_FOUND = "NOT_FOUND"
    CONFLICT = "CONFLICT"
    SLOT_UNAVAILABLE = "SLOT_UNAVAILABLE"
    OUTSIDE_OPERATING_HOURS = "OUTSIDE_OPERATING_HOURS"
    OUTSIDE_BOOKING_WINDOW = "OUTSIDE_BOOKING_WINDOW"
    LEAD_TIME_TOO_SHORT = "LEAD_TIME_TOO_SHORT"
    BLACKOUT_DATE = "BLACKOUT_DATE"
    CAPACITY_EXCEEDED = "CAPACITY_EXCEEDED"
    DURATION_EXCEEDED = "DURATION_EXCEEDED"
    INVALID_TRANSITION = "INVALID_TRANSITION"
    VERSION_CONFLICT = "VERSION_CONFLICT"
    ALREADY_DECIDED = "ALREADY_DECIDED"
    APPROVAL_STEP_NOT_ALLOWED = "APPROVAL_STEP_NOT_ALLOWED"
    ADDON_STOCK = "ADDON_STOCK"
    PRICE_CHANGED = "PRICE_CHANGED"
    PAYMENT_FAILED = "PAYMENT_FAILED"
    PAYMENT_SIGNATURE_INVALID = "PAYMENT_SIGNATURE_INVALID"
    REFUND_NOT_ALLOWED = "REFUND_NOT_ALLOWED"
    RATE_LIMITED = "RATE_LIMITED"
    OTP_INVALID = "OTP_INVALID"
    OTP_EXPIRED = "OTP_EXPIRED"
    TWO_FACTOR_REQUIRED = "TWO_FACTOR_REQUIRED"
    ACCOUNT_BLOCKED = "ACCOUNT_BLOCKED"
    IDEMPOTENCY_CONFLICT = "IDEMPOTENCY_CONFLICT"
    UPLOAD_INVALID = "UPLOAD_INVALID"
    TEMPLATE_INVALID = "TEMPLATE_INVALID"
    CONFIG_INVALID = "CONFIG_INVALID"
    INTERNAL_ERROR = "INTERNAL_ERROR"
    SERVICE_UNAVAILABLE = "SERVICE_UNAVAILABLE"

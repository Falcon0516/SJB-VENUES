"""Canonical default notification templates (19 events x 4 channels), DLT IDs, and variable catalogue."""

from dataclasses import dataclass

from app.core.enums import NotificationChannel, NotificationEvent

NOTIFICATION_VARIABLES_CATALOGUE: list[dict[str, str]] = [
    {"name": "renter_name", "description": "Renter's full name or organisation contact"},
    {"name": "venue", "description": "Venue display name"},
    {"name": "date", "description": "Event date and time window in IST"},
    {"name": "amount", "description": "Formatted INR amount (e.g. ₹48,808)"},
    {"name": "deadline", "description": "Payment or hold expiry deadline in IST"},
    {"name": "booking_ref", "description": "Booking reference (e.g. VH-2026-0001)"},
    {"name": "pay_link", "description": "Direct link to complete payment"},
    {"name": "reason", "description": "Approval/rejection/cancellation/deduction reason"},
    {"name": "invoice_number", "description": "Issued tax invoice or credit note number"},
    {"name": "invoice_url", "description": "Link to download the PDF invoice"},
    {"name": "refund_amount", "description": "Formatted INR refund amount"},
    {"name": "deposit_amount", "description": "Formatted INR deposit amount"},
    {"name": "deductions_summary", "description": "Summary of any deposit deductions"},
    {"name": "conditions", "description": "Approval conditions requiring acknowledgement"},
    {"name": "callback_slot", "description": "Requested callback time slot"},
    {"name": "meeting_link", "description": "Video/campus meeting link if scheduled"},
    {"name": "hours_waiting", "description": "Hours a request has awaited staff action"},
    {"name": "action_url", "description": "Primary call-to-action URL"},
]

URGENT_NOTIFICATION_EVENTS: frozenset[str] = frozenset(
    {
        NotificationEvent.APPROVED_PAY_NOW.value,
        NotificationEvent.PAYMENT_RECEIVED.value,
        NotificationEvent.PAYMENT_FAILED.value,
        NotificationEvent.HOLD_EXPIRING.value,
        NotificationEvent.REMINDER_2H.value,
        NotificationEvent.CANCELLED.value,
        NotificationEvent.REFUND_ISSUED.value,
        NotificationEvent.PRIORITY_RESERVATION_AFFECTED.value,
        NotificationEvent.INVOICE_READY.value,
    }
)

STAFF_NOTIFICATION_EVENTS: frozenset[str] = frozenset(
    {
        NotificationEvent.REQUEST_RECEIVED_STAFF.value,
        NotificationEvent.REQUEST_WAITING_TOO_LONG.value,
        NotificationEvent.CALLBACK_REQUESTED.value,
    }
)


@dataclass(frozen=True, slots=True)
class DefaultTemplateSpec:
    event: NotificationEvent
    channel: NotificationChannel
    subject: str | None
    body_template: str
    variables: tuple[str, ...]
    dlt_template_id: str | None = None


_EVENT_SPECS: dict[NotificationEvent, dict[str, object]] = {
    NotificationEvent.BOOKING_REQUESTED: {
        "vars": ("renter_name", "venue", "date", "booking_ref", "amount"),
        "subject": "Booking request received for {{ venue }} ({{ booking_ref }})",
        "email": (
            "Dear {{ renter_name }},\n\n"
            "Your booking request ({{ booking_ref }}) for {{ venue }} on {{ date }} "
            "(estimated total {{ amount }}) has been sent to the college administration office.\n\n"
            "We will notify you as soon as the review is complete. No payment is required until approval."
        ),
        "sms": (
            "SJB Venue Hub: Request {{ booking_ref }} for {{ venue }} on {{ date }} "
            "has been received. We will notify you once reviewed."
        ),
        "push_title": "Request sent for {{ venue }}",
        "push_body": "Your request {{ booking_ref }} for {{ date }} is with the administration office.",
        "dlt": "1107160000000000001",
    },
    NotificationEvent.REQUEST_RECEIVED_STAFF: {
        "vars": ("renter_name", "venue", "date", "booking_ref", "amount", "action_url"),
        "subject": "New venue request {{ booking_ref }}: {{ venue }}",
        "email": (
            "A new booking request ({{ booking_ref }}) has been submitted by {{ renter_name }} "
            "for {{ venue }} on {{ date }} (total {{ amount }}).\n\n"
            "Please review the request in the Staff Console."
        ),
        "sms": (
            "SJB Venue Desk: New request {{ booking_ref }} for {{ venue }} on {{ date }} "
            "from {{ renter_name }} awaits review."
        ),
        "push_title": "New request: {{ venue }}",
        "push_body": "{{ booking_ref }} by {{ renter_name }} for {{ date }} awaits review.",
        "dlt": "1107160000000000002",
    },
    NotificationEvent.NEEDS_CHANGES: {
        "vars": ("renter_name", "venue", "date", "booking_ref", "reason", "action_url"),
        "subject": "Changes requested on your booking {{ booking_ref }}",
        "email": (
            "Dear {{ renter_name }},\n\n"
            "The administration office has requested an update to your request {{ booking_ref }} "
            "for {{ venue }} on {{ date }}.\n\n"
            "Reviewer note: {{ reason }}\n\n"
            "Please update your booking details and resubmit."
        ),
        "sms": (
            "SJB Venue Hub: Update needed on request {{ booking_ref }} for {{ venue }}. "
            "Note: {{ reason }}. Please edit and resubmit."
        ),
        "push_title": "Update needed on {{ booking_ref }}",
        "push_body": "{{ venue }}: {{ reason }}",
        "dlt": "1107160000000000003",
    },
    NotificationEvent.APPROVED_PAY_NOW: {
        "vars": ("renter_name", "venue", "date", "booking_ref", "amount", "deadline", "pay_link", "conditions"),
        "subject": "Approved — complete payment for {{ venue }} ({{ booking_ref }})",
        "email": (
            "Dear {{ renter_name }},\n\n"
            "Your booking request {{ booking_ref }} for {{ venue }} on {{ date }} has been approved.\n\n"
            "Please complete payment of {{ amount }} before {{ deadline }} to confirm your slot."
            "{% if conditions %}\n\nConditions noted: {{ conditions }}{% endif %}"
        ),
        "sms": (
            "SJB Venue Hub: Request {{ booking_ref }} for {{ venue }} approved. "
            "Pay {{ amount }} by {{ deadline }} to confirm: {{ pay_link }}"
        ),
        "push_title": "Approved: {{ venue }}",
        "push_body": "Pay {{ amount }} by {{ deadline }} to confirm {{ booking_ref }}.",
        "dlt": "1107160000000000004",
    },
    NotificationEvent.REJECTED: {
        "vars": ("renter_name", "venue", "date", "booking_ref", "reason"),
        "subject": "Booking request {{ booking_ref }} was not approved",
        "email": (
            "Dear {{ renter_name }},\n\n"
            "Thank you for your interest in {{ venue }} for {{ date }}.\n\n"
            "Unfortunately, request {{ booking_ref }} could not be approved. Reason: {{ reason }}.\n\n"
            "You may explore alternative dates or venues in the SJB Venue Hub app."
        ),
        "sms": (
            "SJB Venue Hub: Request {{ booking_ref }} for {{ venue }} on {{ date }} "
            "was declined. Reason: {{ reason }}."
        ),
        "push_title": "Request {{ booking_ref }} declined",
        "push_body": "{{ venue }} on {{ date }} could not be approved: {{ reason }}",
        "dlt": "1107160000000000005",
    },
    NotificationEvent.PAYMENT_RECEIVED: {
        "vars": ("renter_name", "venue", "date", "booking_ref", "amount", "action_url"),
        "subject": "Booking confirmed — payment received for {{ booking_ref }}",
        "email": (
            "Dear {{ renter_name }},\n\n"
            "We have received your payment of {{ amount }}. Your booking {{ booking_ref }} "
            "for {{ venue }} on {{ date }} is now confirmed.\n\n"
            "Your entry QR pass and GST tax invoice are available in your booking details."
        ),
        "sms": (
            "SJB Venue Hub: Payment of {{ amount }} received. Booking {{ booking_ref }} "
            "for {{ venue }} on {{ date }} is confirmed."
        ),
        "push_title": "Booking confirmed: {{ venue }}",
        "push_body": "Payment of {{ amount }} received for {{ booking_ref }}. Your pass is ready.",
        "dlt": "1107160000000000006",
    },
    NotificationEvent.PAYMENT_FAILED: {
        "vars": ("renter_name", "venue", "booking_ref", "amount", "deadline", "pay_link", "reason"),
        "subject": "Payment unsuccessful for {{ booking_ref }} — please try again",
        "email": (
            "Dear {{ renter_name }},\n\n"
            "Your recent payment attempt of {{ amount }} for {{ venue }} ({{ booking_ref }}) "
            "did not complete ({{ reason }}).\n\n"
            "Your slot remains held until {{ deadline }}. Please try again using the link below."
        ),
        "sms": (
            "SJB Venue Hub: Payment for {{ booking_ref }} ({{ amount }}) failed. "
            "Try again before {{ deadline }}: {{ pay_link }}"
        ),
        "push_title": "Payment unsuccessful",
        "push_body": "Please retry {{ amount }} for {{ booking_ref }} before {{ deadline }}.",
        "dlt": "1107160000000000007",
    },
    NotificationEvent.HOLD_EXPIRING: {
        "vars": ("renter_name", "venue", "booking_ref", "amount", "deadline", "pay_link"),
        "subject": "Payment reminder: {{ booking_ref }} hold expires at {{ deadline }}",
        "email": (
            "Dear {{ renter_name }},\n\n"
            "Your payment hold for {{ venue }} ({{ booking_ref }}) is due by {{ deadline }}.\n\n"
            "Please complete payment of {{ amount }} before the deadline so your reservation is not released."
        ),
        "sms": (
            "SJB Venue Hub: Hold for {{ booking_ref }} ({{ venue }}) expires at {{ deadline }}. "
            "Pay {{ amount }} now: {{ pay_link }}"
        ),
        "push_title": "Hold expiring soon: {{ booking_ref }}",
        "push_body": "Complete {{ amount }} payment by {{ deadline }} to keep {{ venue }}.",
        "dlt": "1107160000000000008",
    },
    NotificationEvent.REMINDER_24H: {
        "vars": ("renter_name", "venue", "date", "booking_ref", "action_url"),
        "subject": "Tomorrow at SJBIT: {{ venue }} ({{ booking_ref }})",
        "email": (
            "Dear {{ renter_name }},\n\n"
            "This is a gentle reminder of your confirmed booking {{ booking_ref }} "
            "at {{ venue }} on {{ date }}.\n\n"
            "Please keep your booking QR pass ready at campus security."
        ),
        "sms": (
            "SJB Venue Hub Reminder: Your booking {{ booking_ref }} at {{ venue }} "
            "starts on {{ date }}. Keep your QR pass ready."
        ),
        "push_title": "Event tomorrow: {{ venue }}",
        "push_body": "Reminder for {{ booking_ref }} at {{ date }}.",
        "dlt": "1107160000000000009",
    },
    NotificationEvent.REMINDER_2H: {
        "vars": ("renter_name", "venue", "date", "booking_ref", "action_url"),
        "subject": "Starting in 2 hours: {{ venue }} ({{ booking_ref }})",
        "email": (
            "Dear {{ renter_name }},\n\n"
            "Your event at {{ venue }} ({{ booking_ref }}) begins in approximately 2 hours ({{ date }}).\n\n"
            "Our campus venue coordinator will be available at the hall entrance."
        ),
        "sms": (
            "SJB Venue Hub: Your booking {{ booking_ref }} at {{ venue }} begins in 2 hours ({{ date }})."
        ),
        "push_title": "Starts in 2 hours: {{ venue }}",
        "push_body": "{{ booking_ref }} at {{ venue }} starts soon ({{ date }}).",
        "dlt": "1107160000000000010",
    },
    NotificationEvent.POST_EVENT_REVIEW: {
        "vars": ("renter_name", "venue", "date", "booking_ref", "action_url"),
        "subject": "How was your event at {{ venue }}?",
        "email": (
            "Dear {{ renter_name }},\n\n"
            "Thank you for hosting your event at {{ venue }} ({{ booking_ref }}) on {{ date }}.\n\n"
            "We would appreciate a brief rating and review to help us maintain campus venue standards."
        ),
        "sms": (
            "SJB Venue Hub: Thank you for using {{ venue }} ({{ booking_ref }}). "
            "Share a quick review in the app."
        ),
        "push_title": "Share feedback on {{ venue }}",
        "push_body": "How did {{ booking_ref }} go? Leave a quick review.",
        "dlt": "1107160000000000011",
    },
    NotificationEvent.CANCELLED: {
        "vars": ("renter_name", "venue", "date", "booking_ref", "reason", "refund_amount"),
        "subject": "Booking {{ booking_ref }} cancelled",
        "email": (
            "Dear {{ renter_name }},\n\n"
            "Your booking {{ booking_ref }} for {{ venue }} on {{ date }} has been cancelled.\n\n"
            "Reason: {{ reason }}."
            "{% if refund_amount %}\nApplicable refund ({{ refund_amount }}) has been initiated to your original payment method.{% endif %}"
        ),
        "sms": (
            "SJB Venue Hub: Booking {{ booking_ref }} for {{ venue }} has been cancelled. "
            "Reason: {{ reason }}."
        ),
        "push_title": "Booking cancelled: {{ booking_ref }}",
        "push_body": "{{ venue }} on {{ date }} has been cancelled.",
        "dlt": "1107160000000000012",
    },
    NotificationEvent.REFUND_ISSUED: {
        "vars": ("renter_name", "venue", "booking_ref", "refund_amount", "reason", "invoice_number"),
        "subject": "Refund initiated for {{ booking_ref }} ({{ refund_amount }})",
        "email": (
            "Dear {{ renter_name }},\n\n"
            "A refund of {{ refund_amount }} for booking {{ booking_ref }} ({{ venue }}) "
            "has been processed.\n\n"
            "Reason: {{ reason }}."
            "{% if invoice_number %}\nCredit note {{ invoice_number }} has been generated for your records.{% endif %}"
        ),
        "sms": (
            "SJB Venue Hub: Refund of {{ refund_amount }} issued for {{ booking_ref }}. "
            "It will reflect in 5-7 working days."
        ),
        "push_title": "Refund issued: {{ refund_amount }}",
        "push_body": "Refund for {{ booking_ref }} has been initiated.",
        "dlt": "1107160000000000013",
    },
    NotificationEvent.DEPOSIT_RELEASED: {
        "vars": ("renter_name", "venue", "booking_ref", "deposit_amount", "refund_amount", "deductions_summary"),
        "subject": "Security deposit settled for {{ booking_ref }}",
        "email": (
            "Dear {{ renter_name }},\n\n"
            "Your refundable security deposit ({{ deposit_amount }}) for {{ venue }} ({{ booking_ref }}) "
            "has been settled. Released amount: {{ refund_amount }}.\n\n"
            "{% if deductions_summary %}Deductions noted: {{ deductions_summary }}.{% endif %}"
        ),
        "sms": (
            "SJB Venue Hub: Security deposit for {{ booking_ref }} settled. "
            "Released amount: {{ refund_amount }}."
        ),
        "push_title": "Security deposit settled",
        "push_body": "{{ refund_amount }} released for booking {{ booking_ref }}.",
        "dlt": "1107160000000000014",
    },
    NotificationEvent.RESCHEDULED: {
        "vars": ("renter_name", "venue", "date", "booking_ref", "action_url"),
        "subject": "Schedule updated for {{ booking_ref }} ({{ venue }})",
        "email": (
            "Dear {{ renter_name }},\n\n"
            "Your booking {{ booking_ref }} at {{ venue }} has been rescheduled to {{ date }}.\n\n"
            "Updated details and your pass are available in the app."
        ),
        "sms": (
            "SJB Venue Hub: Booking {{ booking_ref }} for {{ venue }} rescheduled to {{ date }}."
        ),
        "push_title": "Booking rescheduled: {{ booking_ref }}",
        "push_body": "New schedule for {{ venue }}: {{ date }}.",
        "dlt": "1107160000000000015",
    },
    NotificationEvent.PRIORITY_RESERVATION_AFFECTED: {
        "vars": ("renter_name", "venue", "date", "booking_ref", "reason", "action_url"),
        "subject": "Important notice regarding {{ booking_ref }} at {{ venue }}",
        "email": (
            "Dear {{ renter_name }},\n\n"
            "An institutional priority reservation at SJB Institute of Technology affects your booking "
            "{{ booking_ref }} for {{ venue }} on {{ date }}.\n\n"
            "Details: {{ reason }}\n\n"
            "Please review your reschedule or full-refund options in your booking details."
        ),
        "sms": (
            "SJB Venue Hub Urgent: Institute priority event affects {{ booking_ref }} ({{ venue }}). "
            "Check app for reschedule or full refund options."
        ),
        "push_title": "Action needed: {{ booking_ref }}",
        "push_body": "Institute priority reservation affects {{ venue }} on {{ date }}.",
        "dlt": "1107160000000000016",
    },
    NotificationEvent.CALLBACK_REQUESTED: {
        "vars": ("renter_name", "venue", "booking_ref", "callback_slot", "meeting_link"),
        "subject": "Callback request logged ({{ callback_slot }})",
        "email": (
            "A callback or desk meeting has been requested by {{ renter_name }} "
            "(preferred slot: {{ callback_slot }}){% if booking_ref %} for booking {{ booking_ref }}{% endif %}.\n\n"
            "{% if meeting_link %}Meeting link: {{ meeting_link }}{% endif %}"
        ),
        "sms": (
            "SJB Venue Desk: Callback request from {{ renter_name }} for {{ callback_slot }} has been logged."
        ),
        "push_title": "Callback requested",
        "push_body": "{{ renter_name }} requested a call at {{ callback_slot }}.",
        "dlt": "1107160000000000017",
    },
    NotificationEvent.REQUEST_WAITING_TOO_LONG: {
        "vars": ("renter_name", "venue", "date", "booking_ref", "hours_waiting", "action_url"),
        "subject": "SLA alert: request {{ booking_ref }} waiting {{ hours_waiting }}h",
        "email": (
            "Booking request {{ booking_ref }} for {{ venue }} on {{ date }} (submitted by {{ renter_name }}) "
            "has been awaiting review for {{ hours_waiting }} hours.\n\n"
            "Please open the Staff Console to record a decision."
        ),
        "sms": (
            "SJB Venue Desk SLA: Request {{ booking_ref }} ({{ venue }}) has awaited review "
            "for {{ hours_waiting }}h."
        ),
        "push_title": "SLA reminder: {{ booking_ref }}",
        "push_body": "{{ venue }} request waiting {{ hours_waiting }}h for review.",
        "dlt": "1107160000000000018",
    },
    NotificationEvent.INVOICE_READY: {
        "vars": ("renter_name", "venue", "booking_ref", "invoice_number", "amount", "invoice_url"),
        "subject": "Tax invoice {{ invoice_number }} ready for {{ booking_ref }}",
        "email": (
            "Dear {{ renter_name }},\n\n"
            "Your GST tax invoice {{ invoice_number }} for {{ venue }} ({{ booking_ref }}, total {{ amount }}) "
            "is ready and attached to this email.\n\n"
            "You can also download it anytime from your booking details."
        ),
        "sms": (
            "SJB Venue Hub: Tax invoice {{ invoice_number }} ({{ amount }}) for {{ booking_ref }} "
            "is ready in your account."
        ),
        "push_title": "Invoice {{ invoice_number }} ready",
        "push_body": "Your GST tax invoice for {{ booking_ref }} is ready to download.",
        "dlt": "1107160000000000019",
    },
}


def build_default_notification_templates() -> list[DefaultTemplateSpec]:
    specs: list[DefaultTemplateSpec] = []
    for event in NotificationEvent:
        cfg = _EVENT_SPECS[event]
        variables = cfg["vars"]
        assert isinstance(variables, tuple)
        dlt_id = str(cfg["dlt"])
        specs.append(
            DefaultTemplateSpec(
                event=event,
                channel=NotificationChannel.EMAIL,
                subject=str(cfg["subject"]),
                body_template=str(cfg["email"]),
                variables=variables,
                dlt_template_id=None,
            )
        )
        specs.append(
            DefaultTemplateSpec(
                event=event,
                channel=NotificationChannel.SMS,
                subject=None,
                body_template=str(cfg["sms"]),
                variables=variables,
                dlt_template_id=dlt_id,
            )
        )
        specs.append(
            DefaultTemplateSpec(
                event=event,
                channel=NotificationChannel.PUSH,
                subject=str(cfg["push_title"]),
                body_template=str(cfg["push_body"]),
                variables=variables,
                dlt_template_id=None,
            )
        )
        specs.append(
            DefaultTemplateSpec(
                event=event,
                channel=NotificationChannel.IN_APP,
                subject=str(cfg["push_title"]),
                body_template=str(cfg["push_body"]),
                variables=variables,
                dlt_template_id=None,
            )
        )
    return specs


DEFAULT_NOTIFICATION_TEMPLATES: list[DefaultTemplateSpec] = build_default_notification_templates()

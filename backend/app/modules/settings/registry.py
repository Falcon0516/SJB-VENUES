"""Typed settings key registry with defaults, permissions, and validation."""

import re
import uuid
from dataclasses import dataclass
from typing import Annotated, Any, cast

from fastapi import status
from fastapi.encoders import jsonable_encoder
from pydantic import Field, TypeAdapter, ValidationError

from app.core.enums import ErrorCode, NotificationEvent, PermissionCode
from app.core.errors import AppError
from app.modules.settings.schemas import (
    AIWeightsConfig,
    BrandingConfig,
    CancellationConfig,
    CancellationTier,
    ChannelToggle,
    ContactAdminConfig,
    DepositPolicyConfig,
    InvoiceNumberingConfig,
    OperatingHoursConfig,
    TaxConfig,
    TaxLineConfig,
)

FLAG_KEY_PATTERN = re.compile(r"^flags\.[a-z][a-z0-9_]{1,60}$")

_SMS_ENABLED_EVENTS: set[NotificationEvent] = {
    NotificationEvent.APPROVED_PAY_NOW,
    NotificationEvent.PAYMENT_RECEIVED,
    NotificationEvent.PAYMENT_FAILED,
    NotificationEvent.HOLD_EXPIRING,
    NotificationEvent.REMINDER_24H,
    NotificationEvent.REMINDER_2H,
}


def default_notification_channels() -> dict[str, dict[str, bool]]:
    return {
        ev.value: ChannelToggle(
            email=True,
            push=True,
            in_app=True,
            sms=ev in _SMS_ENABLED_EVENTS,
        ).model_dump()
        for ev in NotificationEvent
    }


@dataclass(frozen=True, slots=True)
class SettingSpec:
    key: str
    adapter: TypeAdapter[Any]
    default: Any
    write_permission: str
    is_public: bool
    description: str


_INT_1_365: TypeAdapter[int] = TypeAdapter(cast(Any, Annotated[int, Field(strict=True, ge=1, le=365)]))
_INT_0_720: TypeAdapter[int] = TypeAdapter(cast(Any, Annotated[int, Field(strict=True, ge=0, le=720)]))
_INT_1_720: TypeAdapter[int] = TypeAdapter(cast(Any, Annotated[int, Field(strict=True, ge=1, le=720)]))
_INT_5_120: TypeAdapter[int] = TypeAdapter(cast(Any, Annotated[int, Field(strict=True, ge=5, le=120)]))
_INT_1_336: TypeAdapter[int] = TypeAdapter(cast(Any, Annotated[int, Field(strict=True, ge=1, le=336)]))
_INT_0_240: TypeAdapter[int] = TypeAdapter(cast(Any, Annotated[int, Field(strict=True, ge=0, le=240)]))
_INT_GE_0: TypeAdapter[int] = TypeAdapter(cast(Any, Annotated[int, Field(strict=True, ge=0)]))
_BOOL: TypeAdapter[bool] = TypeAdapter(cast(Any, Annotated[bool, Field(strict=True)]))
_STR: TypeAdapter[str] = TypeAdapter(cast(Any, Annotated[str, Field(strict=True, max_length=32)]))
_STR_LIST: TypeAdapter[list[str]] = TypeAdapter(
    cast(Any, Annotated[list[str], Field(max_length=20)])
)
_DEPT_HOD_MAP: TypeAdapter[dict[str, dict[str, str]]] = TypeAdapter(
    cast(Any, dict[str, dict[str, str]])
)
_UUID_OR_NONE: TypeAdapter[uuid.UUID | None] = TypeAdapter(cast(Any, uuid.UUID | None))
_CHANNELS_MAP: TypeAdapter[dict[NotificationEvent, ChannelToggle]] = TypeAdapter(
    cast(Any, dict[NotificationEvent, ChannelToggle])
)


SETTINGS_REGISTRY: dict[str, SettingSpec] = {
    "booking.advance_window_days": SettingSpec(
        key="booking.advance_window_days",
        adapter=_INT_1_365,
        default=30,
        write_permission=PermissionCode.SETTINGS_EDIT.value,
        is_public=True,
        description="Maximum number of days in advance a venue can be booked.",
    ),
    "booking.min_lead_hours": SettingSpec(
        key="booking.min_lead_hours",
        adapter=_INT_0_720,
        default=24,
        write_permission=PermissionCode.SETTINGS_EDIT.value,
        is_public=True,
        description="Minimum lead time in hours before event start.",
    ),
    "booking.max_duration_hours": SettingSpec(
        key="booking.max_duration_hours",
        adapter=_INT_1_720,
        default=72,
        write_permission=PermissionCode.SETTINGS_EDIT.value,
        is_public=True,
        description="Maximum booking duration in hours.",
    ),
    "booking.hold_minutes": SettingSpec(
        key="booking.hold_minutes",
        adapter=_INT_5_120,
        default=15,
        write_permission=PermissionCode.SETTINGS_EDIT.value,
        is_public=True,
        description="Instant-booking payment hold duration in minutes.",
    ),
    "booking.payment_deadline_hours": SettingSpec(
        key="booking.payment_deadline_hours",
        adapter=_INT_1_336,
        default=24,
        write_permission=PermissionCode.SETTINGS_EDIT.value,
        is_public=True,
        description="Default hours to complete payment after request approval.",
    ),
    "booking.default_buffer_minutes": SettingSpec(
        key="booking.default_buffer_minutes",
        adapter=_INT_0_240,
        default=30,
        write_permission=PermissionCode.SETTINGS_EDIT.value,
        is_public=True,
        description="Default setup/cleanup buffer minutes before and after events.",
    ),
    "booking.operating_hours_default": SettingSpec(
        key="booking.operating_hours_default",
        adapter=TypeAdapter(OperatingHoursConfig),
        default=OperatingHoursConfig().model_dump(),
        write_permission=PermissionCode.SETTINGS_EDIT.value,
        is_public=True,
        description="Default campus operating hours per day of week.",
    ),
    "booking.default_approval_policy_id": SettingSpec(
        key="booking.default_approval_policy_id",
        adapter=_UUID_OR_NONE,
        default=None,
        write_permission=PermissionCode.CONFIG_APPROVAL_WORKFLOWS.value,
        is_public=False,
        description="Default approval policy UUID assigned to request-mode venues.",
    ),
    "cancellation.tiers": SettingSpec(
        key="cancellation.tiers",
        adapter=TypeAdapter(CancellationConfig),
        default=CancellationConfig(
            tiers=[
                CancellationTier(min_hours_before=168, refund_percent=100),
                CancellationTier(min_hours_before=48, refund_percent=50),
                CancellationTier(min_hours_before=0, refund_percent=0),
            ]
        ).model_dump(),
        write_permission=PermissionCode.CONFIG_CANCELLATION.value,
        is_public=True,
        description="Global cancellation refund tiers and rescheduling policy.",
    ),
    "deposit.policy": SettingSpec(
        key="deposit.policy",
        adapter=TypeAdapter(DepositPolicyConfig),
        default=DepositPolicyConfig().model_dump(mode="json"),
        write_permission=PermissionCode.CONFIG_DEPOSIT.value,
        is_public=True,
        description="Refundable security deposit calculation and release policy.",
    ),
    "tax.config": SettingSpec(
        key="tax.config",
        adapter=TypeAdapter(TaxConfig),
        default=TaxConfig(
            lines=[
                TaxLineConfig(key="rental", label="Venue rental", sac="997212", rate_percent=18),
                TaxLineConfig(
                    key="addons",
                    label="Add-ons and equipment",
                    sac="997319",
                    rate_percent=18,
                ),
                TaxLineConfig(
                    key="cleaning", label="Cleaning charges", sac="998533", rate_percent=18
                ),
            ]
        ).model_dump(mode="json"),
        write_permission=PermissionCode.CONFIG_TAX_INVOICE.value,
        is_public=True,
        description="GST tax configuration, SAC codes, and rounding rules.",
    ),
    "invoice.numbering": SettingSpec(
        key="invoice.numbering",
        adapter=TypeAdapter(InvoiceNumberingConfig),
        default=InvoiceNumberingConfig().model_dump(),
        write_permission=PermissionCode.CONFIG_TAX_INVOICE.value,
        is_public=False,
        description="Tax invoice numbering format and financial year start month.",
    ),
    "contact.admin": SettingSpec(
        key="contact.admin",
        adapter=TypeAdapter(ContactAdminConfig),
        default=ContactAdminConfig().model_dump(),
        write_permission=PermissionCode.CONTACT_EDIT.value,
        is_public=True,
        description="Admin office contact channels, callback hours, and meeting slots.",
    ),
    "branding": SettingSpec(
        key="branding",
        adapter=TypeAdapter(BrandingConfig),
        default=BrandingConfig().model_dump(),
        write_permission=PermissionCode.BRANDING_EDIT.value,
        is_public=True,
        description="Institution name, address, logo, and curated accent colour.",
    ),
    "ai.enabled": SettingSpec(
        key="ai.enabled",
        adapter=_BOOL,
        default=True,
        write_permission=PermissionCode.CONFIG_AI.value,
        is_public=True,
        description="Enable AI customiser natural-language parsing and recommendations.",
    ),
    "ai.weights": SettingSpec(
        key="ai.weights",
        adapter=TypeAdapter(AIWeightsConfig),
        default=AIWeightsConfig().model_dump(),
        write_permission=PermissionCode.CONFIG_AI.value,
        is_public=False,
        description="Deterministic venue scoring weights (must sum to 1.0).",
    ),
    "ai.monthly_budget_paise": SettingSpec(
        key="ai.monthly_budget_paise",
        adapter=_INT_GE_0,
        default=500_000,
        write_permission=PermissionCode.CONFIG_AI.value,
        is_public=False,
        description="Monthly LLM spend cap in integer paise.",
    ),
    "notifications.channels_per_event": SettingSpec(
        key="notifications.channels_per_event",
        adapter=_CHANNELS_MAP,
        default=default_notification_channels(),
        write_permission=PermissionCode.NOTIFICATIONS_EDIT.value,
        is_public=False,
        description="Enabled delivery channels (email/sms/push/in_app) per notification event.",
    ),
    "notifications.principal_phone": SettingSpec(
        key="notifications.principal_phone",
        adapter=_STR,
        default="",
        write_permission=PermissionCode.SETTINGS_EDIT.value,
        is_public=False,
        description="Principal mobile phone number (E.164 or 10-digit Indian) for escalation SMS.",
    ),
    "notifications.admin_office_phone": SettingSpec(
        key="notifications.admin_office_phone",
        adapter=_STR,
        default="",
        write_permission=PermissionCode.SETTINGS_EDIT.value,
        is_public=False,
        description="Admin office mobile phone number (E.164 or 10-digit Indian) for escalation SMS.",
    ),
    "notifications.principal_phones": SettingSpec(
        key="notifications.principal_phones",
        adapter=_STR_LIST,
        default=[],
        write_permission=PermissionCode.SETTINGS_EDIT.value,
        is_public=False,
        description="List of Principal mobile phone numbers (E.164) for SMS notifications.",
    ),
    "notifications.management_phones": SettingSpec(
        key="notifications.management_phones",
        adapter=_STR_LIST,
        default=[],
        write_permission=PermissionCode.SETTINGS_EDIT.value,
        is_public=False,
        description="List of College Management mobile phone numbers (E.164) for SMS notifications.",
    ),
    "notifications.department_hods": SettingSpec(
        key="notifications.department_hods",
        adapter=_DEPT_HOD_MAP,
        default={},
        write_permission=PermissionCode.NOTIFICATIONS_EDIT.value,
        is_public=False,
        description="Department HOD contact directory keyed by department code (CSE, ISE, DEPT_SEMINAR, etc.).",
    ),
    "flags.ai_customiser_enabled": SettingSpec(
        key="flags.ai_customiser_enabled",
        adapter=_BOOL,
        default=True,
        write_permission=PermissionCode.CONFIG_FLAGS.value,
        is_public=True,
        description="Feature flag: show AI customiser entry point.",
    ),
    "flags.instant_booking_enabled": SettingSpec(
        key="flags.instant_booking_enabled",
        adapter=_BOOL,
        default=True,
        write_permission=PermissionCode.CONFIG_FLAGS.value,
        is_public=True,
        description="Feature flag: allow instant-mode venues.",
    ),
    "flags.reviews_enabled": SettingSpec(
        key="flags.reviews_enabled",
        adapter=_BOOL,
        default=True,
        write_permission=PermissionCode.CONFIG_FLAGS.value,
        is_public=True,
        description="Feature flag: enable post-event renter reviews.",
    ),
    "flags.reschedule_enabled": SettingSpec(
        key="flags.reschedule_enabled",
        adapter=_BOOL,
        default=True,
        write_permission=PermissionCode.CONFIG_FLAGS.value,
        is_public=True,
        description="Feature flag: enable self-service rescheduling.",
    ),
    "flags.callback_requests_enabled": SettingSpec(
        key="flags.callback_requests_enabled",
        adapter=_BOOL,
        default=True,
        write_permission=PermissionCode.CONFIG_FLAGS.value,
        is_public=True,
        description="Feature flag: enable renter callback and meeting requests.",
    ),
    "flags.maintenance_mode": SettingSpec(
        key="flags.maintenance_mode",
        adapter=_BOOL,
        default=False,
        write_permission=PermissionCode.CONFIG_FLAGS.value,
        is_public=True,
        description="Feature flag: display maintenance banner and pause new bookings.",
    ),
}


def resolve_spec(key: str) -> SettingSpec:
    spec = SETTINGS_REGISTRY.get(key)
    if spec is not None:
        return spec
    if FLAG_KEY_PATTERN.match(key):
        return SettingSpec(
            key=key,
            adapter=_BOOL,
            default=False,
            write_permission=PermissionCode.CONFIG_FLAGS.value,
            is_public=True,
            description="Dynamic boolean feature flag.",
        )
    raise AppError(
        ErrorCode.CONFIG_INVALID,
        f"Unknown configuration key: '{key}'.",
        details={"key": key},
        status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
    )


def validate_setting_value(key: str, raw_value: Any) -> Any:
    spec = resolve_spec(key)
    try:
        validated = spec.adapter.validate_python(raw_value)
    except ValidationError as exc:
        safe_errors = jsonable_encoder(
            exc.errors(include_url=False),
            custom_encoder={Exception: lambda e: str(e)},
        )
        raise AppError(
            ErrorCode.CONFIG_INVALID,
            f"Invalid value for setting '{key}'.",
            details={"key": key, "errors": safe_errors},
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
        ) from exc
    return spec.adapter.dump_python(validated, mode="json")

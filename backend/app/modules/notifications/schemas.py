"""Pydantic v2 schemas for notification templates, logs, preferences, and devices."""

import uuid
from datetime import datetime
from typing import Any, Literal

from pydantic import BaseModel, ConfigDict, EmailStr, Field

from app.core.enums import NotificationChannel, NotificationDeliveryStatus, NotificationEvent


class NotificationLogRead(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    user_id: uuid.UUID | None
    booking_id: uuid.UUID | None
    booking_reference: str | None = None
    event: str
    channel: str
    recipient: str
    subject: str | None
    body: str
    status: str
    provider_message_id: str | None
    error_message: str | None
    read_at: datetime | None
    sent_at: datetime | None
    created_at: datetime


class NotificationUnreadCountResponse(BaseModel):
    unread_count: int


class NotificationPreferencesPayload(BaseModel):
    quiet_hours_enabled: bool = True
    quiet_start_hour: int = Field(default=22, ge=0, le=23)
    quiet_end_hour: int = Field(default=7, ge=0, le=23)
    muted_events: list[str] = Field(default_factory=list, max_length=20)
    muted_channels: list[NotificationChannel] = Field(default_factory=list, max_length=4)


class DeviceRegisterRequest(BaseModel):
    token: str = Field(min_length=8, max_length=512)
    platform: Literal["android", "ios", "web"]
    device_name: str | None = Field(default=None, max_length=120)


class DeviceRead(BaseModel):
    token: str
    platform: Literal["android", "ios", "web"]
    device_name: str | None = None
    registered_at: str


class NotificationVariableRead(BaseModel):
    name: str
    description: str


class NotificationTemplateRead(BaseModel):
    id: uuid.UUID
    event: str
    channel: str
    locale: str
    subject: str | None
    body_template: str
    variables: list[str]
    dlt_template_id: str | None
    is_active: bool
    status: Literal["published", "draft"]
    updated_by: uuid.UUID | None
    created_at: datetime
    updated_at: datetime


class NotificationTemplateListResponse(BaseModel):
    templates: list[NotificationTemplateRead]
    variables_catalogue: list[NotificationVariableRead]


class NotificationTemplateUpdateRequest(BaseModel):
    subject: str | None = Field(default=None, max_length=300)
    body_template: str = Field(min_length=1, max_length=8000)
    dlt_template_id: str | None = Field(default=None, max_length=64)
    is_active: bool | None = None


class NotificationTemplatePreviewRequest(BaseModel):
    subject: str | None = Field(default=None, max_length=300)
    body_template: str = Field(min_length=1, max_length=8000)
    variables: dict[str, str] = Field(default_factory=dict)


class NotificationTemplatePreviewResponse(BaseModel):
    subject: str | None
    body_text: str
    body_html: str | None = None


class NotificationTemplateTestSendRequest(BaseModel):
    recipient_email: EmailStr | None = None
    recipient_phone: str | None = Field(default=None, max_length=32)
    recipient_device_token: str | None = Field(default=None, max_length=512)
    variables: dict[str, str] = Field(default_factory=dict)


class NotificationTestSendResponse(BaseModel):
    status: NotificationDeliveryStatus
    channel: NotificationChannel
    event: NotificationEvent
    provider_message_id: str | None = None
    recipient: str


BroadcastAudience = Literal[
    "all_renters",
    "hods",
    "venue_hod",
    "custom_phones",
    "all_staff",
]


class BroadcastSmsPreviewRequest(BaseModel):
    title: str = Field(min_length=1, max_length=200)
    message: str = Field(min_length=1, max_length=2000)
    event_context: dict[str, Any] = Field(default_factory=dict)
    use_ai_condense: bool = True


class BroadcastSmsPreviewResponse(BaseModel):
    sms_text: str
    char_count: int
    used_llm: bool


class BroadcastCreateRequest(BaseModel):
    title: str = Field(min_length=1, max_length=200)
    message: str = Field(min_length=1, max_length=2000)
    audience: BroadcastAudience
    venue_id: uuid.UUID | None = None
    custom_phones: list[str] = Field(default_factory=list, max_length=500)
    send_in_app: bool = True
    send_sms: bool = True
    use_ai_condense: bool = True


class BroadcastTargetRead(BaseModel):
    label: str
    phone: str | None = None
    user_id: uuid.UUID | None = None
    channels: list[str] = Field(default_factory=list)


class BroadcastResponse(BaseModel):
    broadcast_id: uuid.UUID
    in_app_count: int
    sms_queued_count: int
    sms_preview: str
    targets: list[BroadcastTargetRead] = Field(default_factory=list)


class BroadcastHistoryItem(BaseModel):
    id: uuid.UUID
    broadcast_id: str | None = None
    actor_id: uuid.UUID | None = None
    actor_role: str | None = None
    title: str
    message: str
    audience: str
    in_app_count: int = 0
    sms_queued_count: int = 0
    sms_preview: str = ""
    created_at: datetime


class BroadcastHistoryResponse(BaseModel):
    items: list[BroadcastHistoryItem]


class SMSQueueLogItem(BaseModel):
    id: str
    user_id: str | None = None
    booking_id: str | None = None
    event: str
    recipient: str
    subject: str | None = None
    body: str
    status: str
    provider_message_id: str | None = None
    error_message: str | None = None
    sent_at: str | None = None
    created_at: str


class SMSQueueStatusResponse(BaseModel):
    provider: str
    gateway_configured: bool
    gateway_healthy: bool
    gateway_status: str
    rate_limit_seconds: float
    daily_sent_count: int
    daily_cap: int
    pending_queue_depth: int
    recent_items: list[SMSQueueLogItem] = Field(default_factory=list)


class HodVenueContactRead(BaseModel):
    venue_id: uuid.UUID
    slug: str
    name: str
    department_code: str | None = None
    hod_name: str | None = None
    hod_phone: str | None = None
    hod_email: str | None = None


class HodVenueContactUpdate(BaseModel):
    venue_id: uuid.UUID
    department_code: str | None = Field(default=None, max_length=40)
    hod_name: str | None = Field(default=None, max_length=120)
    hod_phone: str | None = Field(default=None, max_length=32)
    hod_email: str | None = Field(default=None, max_length=200)


class DepartmentHodContactRead(BaseModel):
    department_code: str
    label: str
    hod_name: str | None = None
    hod_phone: str | None = None
    hod_email: str | None = None


class DepartmentHodContactUpdate(BaseModel):
    department_code: str = Field(min_length=1, max_length=40)
    label: str | None = Field(default=None, max_length=120)
    hod_name: str | None = Field(default=None, max_length=120)
    hod_phone: str | None = Field(default=None, max_length=32)
    hod_email: str | None = Field(default=None, max_length=200)


class SmsRoutingSummaryRead(BaseModel):
    scope: str
    venue_id: uuid.UUID | None = None
    venue_slug: str | None = None
    venue_name: str
    classification: str
    department_code: str | None = None
    principal_phones: list[str] = Field(default_factory=list)
    management_phones: list[str] = Field(default_factory=list)
    hod_phones: list[str] = Field(default_factory=list)
    recipients_description: str


class HodDirectoryResponse(BaseModel):
    venues: list[HodVenueContactRead]
    principal_phone: str | None = None
    admin_office_phone: str | None = None
    principal_phones: list[str] = Field(default_factory=list)
    management_phones: list[str] = Field(default_factory=list)
    department_hods: list[DepartmentHodContactRead] = Field(default_factory=list)
    routing_summary: list[SmsRoutingSummaryRead] = Field(default_factory=list)


class HodDirectoryUpdateRequest(BaseModel):
    venues: list[HodVenueContactUpdate] = Field(default_factory=list)
    principal_phone: str | None = Field(default=None, max_length=32)
    admin_office_phone: str | None = Field(default=None, max_length=32)
    principal_phones: list[str] | None = Field(default=None, max_length=20)
    management_phones: list[str] | None = Field(default=None, max_length=20)
    department_hods: list[DepartmentHodContactUpdate] = Field(default_factory=list)

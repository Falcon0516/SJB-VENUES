"""Pydantic v2 schemas for notification templates, logs, preferences, and devices."""

import uuid
from datetime import datetime
from typing import Literal

from pydantic import BaseModel, ConfigDict, EmailStr, Field

from app.core.enums import NotificationChannel, NotificationDeliveryStatus, NotificationEvent


class NotificationLogRead(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    user_id: uuid.UUID | None
    booking_id: uuid.UUID | None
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

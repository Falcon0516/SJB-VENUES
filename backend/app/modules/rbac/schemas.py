"""Pydantic schemas for RBAC roles, permissions, and staff entitlements."""

import uuid
from datetime import datetime

from pydantic import BaseModel, ConfigDict, Field


class PermissionRead(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    code: str
    module: str
    description: str | None = None


class RoleWithPermissionsRead(BaseModel):
    id: uuid.UUID
    name: str
    display_name: str
    description: str | None = None
    is_system: bool
    permissions: list[str]
    created_at: datetime
    updated_at: datetime


class RoleMatrixResponse(BaseModel):
    roles: list[RoleWithPermissionsRead]
    permissions: list[PermissionRead]


class UpdateRolePermissionsRequest(BaseModel):
    permissions: list[str] = Field(min_length=0)


class StaffProfileSummary(BaseModel):
    id: uuid.UUID
    name: str
    email: str | None
    phone: str | None
    role_type: str
    is_verified: bool
    locale: str


class StaffMeResponse(BaseModel):
    user: StaffProfileSummary
    roles: list[str]
    permissions: list[str]
    assigned_venue_ids: list[uuid.UUID] | None
    navigation: dict[str, bool]

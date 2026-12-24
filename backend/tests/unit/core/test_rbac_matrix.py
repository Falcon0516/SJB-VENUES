"""Automated RBAC permission-matrix, live matrix update, and venue-scope tests."""

import uuid

import pytest
from httpx import AsyncClient
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.enums import ErrorCode, PermissionCode, StaffRoleName, UserRoleType
from app.core.errors import AppError
from app.core.models.auth import User
from app.core.models.rbac import StaffRole, UserRole, UserVenueAssignment
from app.core.security import create_access_token, hash_password
from app.main import create_app
from app.modules.rbac.deps import StaffContext, require_venue_access


async def _staff_token(client: AsyncClient, email: str, password: str) -> str:
    login = await client.post(
        "/api/v1/staff/auth/login",
        json={"email": email, "password": password},
    )
    assert login.status_code == 200
    verify = await client.post(
        "/api/v1/staff/auth/2fa/verify",
        json={"temp_token": login.json()["temp_token"], "code": "000000"},
    )
    assert verify.status_code == 200
    return str(verify.json()["access_token"])


async def test_permission_matrix_across_all_protected_routes(
    api_client: AsyncClient,
    seeded_db: AsyncSession,
    test_settings,
) -> None:
    """For every protected staff/admin route, verify 401 unauth, 403 renter, 403 missing perm, and allowed access."""
    renter_login = await api_client.post(
        "/api/v1/auth/login",
        json={"identifier": "renter.org@example.com", "password": "SjbRenter@2026!"},
    )
    renter_token = renter_login.json()["access_token"]

    super_token = await _staff_token(api_client, "super@sjbit.edu.in", "SjbSuper@2026!")
    finance_token = await _staff_token(api_client, "finance@sjbit.edu.in", "SjbFinance@2026!")
    principal_token = await _staff_token(api_client, "principal@sjbit.edu.in", "SjbPrincipal@2026!")

    roles_resp = await api_client.get(
        "/api/v1/admin/roles",
        headers={"Authorization": f"Bearer {super_token}"},
    )
    assert roles_resp.status_code == 200
    role_by_name = {r["name"]: r for r in roles_resp.json()["roles"]}
    finance_role_id = role_by_name[StaffRoleName.FINANCE.value]["id"]

    random_uuid = str(uuid.uuid4())
    valid_venue_body = {
        "name": "RBAC Check Hall",
        "description": "Seminar venue created during RBAC permission verification.",
        "capacity": 120,
        "location_text": "Block A, SJBIT Campus",
    }
    valid_rate_card_body = {
        "venue_id": random_uuid,
        "renter_category": "external_organisation",
    }
    valid_form_draft_body = {
        "schema": {
            "title": "Customiser Form",
            "fields": [{"key": "event_title", "label": "Event Title", "type": "text"}],
        }
    }

    # Tuple layout: (method, openapi_template, concrete_path, body, allowed_tok, denied_tok)
    route_cases: list[tuple[str, str, str, dict | None, str, str]] = [
        # Staff self context
        ("GET", "/api/v1/staff/me", "/api/v1/staff/me", None, principal_token, renter_token),
        # RBAC & Users
        ("GET", "/api/v1/admin/roles", "/api/v1/admin/roles", None, super_token, finance_token),
        ("GET", "/api/v1/admin/permissions", "/api/v1/admin/permissions", None, super_token, finance_token),
        (
            "PUT",
            "/api/v1/admin/roles/{role_id}/permissions",
            f"/api/v1/admin/roles/{finance_role_id}/permissions",
            {"permissions": role_by_name[StaffRoleName.FINANCE.value]["permissions"]},
            super_token,
            finance_token,
        ),
        ("GET", "/api/v1/admin/users", "/api/v1/admin/users", None, super_token, finance_token),
        (
            "POST",
            "/api/v1/admin/users",
            "/api/v1/admin/users",
            {"name": "RBAC Check Faculty", "email": "rbac.check@sjbit.edu.in", "staff_role": "venue_coordinator"},
            super_token,
            finance_token,
        ),
        (
            "PATCH",
            "/api/v1/admin/users/{user_id}",
            f"/api/v1/admin/users/{random_uuid}",
            {"name": "Updated RBAC Name"},
            super_token,
            finance_token,
        ),
        (
            "POST",
            "/api/v1/admin/users/{user_id}/revoke-sessions",
            f"/api/v1/admin/users/{random_uuid}/revoke-sessions",
            None,
            super_token,
            finance_token,
        ),
        # Audit
        ("GET", "/api/v1/admin/audit", "/api/v1/admin/audit", None, principal_token, finance_token),
        ("GET", "/api/v1/admin/audit/export", "/api/v1/admin/audit/export", None, principal_token, finance_token),
        # Settings
        ("GET", "/api/v1/admin/settings", "/api/v1/admin/settings", None, super_token, finance_token),
        ("GET", "/api/v1/admin/settings/{key}", "/api/v1/admin/settings/booking.hold_minutes", None, super_token, finance_token),
        (
            "PUT",
            "/api/v1/admin/settings/{key}",
            "/api/v1/admin/settings/booking.hold_minutes",
            {"value": 20},
            principal_token,
            finance_token,
        ),
        (
            "GET",
            "/api/v1/admin/settings/{key}/versions",
            "/api/v1/admin/settings/booking.hold_minutes/versions",
            None,
            super_token,
            finance_token,
        ),
        (
            "POST",
            "/api/v1/admin/settings/{key}/restore/{version}",
            "/api/v1/admin/settings/booking.hold_minutes/restore/1",
            None,
            principal_token,
            finance_token,
        ),
        # Admin operational jobs & availability blocks
        ("GET", "/api/v1/admin/jobs", "/api/v1/admin/jobs", None, super_token, finance_token),
        ("GET", "/api/v1/admin/blocks", "/api/v1/admin/blocks", None, principal_token, finance_token),
        (
            "POST",
            "/api/v1/admin/blocks",
            "/api/v1/admin/blocks",
            {
                "venue_id": random_uuid,
                "starts_at": "2026-12-20T10:00:00Z",
                "ends_at": "2026-12-20T12:00:00Z",
                "reason": "maintenance",
            },
            principal_token,
            finance_token,
        ),
        ("DELETE", "/api/v1/admin/blocks/{block_id}", f"/api/v1/admin/blocks/{random_uuid}", None, principal_token, finance_token),
        # Escalation rules & approval policies
        ("GET", "/api/v1/admin/escalation-rules", "/api/v1/admin/escalation-rules", None, super_token, principal_token),
        (
            "POST",
            "/api/v1/admin/escalation-rules",
            "/api/v1/admin/escalation-rules",
            {"name": "RBAC Rule", "conditions": [{"field": "venue_id", "op": "eq", "value": random_uuid}]},
            super_token,
            principal_token,
        ),
        ("PATCH", "/api/v1/admin/escalation-rules/{rule_id}", f"/api/v1/admin/escalation-rules/{random_uuid}", {}, super_token, principal_token),
        ("DELETE", "/api/v1/admin/escalation-rules/{rule_id}", f"/api/v1/admin/escalation-rules/{random_uuid}", None, super_token, principal_token),
        ("POST", "/api/v1/admin/escalation-rules/test", "/api/v1/admin/escalation-rules/test", {}, super_token, principal_token),
        ("GET", "/api/v1/admin/approval-policies", "/api/v1/admin/approval-policies", None, super_token, principal_token),
        (
            "POST",
            "/api/v1/admin/approval-policies",
            "/api/v1/admin/approval-policies",
            {"name": "RBAC Policy", "mode": "any_one", "steps": [{"order": 1, "role": "principal"}]},
            super_token,
            principal_token,
        ),
        ("PATCH", "/api/v1/admin/approval-policies/{policy_id}", f"/api/v1/admin/approval-policies/{random_uuid}", {}, super_token, principal_token),
        ("DELETE", "/api/v1/admin/approval-policies/{policy_id}", f"/api/v1/admin/approval-policies/{random_uuid}", None, super_token, principal_token),
        # Venues & reviews
        ("GET", "/api/v1/admin/venues", "/api/v1/admin/venues", None, principal_token, finance_token),
        ("POST", "/api/v1/admin/venues", "/api/v1/admin/venues", valid_venue_body, principal_token, finance_token),
        ("GET", "/api/v1/admin/venues/{venue_id}", f"/api/v1/admin/venues/{random_uuid}", None, principal_token, finance_token),
        ("PUT", "/api/v1/admin/venues/{venue_id}", f"/api/v1/admin/venues/{random_uuid}", {}, principal_token, finance_token),
        ("PATCH", "/api/v1/admin/venues/{venue_id}", f"/api/v1/admin/venues/{random_uuid}", {}, principal_token, finance_token),
        ("PUT", "/api/v1/admin/venues/{venue_id}/draft", f"/api/v1/admin/venues/{random_uuid}/draft", {}, principal_token, finance_token),
        ("GET", "/api/v1/admin/venues/{venue_id}/preview", f"/api/v1/admin/venues/{random_uuid}/preview", None, principal_token, finance_token),
        ("POST", "/api/v1/admin/venues/{venue_id}/publish", f"/api/v1/admin/venues/{random_uuid}/publish", {"confirmation_token": "tok"}, principal_token, finance_token),
        ("GET", "/api/v1/admin/venues/{venue_id}/versions", f"/api/v1/admin/venues/{random_uuid}/versions", None, principal_token, finance_token),
        ("POST", "/api/v1/admin/venues/{venue_id}/versions/{version}/restore", f"/api/v1/admin/venues/{random_uuid}/versions/1/restore", None, principal_token, finance_token),
        ("PATCH", "/api/v1/admin/venues/{venue_id}/booking-mode", f"/api/v1/admin/venues/{random_uuid}/booking-mode", {"mode": "request"}, principal_token, finance_token),
        ("PUT", "/api/v1/admin/venues/{venue_id}/coordinators", f"/api/v1/admin/venues/{random_uuid}/coordinators", {"user_ids": [random_uuid]}, principal_token, finance_token),
        ("DELETE", "/api/v1/admin/venues/{venue_id}", f"/api/v1/admin/venues/{random_uuid}", None, principal_token, finance_token),
        ("PUT", "/api/v1/admin/venues/{venue_id}/facilities", f"/api/v1/admin/venues/{random_uuid}/facilities", {"items": [{"facility_id": random_uuid}]}, principal_token, finance_token),
        ("PUT", "/api/v1/admin/venues/{venue_id}/addons", f"/api/v1/admin/venues/{random_uuid}/addons", {"items": [{"addon_id": random_uuid}]}, principal_token, finance_token),
        ("PATCH", "/api/v1/admin/reviews/{review_id}", f"/api/v1/admin/reviews/{random_uuid}", {"status": "approved"}, principal_token, finance_token),
        # Catalog (facilities & addons)
        ("GET", "/api/v1/admin/facilities", "/api/v1/admin/facilities", None, principal_token, finance_token),
        ("POST", "/api/v1/admin/facilities", "/api/v1/admin/facilities", {"name": "RBAC Facility", "icon": "wifi"}, principal_token, finance_token),
        ("POST", "/api/v1/admin/facilities/reorder", "/api/v1/admin/facilities/reorder", {"ids": [random_uuid]}, principal_token, finance_token),
        ("PUT", "/api/v1/admin/facilities/{facility_id}", f"/api/v1/admin/facilities/{random_uuid}", {}, principal_token, finance_token),
        ("PATCH", "/api/v1/admin/facilities/{facility_id}", f"/api/v1/admin/facilities/{random_uuid}", {}, principal_token, finance_token),
        ("POST", "/api/v1/admin/facilities/{facility_id}/assign", f"/api/v1/admin/facilities/{random_uuid}/assign", {"venue_ids": [random_uuid]}, principal_token, finance_token),
        ("DELETE", "/api/v1/admin/facilities/{facility_id}", f"/api/v1/admin/facilities/{random_uuid}", None, principal_token, finance_token),
        ("GET", "/api/v1/admin/addons", "/api/v1/admin/addons", None, principal_token, finance_token),
        ("POST", "/api/v1/admin/addons", "/api/v1/admin/addons", {"name": "RBAC Addon", "price_paise": 5000}, principal_token, finance_token),
        ("POST", "/api/v1/admin/addons/reorder", "/api/v1/admin/addons/reorder", {"ids": [random_uuid]}, principal_token, finance_token),
        ("PUT", "/api/v1/admin/addons/{addon_id}", f"/api/v1/admin/addons/{random_uuid}", {}, principal_token, finance_token),
        ("PATCH", "/api/v1/admin/addons/{addon_id}", f"/api/v1/admin/addons/{random_uuid}", {}, principal_token, finance_token),
        ("PUT", "/api/v1/admin/addons/{addon_id}/draft", f"/api/v1/admin/addons/{random_uuid}/draft", {}, principal_token, finance_token),
        ("GET", "/api/v1/admin/addons/{addon_id}/preview", f"/api/v1/admin/addons/{random_uuid}/preview", None, principal_token, finance_token),
        ("POST", "/api/v1/admin/addons/{addon_id}/publish", f"/api/v1/admin/addons/{random_uuid}/publish", {"confirmation_token": "tok"}, principal_token, finance_token),
        ("GET", "/api/v1/admin/addons/{addon_id}/versions", f"/api/v1/admin/addons/{random_uuid}/versions", None, principal_token, finance_token),
        ("POST", "/api/v1/admin/addons/{addon_id}/versions/{version}/restore", f"/api/v1/admin/addons/{random_uuid}/versions/1/restore", None, principal_token, finance_token),
        ("POST", "/api/v1/admin/addons/{addon_id}/assign", f"/api/v1/admin/addons/{random_uuid}/assign", {"assignments": [{"venue_id": random_uuid}]}, principal_token, finance_token),
        ("DELETE", "/api/v1/admin/addons/{addon_id}", f"/api/v1/admin/addons/{random_uuid}", None, principal_token, finance_token),
        ("POST", "/api/v1/admin/addons/{addon_id}/photo", f"/api/v1/admin/addons/{random_uuid}/photo", {"storage_key": "addons/rbac/photo.jpg"}, principal_token, finance_token),
        # Media
        ("POST", "/api/v1/admin/media/presign", "/api/v1/admin/media/presign", {"filename": "photo.jpg", "mime": "image/jpeg", "size_bytes": 1024}, principal_token, finance_token),
        ("POST", "/api/v1/admin/media/complete", "/api/v1/admin/media/complete", {"storage_key": "media/rbac/photo.jpg"}, principal_token, finance_token),
        ("POST", "/api/v1/admin/media/upload", "/api/v1/admin/media/upload", {}, principal_token, finance_token),
        ("POST", "/api/v1/admin/venues/{venue_id}/media", f"/api/v1/admin/venues/{random_uuid}/media", {}, principal_token, finance_token),
        ("PUT", "/api/v1/admin/venues/{venue_id}/media/reorder", f"/api/v1/admin/venues/{random_uuid}/media/reorder", {"media_ids": [random_uuid]}, principal_token, finance_token),
        ("PATCH", "/api/v1/admin/venues/{venue_id}/media/{media_id}", f"/api/v1/admin/venues/{random_uuid}/media/{random_uuid}", {}, principal_token, finance_token),
        ("POST", "/api/v1/admin/venues/{venue_id}/media/{media_id}/cover", f"/api/v1/admin/venues/{random_uuid}/media/{random_uuid}/cover", None, principal_token, finance_token),
        ("DELETE", "/api/v1/admin/venues/{venue_id}/media/{media_id}", f"/api/v1/admin/venues/{random_uuid}/media/{random_uuid}", None, principal_token, finance_token),
        # Pricing
        ("POST", "/api/v1/admin/pricing/simulate", "/api/v1/admin/pricing/simulate", {"venue_id": random_uuid, "starts_at": "2026-12-20T10:00:00Z", "ends_at": "2026-12-20T12:00:00Z"}, principal_token, finance_token),
        ("GET", "/api/v1/admin/pricing/rate-cards", "/api/v1/admin/pricing/rate-cards", None, principal_token, finance_token),
        ("POST", "/api/v1/admin/pricing/rate-cards", "/api/v1/admin/pricing/rate-cards", valid_rate_card_body, principal_token, finance_token),
        ("PATCH", "/api/v1/admin/pricing/rate-cards/bulk", "/api/v1/admin/pricing/rate-cards/bulk", {"items": [{"id": random_uuid}]}, principal_token, finance_token),
        ("PUT", "/api/v1/admin/pricing/rate-cards/{rate_card_id}", f"/api/v1/admin/pricing/rate-cards/{random_uuid}", {}, principal_token, finance_token),
        ("PATCH", "/api/v1/admin/pricing/rate-cards/{rate_card_id}", f"/api/v1/admin/pricing/rate-cards/{random_uuid}", {}, principal_token, finance_token),
        ("DELETE", "/api/v1/admin/pricing/rate-cards/{rate_card_id}", f"/api/v1/admin/pricing/rate-cards/{random_uuid}", None, principal_token, finance_token),
        ("GET", "/api/v1/admin/pricing/rules", "/api/v1/admin/pricing/rules", None, principal_token, finance_token),
        ("POST", "/api/v1/admin/pricing/rules", "/api/v1/admin/pricing/rules", {"name": "RBAC Pricing Rule", "type": "discount", "config": {}}, principal_token, finance_token),
        ("PUT", "/api/v1/admin/pricing/rules/{rule_id}", f"/api/v1/admin/pricing/rules/{random_uuid}", {}, principal_token, finance_token),
        ("PATCH", "/api/v1/admin/pricing/rules/{rule_id}", f"/api/v1/admin/pricing/rules/{random_uuid}", {}, principal_token, finance_token),
        ("DELETE", "/api/v1/admin/pricing/rules/{rule_id}", f"/api/v1/admin/pricing/rules/{random_uuid}", None, principal_token, finance_token),
        ("GET", "/api/v1/admin/pricing/tax", "/api/v1/admin/pricing/tax", None, super_token, principal_token),
        ("PUT", "/api/v1/admin/pricing/tax", "/api/v1/admin/pricing/tax", {"value": {}}, super_token, principal_token),
        ("GET", "/api/v1/admin/pricing/deposit", "/api/v1/admin/pricing/deposit", None, super_token, principal_token),
        ("PUT", "/api/v1/admin/pricing/deposit", "/api/v1/admin/pricing/deposit", {"value": {}}, super_token, principal_token),
        ("GET", "/api/v1/admin/pricing/cancellation", "/api/v1/admin/pricing/cancellation", None, super_token, principal_token),
        ("PUT", "/api/v1/admin/pricing/cancellation", "/api/v1/admin/pricing/cancellation", {"value": {}}, super_token, principal_token),
        ("POST", "/api/v1/admin/pricing/cancellation/preview", "/api/v1/admin/pricing/cancellation/preview", {"booking_amount_paise": 100000, "hours_before": 48}, super_token, principal_token),
        # CMS & Branding
        ("GET", "/api/v1/admin/cms", "/api/v1/admin/cms", None, principal_token, finance_token),
        ("GET", "/api/v1/admin/cms/{key}", "/api/v1/admin/cms/terms", None, principal_token, finance_token),
        ("GET", "/api/v1/admin/cms/{key}/preview", "/api/v1/admin/cms/terms/preview", None, principal_token, finance_token),
        ("PUT", "/api/v1/admin/cms/{key}/draft", "/api/v1/admin/cms/terms/draft", {"content": {"body_html": "<p>Terms</p>"}}, principal_token, finance_token),
        ("POST", "/api/v1/admin/cms/{key}/publish", "/api/v1/admin/cms/terms/publish", {"confirmation_token": "tok"}, principal_token, finance_token),
        ("GET", "/api/v1/admin/cms/{key}/versions", "/api/v1/admin/cms/terms/versions", None, principal_token, finance_token),
        ("POST", "/api/v1/admin/cms/{key}/versions/{version}/restore", "/api/v1/admin/cms/terms/versions/1/restore", None, principal_token, finance_token),
        ("GET", "/api/v1/admin/branding", "/api/v1/admin/branding", None, principal_token, finance_token),
        ("PUT", "/api/v1/admin/branding", "/api/v1/admin/branding", {"value": {}}, principal_token, finance_token),
        # Forms
        ("GET", "/api/v1/admin/forms/{key}", "/api/v1/admin/forms/customiser", None, principal_token, finance_token),
        ("GET", "/api/v1/admin/forms/{key}/preview", "/api/v1/admin/forms/customiser/preview", None, principal_token, finance_token),
        ("PUT", "/api/v1/admin/forms/{key}/draft", "/api/v1/admin/forms/customiser/draft", valid_form_draft_body, principal_token, finance_token),
        ("POST", "/api/v1/admin/forms/{key}/publish", "/api/v1/admin/forms/customiser/publish", {"confirmation_token": "tok"}, principal_token, finance_token),
        ("GET", "/api/v1/admin/forms/{key}/versions", "/api/v1/admin/forms/customiser/versions", None, principal_token, finance_token),
        ("POST", "/api/v1/admin/forms/{key}/versions/{version}/restore", "/api/v1/admin/forms/customiser/versions/1/restore", None, principal_token, finance_token),
        # Contact, Meeting slots & Blackouts
        ("GET", "/api/v1/admin/contact", "/api/v1/admin/contact", None, principal_token, finance_token),
        ("PUT", "/api/v1/admin/contact", "/api/v1/admin/contact", {"value": {}}, principal_token, finance_token),
        ("GET", "/api/v1/admin/meeting-slots", "/api/v1/admin/meeting-slots", None, principal_token, finance_token),
        ("POST", "/api/v1/admin/meeting-slots", "/api/v1/admin/meeting-slots", {"day_of_week": 1, "start_time": "10:00", "end_time": "10:30"}, principal_token, finance_token),
        ("PATCH", "/api/v1/admin/meeting-slots/{slot_id}", f"/api/v1/admin/meeting-slots/{random_uuid}", {}, principal_token, finance_token),
        ("DELETE", "/api/v1/admin/meeting-slots/{slot_id}", f"/api/v1/admin/meeting-slots/{random_uuid}", None, principal_token, finance_token),
        ("GET", "/api/v1/admin/callback-requests", "/api/v1/admin/callback-requests", None, principal_token, finance_token),
        ("PATCH", "/api/v1/admin/callback-requests/{req_id}", f"/api/v1/admin/callback-requests/{random_uuid}", {}, principal_token, finance_token),
        ("GET", "/api/v1/admin/blackouts", "/api/v1/admin/blackouts", None, principal_token, finance_token),
        ("POST", "/api/v1/admin/blackouts", "/api/v1/admin/blackouts", {"date": "2026-12-25", "title": "Christmas"}, principal_token, finance_token),
        ("DELETE", "/api/v1/admin/blackouts/{block_id}", f"/api/v1/admin/blackouts/{random_uuid}", None, principal_token, finance_token),
        # Invoice templates
        ("GET", "/api/v1/admin/invoice-templates", "/api/v1/admin/invoice-templates", None, super_token, principal_token),
        ("GET", "/api/v1/admin/invoice-templates/sample-data", "/api/v1/admin/invoice-templates/sample-data", None, super_token, principal_token),
        ("POST", "/api/v1/admin/invoice-templates/preview", "/api/v1/admin/invoice-templates/preview", {"definition": {}}, super_token, principal_token),
        ("POST", "/api/v1/admin/invoice-templates", "/api/v1/admin/invoice-templates", {"definition": {}}, super_token, principal_token),
        ("POST", "/api/v1/admin/invoice-templates/{key}/versions/{version}/publish", "/api/v1/admin/invoice-templates/default/versions/1/publish", None, super_token, principal_token),
        ("POST", "/api/v1/admin/invoice-templates/{key}/restore/{version}", "/api/v1/admin/invoice-templates/default/restore/1", None, super_token, principal_token),
        # Notification templates & logs
        ("GET", "/api/v1/admin/notification-templates", "/api/v1/admin/notification-templates", None, principal_token, finance_token),
        ("PUT", "/api/v1/admin/notification-templates/{template_id}", f"/api/v1/admin/notification-templates/{random_uuid}", {"body_template": "Hello {{renter_name}}"}, principal_token, finance_token),
        ("POST", "/api/v1/admin/notification-templates/{template_id}/preview", f"/api/v1/admin/notification-templates/{random_uuid}/preview", {"body_template": "Hello {{renter_name}}"}, principal_token, finance_token),
        ("POST", "/api/v1/admin/notification-templates/{template_id}/test-send", f"/api/v1/admin/notification-templates/{random_uuid}/test-send", {}, principal_token, finance_token),
        ("GET", "/api/v1/admin/notification-logs", "/api/v1/admin/notification-logs", None, principal_token, finance_token),
    ]

    # Assert our test matrix covers every admin route and /staff/me registered on the FastAPI app
    app = create_app(test_settings)
    openapi_paths = app.openapi()["paths"]
    registered_protected = {
        (method.upper(), path)
        for path, methods_map in openapi_paths.items()
        if path.startswith("/api/v1/admin") or path == "/api/v1/staff/me"
        for method in methods_map
        if method.upper() not in {"HEAD", "OPTIONS", "PARAMETERS"}
    }
    tested_routes = {(method, template) for method, template, *_ in route_cases}
    assert tested_routes == registered_protected

    for method, _template, path, body, allowed_tok, denied_tok in route_cases:
        # 1. Unauthenticated -> 401 UNAUTHENTICATED
        unauth = await api_client.request(method, path, json=body)
        assert unauth.status_code == 401, (method, path, unauth.text)
        assert unauth.json()["code"] == ErrorCode.UNAUTHENTICATED

        # 2. Renter -> 403 FORBIDDEN
        renter_resp = await api_client.request(
            method, path, json=body, headers={"Authorization": f"Bearer {renter_token}"}
        )
        assert renter_resp.status_code == 403, (method, path, renter_resp.text)
        assert renter_resp.json()["code"] == ErrorCode.FORBIDDEN

        # 3. Staff lacking permission -> 403 FORBIDDEN (skip for /staff/me where denied_tok is already renter)
        if path != "/api/v1/staff/me":
            denied_resp = await api_client.request(
                method, path, json=body, headers={"Authorization": f"Bearer {denied_tok}"}
            )
            assert denied_resp.status_code == 403, (method, path, denied_resp.text)
            assert denied_resp.json()["code"] == ErrorCode.FORBIDDEN

        # 4. Authorised role -> allowed past RBAC (not 401/403 and no 5xx server failure)
        allowed_resp = await api_client.request(
            method, path, json=body, headers={"Authorization": f"Bearer {allowed_tok}"}
        )
        assert allowed_resp.status_code not in {401, 403}, (method, path, allowed_resp.text)
        assert allowed_resp.status_code < 500, (method, path, allowed_resp.status_code, allowed_resp.text)


async def test_role_permission_matrix_update_takes_effect_immediately(
    api_client: AsyncClient,
) -> None:
    super_token = await _staff_token(api_client, "super@sjbit.edu.in", "SjbSuper@2026!")
    finance_token = await _staff_token(api_client, "finance@sjbit.edu.in", "SjbFinance@2026!")

    # Initially finance cannot view audit log
    before = await api_client.get(
        "/api/v1/admin/audit",
        headers={"Authorization": f"Bearer {finance_token}"},
    )
    assert before.status_code == 403

    matrix = (
        await api_client.get(
            "/api/v1/admin/roles",
            headers={"Authorization": f"Bearer {super_token}"},
        )
    ).json()
    finance_role = next(r for r in matrix["roles"] if r["name"] == StaffRoleName.FINANCE.value)

    # Grant audit.view to finance
    updated_perms = [*finance_role["permissions"], PermissionCode.AUDIT_VIEW.value]
    upd = await api_client.put(
        f"/api/v1/admin/roles/{finance_role['id']}/permissions",
        json={"permissions": updated_perms},
        headers={"Authorization": f"Bearer {super_token}"},
    )
    assert upd.status_code == 200

    # Immediate cache invalidation: finance now gets 200 on /admin/audit
    after = await api_client.get(
        "/api/v1/admin/audit",
        headers={"Authorization": f"Bearer {finance_token}"},
    )
    assert after.status_code == 200


async def test_venue_coordinator_venue_scope_and_staff_me(
    api_client: AsyncClient,
    seeded_db: AsyncSession,
    create_venue_in_db,
) -> None:
    allowed_venue = await create_venue_in_db(slug="coord-allowed")
    forbidden_venue = await create_venue_in_db(slug="coord-forbidden")

    coord = User(
        name="Dept Coordinator",
        email="coord@sjbit.local",
        role_type=UserRoleType.STAFF.value,
        password_hash=hash_password("CoordPass@2026"),
        is_verified=True,
    )
    seeded_db.add(coord)
    await seeded_db.flush()

    coord_role = (
        await seeded_db.execute(
            select(StaffRole).where(StaffRole.name == StaffRoleName.VENUE_COORDINATOR.value)
        )
    ).scalar_one()
    seeded_db.add(UserRole(user_id=coord.id, role_id=coord_role.id))
    seeded_db.add(UserVenueAssignment(user_id=coord.id, venue_id=allowed_venue.id))
    await seeded_db.commit()

    coord_token, _ = create_access_token(coord.id, UserRoleType.STAFF.value)
    me_resp = await api_client.get(
        "/api/v1/staff/me",
        headers={"Authorization": f"Bearer {coord_token}"},
    )
    assert me_resp.status_code == 200
    me = me_resp.json()
    assert me["roles"] == ["venue_coordinator"]
    assert me["assigned_venue_ids"] == [str(allowed_venue.id)]
    assert me["navigation"]["calendar"] is True
    assert me["navigation"]["super_admin_panel"] is False

    # Verify require_venue_access dependency logic
    ctx = StaffContext(
        user=coord,
        roles=me["roles"],
        permissions=frozenset(me["permissions"]),
        assigned_venue_ids=[allowed_venue.id],
    )
    dep = require_venue_access()
    await dep(venue_id=allowed_venue.id, staff=ctx)

    with pytest.raises(AppError) as exc:
        await dep(venue_id=forbidden_venue.id, staff=ctx)
    assert exc.value.code == ErrorCode.FORBIDDEN


async def test_protected_staff_routes_require_staff_and_permissions(
    api_client: AsyncClient,
    seeded_db: AsyncSession,
    test_settings,
) -> None:
    """Verify every non-auth /staff/* route rejects unauth (401), renters (403), and unpermitted staff."""
    renter_login = await api_client.post(
        "/api/v1/auth/login",
        json={"identifier": "renter.org@example.com", "password": "SjbRenter@2026!"},
    )
    renter_token = renter_login.json()["access_token"]

    super_token = await _staff_token(api_client, "super@sjbit.edu.in", "SjbSuper@2026!")
    finance_token = await _staff_token(api_client, "finance@sjbit.edu.in", "SjbFinance@2026!")
    principal_token = await _staff_token(api_client, "principal@sjbit.edu.in", "SjbPrincipal@2026!")

    # Coordinator lacks finance, reports, priority, approval, override, and cancel permissions.
    coord = User(
        name="Staff Matrix Coordinator",
        email="coord.matrix@sjbit.local",
        role_type=UserRoleType.STAFF.value,
        password_hash=hash_password("CoordMatrix@2026!"),
        is_verified=True,
    )
    seeded_db.add(coord)
    await seeded_db.flush()
    coord_role = (
        await seeded_db.execute(
            select(StaffRole).where(StaffRole.name == StaffRoleName.VENUE_COORDINATOR.value)
        )
    ).scalar_one()
    seeded_db.add(UserRole(user_id=coord.id, role_id=coord_role.id))
    await seeded_db.commit()
    coord_token, _ = create_access_token(coord.id, UserRoleType.STAFF.value)

    rand_id = str(uuid.uuid4())
    # Tuple: (method, openapi_template, concrete_path, body, allowed_tok, denied_tok)
    staff_cases: list[tuple[str, str, str, dict | None, str, str | None]] = [
        ("GET", "/api/v1/staff/calendar", "/api/v1/staff/calendar?from=2026-12-20&to=2026-12-21", None, super_token, finance_token),
        ("GET", "/api/v1/staff/blocks", "/api/v1/staff/blocks", None, super_token, finance_token),
        (
            "POST",
            "/api/v1/staff/blocks",
            "/api/v1/staff/blocks",
            {
                "venue_id": rand_id,
                "starts_at": "2026-12-20T10:00:00Z",
                "ends_at": "2026-12-20T12:00:00Z",
                "reason": "maintenance",
            },
            super_token,
            finance_token,
        ),
        ("DELETE", "/api/v1/staff/blocks/{block_id}", f"/api/v1/staff/blocks/{rand_id}", None, super_token, finance_token),
        ("GET", "/api/v1/staff/bookings", "/api/v1/staff/bookings", None, super_token, finance_token),
        (
            "POST",
            "/api/v1/staff/bookings/bulk-decision",
            "/api/v1/staff/bookings/bulk-decision",
            {"items": [{"booking_id": rand_id, "expected_version": 1}], "action": "approve"},
            super_token,
            finance_token,
        ),
        (
            "POST",
            "/api/v1/staff/bookings/internal",
            "/api/v1/staff/bookings/internal",
            {
                "venue_id": rand_id,
                "starts_at": "2026-12-20T10:00:00Z",
                "ends_at": "2026-12-20T12:00:00Z",
                "title": "Internal Event",
            },
            super_token,
            finance_token,
        ),
        ("GET", "/api/v1/staff/bookings/{booking_id}", f"/api/v1/staff/bookings/{rand_id}", None, super_token, finance_token),
        ("POST", "/api/v1/staff/bookings/{booking_id}/call-log", f"/api/v1/staff/bookings/{rand_id}/call-log", {"outcome": "called"}, super_token, finance_token),
        ("POST", "/api/v1/staff/bookings/{booking_id}/cancel", f"/api/v1/staff/bookings/{rand_id}/cancel", {}, super_token, coord_token),
        ("POST", "/api/v1/staff/bookings/{booking_id}/decision", f"/api/v1/staff/bookings/{rand_id}/decision", {"action": "approve", "expected_version": 1}, super_token, coord_token),
        ("POST", "/api/v1/staff/bookings/{booking_id}/decision/undo", f"/api/v1/staff/bookings/{rand_id}/decision/undo", {"undo_token": "tok"}, super_token, coord_token),
        ("POST", "/api/v1/staff/bookings/{booking_id}/notes", f"/api/v1/staff/bookings/{rand_id}/notes", {"note": "Staff note"}, super_token, finance_token),
        ("POST", "/api/v1/staff/bookings/{booking_id}/override", f"/api/v1/staff/bookings/{rand_id}/override", {"action": "force_approve", "reason": "Principal override"}, super_token, coord_token),
        ("POST", "/api/v1/staff/bookings/{booking_id}/review", f"/api/v1/staff/bookings/{rand_id}/review", None, super_token, coord_token),
        ("GET", "/api/v1/staff/documents/{document_id}/download", f"/api/v1/staff/documents/{rand_id}/download", None, super_token, finance_token),
        ("PATCH", "/api/v1/staff/documents/{document_id}", f"/api/v1/staff/documents/{rand_id}", {"verified": True}, super_token, coord_token),
        ("GET", "/api/v1/staff/saved-views", "/api/v1/staff/saved-views", None, super_token, finance_token),
        ("POST", "/api/v1/staff/saved-views", "/api/v1/staff/saved-views", {"name": "Pending Queue"}, super_token, finance_token),
        ("DELETE", "/api/v1/staff/saved-views/{view_id}", f"/api/v1/staff/saved-views/{rand_id}", None, super_token, finance_token),
        (
            "POST",
            "/api/v1/staff/priority-reservations",
            "/api/v1/staff/priority-reservations",
            {
                "venue_id": rand_id,
                "starts_at": "2026-12-20T10:00:00Z",
                "ends_at": "2026-12-20T12:00:00Z",
                "title": "Convocation",
            },
            super_token,
            coord_token,
        ),
        ("POST", "/api/v1/staff/priority-reservations/{block_id}/undo", f"/api/v1/staff/priority-reservations/{rand_id}/undo", {"undo_token": "tok"}, super_token, coord_token),
        ("GET", "/api/v1/staff/deposits/due", "/api/v1/staff/deposits/due", None, finance_token, coord_token),
        ("POST", "/api/v1/staff/deposits/{deposit_id}/forfeit", f"/api/v1/staff/deposits/{rand_id}/forfeit", {"reason": "Damage"}, finance_token, coord_token),
        ("POST", "/api/v1/staff/deposits/{deposit_id}/release", f"/api/v1/staff/deposits/{rand_id}/release", {}, finance_token, coord_token),
        ("GET", "/api/v1/staff/invoices", "/api/v1/staff/invoices", None, finance_token, coord_token),
        ("GET", "/api/v1/staff/invoices/{invoice_id}", f"/api/v1/staff/invoices/{rand_id}", None, finance_token, coord_token),
        ("GET", "/api/v1/staff/invoices/{invoice_id}/pdf", f"/api/v1/staff/invoices/{rand_id}/pdf", None, finance_token, coord_token),
        ("POST", "/api/v1/staff/invoices/{invoice_id}/reissue", f"/api/v1/staff/invoices/{rand_id}/reissue", {"reason": "Corrected GSTIN"}, finance_token, coord_token),
        ("GET", "/api/v1/staff/payments", "/api/v1/staff/payments", None, finance_token, coord_token),
        ("GET", "/api/v1/staff/payments/reconciliation", "/api/v1/staff/payments/reconciliation?date=2026-12-20", None, finance_token, coord_token),
        ("POST", "/api/v1/staff/payments/{payment_id}/refund", f"/api/v1/staff/payments/{rand_id}/refund", {"amount_paise": 1000, "reason": "Cancellation"}, finance_token, coord_token),
        ("GET", "/api/v1/staff/dashboard", "/api/v1/staff/dashboard", None, super_token, coord_token),
        ("GET", "/api/v1/staff/reports/{report_type}", "/api/v1/staff/reports/utilisation", None, super_token, coord_token),
        ("GET", "/api/v1/staff/reports/{report_type}/export", "/api/v1/staff/reports/utilisation/export", None, super_token, coord_token),
        ("GET", "/api/v1/staff/reports/exports/{job_id}", f"/api/v1/staff/reports/exports/{rand_id}", None, super_token, coord_token),
        ("POST", "/api/v1/staff/notifications/sms-preview", "/api/v1/staff/notifications/sms-preview", {"title": "Alert", "message": "Notice text"}, super_token, coord_token),
        ("POST", "/api/v1/staff/notifications/broadcast", "/api/v1/staff/notifications/broadcast", {"title": "Alert", "message": "Notice text", "audience": "hods", "send_in_app": False, "send_sms": False}, super_token, coord_token),
        ("GET", "/api/v1/staff/notifications/broadcasts", "/api/v1/staff/notifications/broadcasts", None, super_token, coord_token),
        ("GET", "/api/v1/staff/notifications/sms-queue", "/api/v1/staff/notifications/sms-queue", None, super_token, coord_token),
        ("GET", "/api/v1/staff/notifications/hod-directory", "/api/v1/staff/notifications/hod-directory", None, super_token, principal_token),
        ("PUT", "/api/v1/staff/notifications/hod-directory", "/api/v1/staff/notifications/hod-directory", {"venues": []}, super_token, principal_token),
        ("POST", "/api/v1/staff/ai/ask", "/api/v1/staff/ai/ask", {"query": "Free slots today?"}, principal_token, finance_token),
        ("POST", "/api/v1/staff/ai/summarize", "/api/v1/staff/ai/summarize", {"scope": "day"}, principal_token, finance_token),
        # Any authenticated staff routes (no granular permission beyond staff identity)
        ("GET", "/api/v1/staff/notifications", "/api/v1/staff/notifications", None, coord_token, None),
        ("GET", "/api/v1/staff/notifications/unread-count", "/api/v1/staff/notifications/unread-count", None, coord_token, None),
        ("POST", "/api/v1/staff/notifications/read-all", "/api/v1/staff/notifications/read-all", None, coord_token, None),
        ("POST", "/api/v1/staff/notifications/{notification_id}/read", f"/api/v1/staff/notifications/{rand_id}/read", None, coord_token, None),
        ("POST", "/api/v1/staff/stream/token", "/api/v1/staff/stream/token", None, coord_token, None),
    ]

    app = create_app(test_settings)
    openapi_paths = app.openapi()["paths"]
    registered_staff = {
        (method.upper(), path)
        for path, methods_map in openapi_paths.items()
        if path.startswith("/api/v1/staff")
        and not path.startswith("/api/v1/staff/auth")
        and path not in {"/api/v1/staff/me", "/api/v1/staff/stream"}
        for method in methods_map
        if method.upper() not in {"HEAD", "OPTIONS", "PARAMETERS"}
    }
    tested_staff = {(method, template) for method, template, *_ in staff_cases}
    assert tested_staff == registered_staff

    for method, _template, path, body, allowed_tok, denied_tok in staff_cases:
        unauth = await api_client.request(method, path, json=body)
        assert unauth.status_code == 401, (method, path, unauth.text)

        renter_resp = await api_client.request(
            method, path, json=body, headers={"Authorization": f"Bearer {renter_token}"}
        )
        assert renter_resp.status_code == 403, (method, path, renter_resp.text)

        if denied_tok is not None:
            denied_resp = await api_client.request(
                method, path, json=body, headers={"Authorization": f"Bearer {denied_tok}"}
            )
            assert denied_resp.status_code == 403, (method, path, denied_resp.text)

        allowed_resp = await api_client.request(
            method, path, json=body, headers={"Authorization": f"Bearer {allowed_tok}"}
        )
        assert allowed_resp.status_code not in {401, 403}, (method, path, allowed_resp.text)
        assert allowed_resp.status_code < 500, (method, path, allowed_resp.status_code, allowed_resp.text)

    for denied_tok in (principal_token, coord_token, finance_token):
        r_get = await api_client.get(
            "/api/v1/staff/notifications/hod-directory",
            headers={"Authorization": f"Bearer {denied_tok}"},
        )
        assert r_get.status_code == 403, r_get.text
        r_put = await api_client.put(
            "/api/v1/staff/notifications/hod-directory",
            json={"venues": []},
            headers={"Authorization": f"Bearer {denied_tok}"},
        )
        assert r_put.status_code == 403, r_put.text

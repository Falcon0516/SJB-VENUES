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

    super_token = await _staff_token(api_client, "super@sjbit.local", "SjbSuper@2026!")
    finance_token = await _staff_token(api_client, "finance@sjbit.local", "SjbFinance@2026!")
    principal_token = await _staff_token(api_client, "principal@sjbit.local", "SjbPrincipal@2026!")

    roles_resp = await api_client.get(
        "/api/v1/admin/roles",
        headers={"Authorization": f"Bearer {super_token}"},
    )
    assert roles_resp.status_code == 200
    role_by_name = {r["name"]: r for r in roles_resp.json()["roles"]}
    finance_role_id = role_by_name[StaffRoleName.FINANCE.value]["id"]

    random_user_id = str(uuid.uuid4())

    # Map every protected staff/admin route to a concrete test invocation and a role that lacks its permission
    route_cases: list[tuple[str, str, dict | None, str, str]] = [
        ("GET", "/api/v1/staff/me", None, principal_token, renter_token),
        ("GET", "/api/v1/admin/roles", None, super_token, finance_token),
        ("GET", "/api/v1/admin/permissions", None, super_token, finance_token),
        (
            "PUT",
            f"/api/v1/admin/roles/{finance_role_id}/permissions",
            {"permissions": role_by_name[StaffRoleName.FINANCE.value]["permissions"]},
            super_token,
            finance_token,
        ),
        ("GET", "/api/v1/admin/audit", None, principal_token, finance_token),
        ("GET", "/api/v1/admin/settings", None, super_token, finance_token),
        ("GET", "/api/v1/admin/settings/booking.hold_minutes", None, super_token, finance_token),
        (
            "PUT",
            "/api/v1/admin/settings/booking.hold_minutes",
            {"value": 20},
            super_token,
            principal_token,
        ),
        (
            "PUT",
            "/api/v1/admin/settings/cancellation.tiers",
            {
                "value": {
                    "tiers": [{"min_hours_before": 48, "refund_percent": 100}],
                    "applies_to": ["rental"],
                    "non_refundable_fees_paise": 0,
                    "staff_initiated_refund_percent": 100,
                    "institute_priority_refund_percent": 100,
                    "reschedule": {"allowed": True, "min_hours_before": 48, "max_times": 1, "fee_paise": 0},
                }
            },
            super_token,
            finance_token,
        ),
        ("GET", "/api/v1/admin/settings/booking.hold_minutes/versions", None, super_token, finance_token),
        (
            "POST",
            "/api/v1/admin/settings/booking.hold_minutes/restore/1",
            None,
            super_token,
            principal_token,
        ),
        (
            "POST",
            f"/api/v1/admin/users/{random_user_id}/revoke-sessions",
            None,
            super_token,
            finance_token,
        ),
    ]

    # Assert our test matrix covers every staff/admin route registered on the FastAPI app
    app = create_app(test_settings)
    openapi_paths = app.openapi()["paths"]
    registered_protected = {
        (method.upper(), path)
        for path, methods_map in openapi_paths.items()
        if path.startswith("/api/v1/admin") or path == "/api/v1/staff/me"
        for method in methods_map
        if method.upper() not in {"HEAD", "OPTIONS", "PARAMETERS"}
    }
    tested_routes = {
        (
            m,
            p.replace(finance_role_id, "{role_id}")
            .replace(random_user_id, "{user_id}")
            .replace("booking.hold_minutes", "{key}")
            .replace("cancellation.tiers", "{key}")
            .replace("/restore/1", "/restore/{version}"),
        )
        for m, p, *_ in route_cases
    }
    assert tested_routes == registered_protected

    for method, path, body, allowed_tok, denied_tok in route_cases:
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

        # 4. Authorised role -> NOT 401/403 (either 200 or 404 for random user_id)
        allowed_resp = await api_client.request(
            method, path, json=body, headers={"Authorization": f"Bearer {allowed_tok}"}
        )
        assert allowed_resp.status_code in {200, 404}, (method, path, allowed_resp.text)


async def test_role_permission_matrix_update_takes_effect_immediately(
    api_client: AsyncClient,
) -> None:
    super_token = await _staff_token(api_client, "super@sjbit.local", "SjbSuper@2026!")
    finance_token = await _staff_token(api_client, "finance@sjbit.local", "SjbFinance@2026!")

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

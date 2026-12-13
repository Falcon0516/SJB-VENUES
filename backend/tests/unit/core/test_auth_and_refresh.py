"""Integration tests for renter & staff authentication, 2FA, session revocation, and refresh reuse."""

import re

import pyotp
from httpx import AsyncClient
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.enums import ErrorCode
from app.core.models.auth import RefreshToken, User
from app.core.seed import deterministic_dev_totp_secret


async def test_renter_dev_firebase_google_and_phone(api_client: AsyncClient) -> None:
    # Dev token issuance + exchange for Google
    tok_resp = await api_client.post(
        "/api/v1/auth/dev/firebase-token",
        json={"provider": "google", "identifier": "new.renter@example.com"},
    )
    assert tok_resp.status_code == 200
    id_token = tok_resp.json()["id_token"]
    assert id_token.startswith("dev:google:new.renter@example.com:")

    auth_resp = await api_client.post(
        "/api/v1/auth/firebase",
        json={"id_token": id_token, "renter_type": "external_organisation"},
    )
    assert auth_resp.status_code == 200
    data = auth_resp.json()
    assert data["user"]["email"] == "new.renter@example.com"
    assert data["user"]["renter_type"] == "external_organisation"
    assert data["access_token"]
    assert data["refresh_token"]

    # Phone dev token exchange
    phone_tok = (
        await api_client.post(
            "/api/v1/auth/dev/firebase-token",
            json={"provider": "phone", "identifier": "+919811112222"},
        )
    ).json()["id_token"]
    phone_auth = await api_client.post("/api/v1/auth/firebase", json={"id_token": phone_tok})
    assert phone_auth.status_code == 200
    assert phone_auth.json()["user"]["phone"] == "+919811112222"


async def test_email_otp_cooldown_verify_and_password_login(
    api_client: AsyncClient,
    fake_adapters,
) -> None:
    req1 = await api_client.post(
        "/api/v1/auth/email/request-otp",
        json={"email": "otp.user@example.com"},
    )
    assert req1.status_code == 200
    assert len(fake_adapters.email.sent) == 1
    body = fake_adapters.email.sent[-1]["body_text"]
    match = re.search(r"(\d{6})", body)
    assert match is not None
    code = match.group(1)

    # Resend within 30s triggers RATE_LIMITED
    req2 = await api_client.post(
        "/api/v1/auth/email/request-otp",
        json={"email": "otp.user@example.com"},
    )
    assert req2.status_code == 429
    assert req2.json()["code"] == ErrorCode.RATE_LIMITED

    # Wrong code fails with OTP_INVALID
    bad_verify = await api_client.post(
        "/api/v1/auth/email/verify-otp",
        json={"email": "otp.user@example.com", "code": "000001"},
    )
    assert bad_verify.status_code == 400
    assert bad_verify.json()["code"] == ErrorCode.OTP_INVALID

    # Correct code verifies and issues session
    ok_verify = await api_client.post(
        "/api/v1/auth/email/verify-otp",
        json={"email": "otp.user@example.com", "code": code, "name": "OTP User"},
    )
    assert ok_verify.status_code == 200
    access_token = ok_verify.json()["access_token"]
    assert ok_verify.json()["needs_password_setup"] is True

    # Set password and sign in via password
    set_pw = await api_client.post(
        "/api/v1/auth/password/set",
        json={"new_password": "RenterPass@2026"},
        headers={"Authorization": f"Bearer {access_token}"},
    )
    assert set_pw.status_code == 200

    pw_login = await api_client.post(
        "/api/v1/auth/login",
        json={"identifier": "otp.user@example.com", "password": "RenterPass@2026"},
    )
    assert pw_login.status_code == 200
    assert pw_login.json()["needs_password_setup"] is False


async def test_phone_otp_demo_bypass_for_seeded_accounts_only(
    api_client: AsyncClient,
) -> None:
    # Seeded demo phone accepts 123456 in APP_ENV=local
    demo_ok = await api_client.post(
        "/api/v1/auth/phone/verify-otp",
        json={"phone": "+919900000001", "code": "123456"},
    )
    assert demo_ok.status_code == 200
    assert demo_ok.json()["user"]["email"] == "renter.org@example.com"

    # Non-demo phone does NOT bypass with 123456
    non_demo = await api_client.post(
        "/api/v1/auth/phone/verify-otp",
        json={"phone": "+919999888877", "code": "123456"},
    )
    assert non_demo.status_code == 400
    assert non_demo.json()["code"] == ErrorCode.OTP_EXPIRED


async def test_refresh_token_rotation_and_reuse_detection_revokes_family(
    api_client: AsyncClient,
    seeded_db: AsyncSession,
) -> None:
    user = (
        await seeded_db.execute(select(User).where(User.email == "renter.org@example.com"))
    ).scalar_one()
    existing_token_ids = set(
        (
            await seeded_db.execute(
                select(RefreshToken.id).where(RefreshToken.user_id == user.id)
            )
        )
        .scalars()
        .all()
    )

    login = await api_client.post(
        "/api/v1/auth/login",
        json={"identifier": "renter.org@example.com", "password": "SjbRenter@2026!"},
    )
    assert login.status_code == 200
    refresh_1 = login.json()["refresh_token"]

    issued_after_login = (
        await seeded_db.execute(select(RefreshToken).where(RefreshToken.user_id == user.id))
    ).scalars().all()
    new_login_tokens = [t for t in issued_after_login if t.id not in existing_token_ids]
    assert len(new_login_tokens) == 1
    tested_family_id = new_login_tokens[0].family_id

    # First rotation succeeds and yields refresh_2
    rot_1 = await api_client.post(
        "/api/v1/auth/refresh",
        json={"refresh_token": refresh_1},
    )
    assert rot_1.status_code == 200
    refresh_2 = rot_1.json()["refresh_token"]
    assert refresh_2 != refresh_1

    # Reusing refresh_1 triggers reuse detection -> 401 and revokes entire family (incl. refresh_2)
    reuse = await api_client.post(
        "/api/v1/auth/refresh",
        json={"refresh_token": refresh_1},
    )
    assert reuse.status_code == 401
    assert reuse.json()["code"] == ErrorCode.UNAUTHENTICATED

    # Now refresh_2 must ALSO be rejected because the whole family was revoked
    after_revoke = await api_client.post(
        "/api/v1/auth/refresh",
        json={"refresh_token": refresh_2},
    )
    assert after_revoke.status_code == 401

    family_tokens = (
        await seeded_db.execute(
            select(RefreshToken).where(RefreshToken.family_id == tested_family_id)
        )
    ).scalars().all()
    assert len(family_tokens) == 2
    assert all(t.revoked_at is not None for t in family_tokens)


async def test_blocked_user_receives_account_blocked(
    api_client: AsyncClient,
    seeded_db: AsyncSession,
) -> None:
    user = (
        await seeded_db.execute(select(User).where(User.email == "renter.person@example.com"))
    ).scalar_one()
    user.is_blocked = True
    await seeded_db.commit()

    resp = await api_client.post(
        "/api/v1/auth/login",
        json={"identifier": "renter.person@example.com", "password": "SjbRenter@2026!"},
    )
    assert resp.status_code == 403
    assert resp.json()["code"] == ErrorCode.ACCOUNT_BLOCKED


async def test_staff_2fa_pyotp_email_bypass_and_session_revocation(
    api_client: AsyncClient,
    seeded_db: AsyncSession,
    fake_adapters,
) -> None:
    # Step 1: staff login returns two_factor_required + temp_token
    login = await api_client.post(
        "/api/v1/staff/auth/login",
        json={"email": "principal@sjbit.edu.in", "password": "SjbPrincipal@2026!"},
    )
    assert login.status_code == 200
    body = login.json()
    assert body["two_factor_required"] is True
    temp_token = body["temp_token"]

    # Presenting temp_token as Bearer token raises TWO_FACTOR_REQUIRED
    premature = await api_client.get(
        "/api/v1/staff/me",
        headers={"Authorization": f"Bearer {temp_token}"},
    )
    assert premature.status_code == 401
    assert premature.json()["code"] == ErrorCode.TWO_FACTOR_REQUIRED

    # Step 2a: verify with real TOTP secret
    totp_code = pyotp.TOTP(deterministic_dev_totp_secret("principal@sjbit.edu.in")).now()
    verify = await api_client.post(
        "/api/v1/staff/auth/2fa/verify",
        json={"temp_token": temp_token, "code": totp_code},
    )
    assert verify.status_code == 200
    admin_access = verify.json()["access_token"]

    # Verify /staff/me succeeds
    me_ok = await api_client.get(
        "/api/v1/staff/me",
        headers={"Authorization": f"Bearer {admin_access}"},
    )
    assert me_ok.status_code == 200

    # Enroll TOTP + confirm returns recovery codes and works via /2fa/verify
    enroll = await api_client.post(
        "/api/v1/staff/auth/totp/enroll",
        headers={"Authorization": f"Bearer {admin_access}"},
    )
    assert enroll.status_code == 200
    new_secret = enroll.json()["secret"]
    confirm = await api_client.post(
        "/api/v1/staff/auth/totp/confirm",
        json={"code": pyotp.TOTP(new_secret).now()},
        headers={"Authorization": f"Bearer {admin_access}"},
    )
    assert confirm.status_code == 200
    recovery_codes = confirm.json()["recovery_codes"]
    assert len(recovery_codes) == 8

    # Login again and verify using a one-time recovery code
    login_2 = await api_client.post(
        "/api/v1/staff/auth/login",
        json={"email": "principal@sjbit.edu.in", "password": "SjbPrincipal@2026!"},
    )
    rec_verify = await api_client.post(
        "/api/v1/staff/auth/2fa/verify",
        json={"temp_token": login_2.json()["temp_token"], "code": recovery_codes[0]},
    )
    assert rec_verify.status_code == 200

    # Super Admin revokes principal@sjbit.edu.in sessions; existing access token fails immediately!
    super_login = await api_client.post(
        "/api/v1/staff/auth/login",
        json={"email": "super@sjbit.edu.in", "password": "SjbSuper@2026!"},
    )
    super_verify = await api_client.post(
        "/api/v1/staff/auth/2fa/verify",
        json={"temp_token": super_login.json()["temp_token"], "code": "000000"},
    )
    super_access = super_verify.json()["access_token"]

    admin_user = (
        await seeded_db.execute(select(User).where(User.email == "principal@sjbit.edu.in"))
    ).scalar_one()
    revoke = await api_client.post(
        f"/api/v1/admin/users/{admin_user.id}/revoke-sessions",
        headers={"Authorization": f"Bearer {super_access}"},
    )
    assert revoke.status_code == 200

    me_revoked = await api_client.get(
        "/api/v1/staff/me",
        headers={"Authorization": f"Bearer {admin_access}"},
    )
    assert me_revoked.status_code == 401
    assert me_revoked.json()["code"] == ErrorCode.UNAUTHENTICATED

    # Re-authenticating immediately within the same second yields a valid new access token
    re_login = await api_client.post(
        "/api/v1/staff/auth/login",
        json={"email": "principal@sjbit.edu.in", "password": "SjbPrincipal@2026!"},
    )
    re_verify = await api_client.post(
        "/api/v1/staff/auth/2fa/verify",
        json={"temp_token": re_login.json()["temp_token"], "code": "000000"},
    )
    assert re_verify.status_code == 200
    me_after_relogin = await api_client.get(
        "/api/v1/staff/me",
        headers={"Authorization": f"Bearer {re_verify.json()['access_token']}"},
    )
    assert me_after_relogin.status_code == 200


async def test_staff_cannot_bypass_2fa_via_renter_auth_endpoints(
    api_client: AsyncClient,
    fake_adapters,
) -> None:
    # 1. Dev firebase token for staff email is rejected by /auth/firebase
    tok_resp = await api_client.post(
        "/api/v1/auth/dev/firebase-token",
        json={"provider": "google", "identifier": "principal@sjbit.edu.in"},
    )
    assert tok_resp.status_code == 200
    fb_exchange = await api_client.post(
        "/api/v1/auth/firebase",
        json={"id_token": tok_resp.json()["id_token"]},
    )
    assert fb_exchange.status_code == 403
    assert fb_exchange.json()["code"] == ErrorCode.FORBIDDEN

    # 2. Email OTP verify for staff email is rejected
    otp_req = await api_client.post(
        "/api/v1/auth/email/request-otp",
        json={"email": "principal@sjbit.edu.in"},
    )
    assert otp_req.status_code == 200
    match = re.search(r"(\d{6})", fake_adapters.email.sent[-1]["body_text"])
    assert match is not None
    otp_verify = await api_client.post(
        "/api/v1/auth/email/verify-otp",
        json={"email": "principal@sjbit.edu.in", "code": match.group(1)},
    )
    assert otp_verify.status_code == 403
    assert otp_verify.json()["code"] == ErrorCode.FORBIDDEN


async def test_logout_revoke_all_invalidates_access_and_refresh_tokens(
    api_client: AsyncClient,
) -> None:
    login = await api_client.post(
        "/api/v1/auth/login",
        json={"identifier": "renter.org@example.com", "password": "SjbRenter@2026!"},
    )
    assert login.status_code == 200
    access_tok = login.json()["access_token"]
    refresh_tok = login.json()["refresh_token"]

    out = await api_client.post(
        "/api/v1/auth/logout",
        json={"revoke_all": True},
        headers={"Authorization": f"Bearer {access_tok}"},
    )
    assert out.status_code == 200

    # Refresh token must be revoked
    ref = await api_client.post(
        "/api/v1/auth/refresh",
        json={"refresh_token": refresh_tok},
    )
    assert ref.status_code == 401

    # Old access token must also be rejected
    pw_set = await api_client.post(
        "/api/v1/auth/password/set",
        json={"new_password": "AnotherPass@2026"},
        headers={"Authorization": f"Bearer {access_tok}"},
    )
    assert pw_set.status_code == 401
    assert pw_set.json()["code"] == ErrorCode.UNAUTHENTICATED


async def test_phone_otp_request_verify_and_single_family_logout(
    api_client: AsyncClient,
    fake_adapters,
) -> None:
    req = await api_client.post(
        "/api/v1/auth/phone/request-otp",
        json={"phone": "+919822223333"},
    )
    assert req.status_code == 200
    sms_body = fake_adapters.sms.sent_messages[-1]["message"]
    assert sms_body is not None
    match = re.search(r"(\d{6})", sms_body)
    assert match is not None

    verify = await api_client.post(
        "/api/v1/auth/phone/verify-otp",
        json={"phone": "+919822223333", "code": match.group(1), "name": "Phone User"},
    )
    assert verify.status_code == 200
    refresh_tok = verify.json()["refresh_token"]

    out = await api_client.post(
        "/api/v1/auth/logout",
        json={"refresh_token": refresh_tok},
    )
    assert out.status_code == 200

    ref = await api_client.post(
        "/api/v1/auth/refresh",
        json={"refresh_token": refresh_tok},
    )
    assert ref.status_code == 401


async def test_staff_email_2fa_password_reset_and_lockout(
    api_client: AsyncClient,
    fake_adapters,
) -> None:
    # Staff login -> request email 2FA code -> verify with email code
    login = await api_client.post(
        "/api/v1/staff/auth/login",
        json={"email": "finance@sjbit.edu.in", "password": "SjbFinance@2026!"},
    )
    assert login.status_code == 200
    temp_token = login.json()["temp_token"]

    req_email = await api_client.post(
        "/api/v1/staff/auth/2fa/request-email-code",
        json={"temp_token": temp_token},
    )
    assert req_email.status_code == 200
    email_match = re.search(r"(\d{6})", fake_adapters.email.sent[-1]["body_text"])
    assert email_match is not None

    verify = await api_client.post(
        "/api/v1/staff/auth/2fa/verify",
        json={"temp_token": temp_token, "code": email_match.group(1)},
    )
    assert verify.status_code == 200

    # Password reset flow
    reset_req = await api_client.post(
        "/api/v1/staff/auth/password-reset/request",
        json={"email": "finance@sjbit.edu.in"},
    )
    assert reset_req.status_code == 200
    reset_match = re.search(r"(\d{6})", fake_adapters.email.sent[-1]["body_text"])
    assert reset_match is not None

    reset_confirm = await api_client.post(
        "/api/v1/staff/auth/password-reset/confirm",
        json={
            "email": "finance@sjbit.edu.in",
            "code": reset_match.group(1),
            "new_password": "SjbFinanceNew@2026!",
        },
    )
    assert reset_confirm.status_code == 200

    # Wrong password 5 times locks the account -> 429 RATE_LIMITED
    for _ in range(5):
        bad = await api_client.post(
            "/api/v1/staff/auth/login",
            json={"email": "finance@sjbit.edu.in", "password": "WrongPassword!"},
        )
        assert bad.status_code == 401
    locked = await api_client.post(
        "/api/v1/staff/auth/login",
        json={"email": "finance@sjbit.edu.in", "password": "SjbFinanceNew@2026!"},
    )
    assert locked.status_code == 429
    assert locked.json()["code"] == ErrorCode.RATE_LIMITED


async def test_multi_app_session_boundaries_and_refresh_app_scope(
    api_client: AsyncClient,
) -> None:
    # Obtain renter session
    renter_login = await api_client.post(
        "/api/v1/auth/login",
        json={"identifier": "renter.org@example.com", "password": "SjbRenter@2026!"},
    )
    assert renter_login.status_code == 200
    renter_refresh = renter_login.json()["refresh_token"]

    # Obtain staff session
    staff_login = await api_client.post(
        "/api/v1/staff/auth/login",
        json={"email": "principal@sjbit.edu.in", "password": "SjbPrincipal@2026!"},
    )
    assert staff_login.status_code == 200
    staff_verify = await api_client.post(
        "/api/v1/staff/auth/2fa/verify",
        json={"temp_token": staff_login.json()["temp_token"], "code": "000000"},
    )
    assert staff_verify.status_code == 200
    staff_access = staff_verify.json()["access_token"]
    staff_refresh = staff_verify.json()["refresh_token"]

    # 1. Staff access token is rejected with 403 FORBIDDEN on renter-only routes
    staff_hdrs = {"Authorization": f"Bearer {staff_access}"}
    for method, path in (
        ("GET", "/api/v1/me/profile"),
        ("GET", "/api/v1/me/documents"),
        ("GET", "/api/v1/me/notifications"),
        ("GET", "/api/v1/me/payments"),
        ("GET", "/api/v1/me/favourites"),
        ("GET", "/api/v1/bookings"),
    ):
        resp = await api_client.request(method, path, headers=staff_hdrs)
        assert resp.status_code == 403, (method, path, resp.text)
        assert resp.json()["code"] == ErrorCode.FORBIDDEN

    # 2. Cross-app refresh blocked with 403 WITHOUT rotating/revoking the real token
    staff_in_renter = await api_client.post(
        "/api/v1/auth/refresh",
        json={"refresh_token": staff_refresh, "app_scope": "renter"},
    )
    assert staff_in_renter.status_code == 403
    assert staff_in_renter.json()["code"] == ErrorCode.FORBIDDEN

    # Staff token still works with app_scope="staff"
    staff_ok = await api_client.post(
        "/api/v1/auth/refresh",
        json={"refresh_token": staff_refresh, "app_scope": "staff"},
    )
    assert staff_ok.status_code == 200
    assert staff_ok.json()["user"]["role_type"] == "staff"

    # Renter refresh token blocked in staff console WITHOUT revoking renter session
    renter_in_staff = await api_client.post(
        "/api/v1/auth/refresh",
        json={"refresh_token": renter_refresh, "app_scope": "staff"},
    )
    assert renter_in_staff.status_code == 403
    assert renter_in_staff.json()["code"] == ErrorCode.FORBIDDEN

    renter_ok = await api_client.post(
        "/api/v1/auth/refresh",
        json={"refresh_token": renter_refresh, "app_scope": "renter"},
    )
    assert renter_ok.status_code == 200
    assert renter_ok.json()["user"]["role_type"] == "renter"


async def test_phone_otp_password_set_alias_and_local_phone_login(
    api_client: AsyncClient,
    fake_adapters,
) -> None:
    req = await api_client.post(
        "/api/v1/auth/phone/request-otp",
        json={"phone": "+919822224444"},
    )
    assert req.status_code == 200
    sms_body = fake_adapters.sms.sent_messages[-1]["message"]
    assert sms_body is not None
    match = re.search(r"(\d{6})", sms_body)
    assert match is not None

    verify = await api_client.post(
        "/api/v1/auth/phone/verify-otp",
        json={"phone": "+919822224444", "code": match.group(1), "name": "Ekta"},
    )
    assert verify.status_code == 200
    access_token = verify.json()["access_token"]
    assert verify.json()["needs_password_setup"] is True

    # Accepts both legacy "password" alias and canonical "new_password"
    set_alias = await api_client.post(
        "/api/v1/auth/password/set",
        json={"password": "Ek8u7468@"},
        headers={"Authorization": f"Bearer {access_token}"},
    )
    assert set_alias.status_code == 200

    # Login succeeds using both normalized 10-digit phone and E.164 phone
    for ident in ("9822224444", "+919822224444"):
        login_res = await api_client.post(
            "/api/v1/auth/login",
            json={"identifier": ident, "password": "Ek8u7468@"},
        )
        assert login_res.status_code == 200
        assert login_res.json()["needs_password_setup"] is False

"""Tests for direct Google OAuth verification (ID token + web access token) and config endpoint."""

from datetime import UTC, datetime, timedelta
from typing import Any

import httpx
import jwt
import pytest
from cryptography.hazmat.primitives.asymmetric import rsa
from httpx import AsyncClient
from sqlalchemy.ext.asyncio import AsyncSession

from app.adapters import auth_provider
from app.adapters.auth_provider import GoogleOAuthVerifier
from app.core.config import Settings
from app.core.enums import ErrorCode, UserRoleType


def _generate_rsa_pair() -> tuple[rsa.RSAPrivateKey, rsa.RSAPublicKey]:
    priv = rsa.generate_private_key(public_exponent=65537, key_size=2048)
    return priv, priv.public_key()


class _FakeSigningKey:
    def __init__(self, key: Any) -> None:
        self.key = key


class _FakeJWKClient:
    def __init__(self, public_key: Any) -> None:
        self.public_key = public_key

    def get_signing_key_from_jwt(self, _token: str) -> _FakeSigningKey:
        return _FakeSigningKey(self.public_key)


def _mint_google_id_token(
    priv_key: rsa.RSAPrivateKey,
    *,
    aud: str,
    sub: str = "google_sub_1001",
    email: str = "organiser.google@example.com",
    email_verified: bool = True,
    iss: str = "https://accounts.google.com",
    exp_delta: timedelta = timedelta(minutes=15),
    name: str = "Google Organiser",
) -> str:
    now = datetime.now(UTC)
    payload = {
        "iss": iss,
        "aud": aud,
        "sub": sub,
        "email": email,
        "email_verified": email_verified,
        "name": name,
        "iat": int(now.timestamp()),
        "exp": int((now + exp_delta).timestamp()),
    }
    return str(jwt.encode(payload, priv_key, algorithm="RS256", headers={"kid": "test-kid-1"}))


async def test_google_oauth_config_endpoint_reflects_client_id(
    api_client: AsyncClient,
    test_settings: Settings,
) -> None:
    resp_off = await api_client.get("/api/v1/auth/google/config")
    assert resp_off.status_code == 200
    assert resp_off.json() == {"enabled": False, "client_id": None}

    test_settings.google_oauth_client_id = "123456-web.apps.googleusercontent.com"
    resp_on = await api_client.get("/api/v1/auth/google/config")
    assert resp_on.status_code == 200
    assert resp_on.json() == {
        "enabled": True,
        "client_id": "123456-web.apps.googleusercontent.com",
    }


async def test_google_oauth_id_token_exchange_creates_links_and_enforces_guards(
    api_client: AsyncClient,
    seeded_db: AsyncSession,
    test_settings: Settings,
    create_user_in_db: Any,
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    priv, pub = _generate_rsa_pair()
    client_id = "999999-testclient.apps.googleusercontent.com"
    verifier = GoogleOAuthVerifier(jwks_client=_FakeJWKClient(pub))  # type: ignore[arg-type]
    monkeypatch.setattr(auth_provider, "_default_google_verifier", verifier)

    # 1) Fails cleanly when GOOGLE_OAUTH_CLIENT_ID is unset
    sample_jwt = _mint_google_id_token(priv, aud=client_id)
    unconfigured = await api_client.post("/api/v1/auth/google", json={"id_token": sample_jwt})
    assert unconfigured.status_code == 503

    test_settings.google_oauth_client_id = client_id

    # 2) Valid RS256 ID token creates verified renter + links google sub
    ok_resp = await api_client.post(
        "/api/v1/auth/google",
        json={"id_token": sample_jwt, "renter_type": "external_organisation"},
    )
    assert ok_resp.status_code == 200
    session = ok_resp.json()
    assert session["user"]["email"] == "organiser.google@example.com"
    assert session["user"]["renter_type"] == "external_organisation"
    assert session["user"]["is_verified"] is True
    assert session["access_token"]
    created_user_id = session["user"]["id"]

    # 3) Second sign-in with same email reuses the same user row
    again_resp = await api_client.post("/api/v1/auth/google", json={"id_token": sample_jwt})
    assert again_resp.status_code == 200
    assert again_resp.json()["user"]["id"] == created_user_id

    # 4) Rejects wrong audience, wrong signature, expired token, unverified email
    wrong_aud = _mint_google_id_token(priv, aud="other-app.apps.googleusercontent.com")
    assert (await api_client.post("/api/v1/auth/google", json={"id_token": wrong_aud})).status_code == 401

    other_priv, _ = _generate_rsa_pair()
    bad_sig = _mint_google_id_token(other_priv, aud=client_id)
    assert (await api_client.post("/api/v1/auth/google", json={"id_token": bad_sig})).status_code == 401

    expired = _mint_google_id_token(priv, aud=client_id, exp_delta=timedelta(minutes=-5))
    assert (await api_client.post("/api/v1/auth/google", json={"id_token": expired})).status_code == 401

    unverified = _mint_google_id_token(priv, aud=client_id, email_verified=False)
    assert (await api_client.post("/api/v1/auth/google", json={"id_token": unverified})).status_code == 401

    # 5) Staff accounts and blocked renters are denied
    staff = await create_user_in_db(
        email="staff.oauth@sjbit.edu.in",
        role_type=UserRoleType.STAFF.value,
    )
    staff_tok = _mint_google_id_token(priv, aud=client_id, sub="sub_staff", email=staff.email)
    staff_resp = await api_client.post("/api/v1/auth/google", json={"id_token": staff_tok})
    assert staff_resp.status_code == 403
    assert staff_resp.json()["code"] == ErrorCode.FORBIDDEN

    blocked = await create_user_in_db(email="blocked.oauth@example.com", is_blocked=True)
    blocked_tok = _mint_google_id_token(priv, aud=client_id, sub="sub_blk", email=blocked.email)
    blk_resp = await api_client.post("/api/v1/auth/google", json={"id_token": blocked_tok})
    assert blk_resp.status_code == 403
    assert blk_resp.json()["code"] == ErrorCode.ACCOUNT_BLOCKED
    _ = seeded_db


async def test_google_oauth_web_access_token_verification(
    api_client: AsyncClient,
    test_settings: Settings,
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    client_id = "888888-web.apps.googleusercontent.com"
    test_settings.google_oauth_client_ids = [client_id]

    def _mock_handler(request: httpx.Request) -> httpx.Response:
        if "tokeninfo" in request.url.path:
            tok = request.url.params.get("access_token")
            if tok == "ya29.valid-web-token":
                return httpx.Response(
                    200,
                    json={
                        "aud": client_id,
                        "sub": "web_google_sub_42",
                        "email": "web.user@example.com",
                        "email_verified": "true",
                    },
                )
            if tok == "ya29.other-audience":
                return httpx.Response(
                    200,
                    json={
                        "aud": "evil-app.apps.googleusercontent.com",
                        "sub": "web_google_sub_99",
                        "email": "other@example.com",
                        "email_verified": "true",
                    },
                )
            return httpx.Response(400, json={"error": "invalid_token"})
        if "userinfo" in request.url.path:
            return httpx.Response(
                200,
                json={"sub": "web_google_sub_42", "email": "web.user@example.com", "name": "Web Renter"},
            )
        return httpx.Response(404)

    verifier = GoogleOAuthVerifier(transport=httpx.MockTransport(_mock_handler))
    monkeypatch.setattr(auth_provider, "_default_google_verifier", verifier)

    ok_resp = await api_client.post(
        "/api/v1/auth/google",
        json={"access_token": "ya29.valid-web-token"},
    )
    assert ok_resp.status_code == 200
    body = ok_resp.json()
    assert body["user"]["email"] == "web.user@example.com"
    assert body["user"]["name"] == "Web Renter"

    bad_aud = await api_client.post(
        "/api/v1/auth/google",
        json={"access_token": "ya29.other-audience"},
    )
    assert bad_aud.status_code == 401

    bad_tok = await api_client.post(
        "/api/v1/auth/google",
        json={"access_token": "ya29.revoked-or-bad"},
    )
    assert bad_tok.status_code == 401

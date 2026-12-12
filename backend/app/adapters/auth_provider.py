"""Authentication provider adapter: Dev signed tokens vs Firebase Auth."""

import asyncio
import hashlib
import hmac
import json
from abc import ABC, abstractmethod
from dataclasses import dataclass
from typing import Any

import httpx
import jwt
from fastapi import status

from app.core.config import Settings
from app.core.enums import AuthMode, ErrorCode
from app.core.errors import AppError


@dataclass(slots=True)
class VerifiedExternalIdentity:
    uid: str
    provider: str  # "google" | "phone"
    email: str | None = None
    phone: str | None = None
    name: str | None = None
    email_verified: bool = False


class AuthProviderAdapter(ABC):
    @abstractmethod
    async def verify_id_token(self, id_token: str) -> VerifiedExternalIdentity:
        """Verify an external identity token and return normalized identity claims."""


class DevAuthProvider(AuthProviderAdapter):
    """Offline dev auth adapter accepting HMAC-signed `dev:<provider>:<identifier>:<sig>` tokens."""

    def __init__(self, secret_key: str) -> None:
        self._secret = secret_key.encode("utf-8")

    def sign_dev_token(self, provider: str, identifier: str) -> str:
        clean_provider = provider.strip().lower()
        clean_id = identifier.strip()
        if clean_provider not in {"google", "phone"}:
            raise AppError(
                ErrorCode.VALIDATION_ERROR,
                "Dev auth provider must be 'google' or 'phone'.",
                status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            )
        msg = f"{clean_provider}:{clean_id}".encode()
        sig = hmac.new(self._secret, msg, hashlib.sha256).hexdigest()[:24]
        return f"dev:{clean_provider}:{clean_id}:{sig}"

    async def verify_id_token(self, id_token: str) -> VerifiedExternalIdentity:
        parts = id_token.split(":")
        if len(parts) < 4 or parts[0] != "dev":
            raise AppError(
                ErrorCode.UNAUTHENTICATED,
                "Invalid dev Firebase token format. Request one via POST /api/v1/auth/dev/firebase-token.",
                status_code=status.HTTP_401_UNAUTHORIZED,
            )
        provider = parts[1].strip().lower()
        sig = parts[-1].strip()
        identifier = ":".join(parts[2:-1]).strip()
        expected_sig = hmac.new(
            self._secret, f"{provider}:{identifier}".encode(), hashlib.sha256
        ).hexdigest()[:24]
        if not hmac.compare_digest(sig, expected_sig) or not identifier:
            raise AppError(
                ErrorCode.UNAUTHENTICATED,
                "Invalid dev Firebase token signature.",
                status_code=status.HTTP_401_UNAUTHORIZED,
            )

        if provider == "google":
            return VerifiedExternalIdentity(
                uid=f"dev-google-{hashlib.sha256(identifier.encode()).hexdigest()[:16]}",
                provider="google",
                email=identifier.lower(),
                name=identifier.split("@")[0].replace(".", " ").title(),
                email_verified=True,
            )
        if provider == "phone":
            return VerifiedExternalIdentity(
                uid=f"dev-phone-{hashlib.sha256(identifier.encode()).hexdigest()[:16]}",
                provider="phone",
                phone=identifier,
                name="Renter",
                email_verified=False,
            )
        raise AppError(
            ErrorCode.UNAUTHENTICATED,
            "Unsupported dev auth provider.",
            status_code=status.HTTP_401_UNAUTHORIZED,
        )


class FirebaseAuthProvider(AuthProviderAdapter):
    """Production Firebase Admin ID token verifier."""

    def __init__(self, settings: Settings) -> None:
        self.settings = settings
        self._app_initialized = False

    def _ensure_app(self) -> None:
        if self._app_initialized:
            return
        import firebase_admin
        from firebase_admin import credentials

        if not firebase_admin._apps:
            if self.settings.firebase_credentials_json:
                cred_dict = json.loads(self.settings.firebase_credentials_json)
                cred = credentials.Certificate(cred_dict)
                firebase_admin.initialize_app(cred)
            else:
                firebase_admin.initialize_app(
                    options={"projectId": self.settings.firebase_project_id or None}
                )
        self._app_initialized = True

    async def verify_id_token(self, id_token: str) -> VerifiedExternalIdentity:
        import asyncio

        from firebase_admin import auth as fb_auth

        self._ensure_app()
        try:
            decoded = await asyncio.to_thread(fb_auth.verify_id_token, id_token)
        except Exception as exc:
            raise AppError(
                ErrorCode.UNAUTHENTICATED,
                "Firebase ID token verification failed.",
                status_code=status.HTTP_401_UNAUTHORIZED,
            ) from exc

        sign_in_provider = str(decoded.get("firebase", {}).get("sign_in_provider", "google"))
        provider = "phone" if sign_in_provider == "phone" else "google"
        return VerifiedExternalIdentity(
            uid=str(decoded["uid"]),
            provider=provider,
            email=decoded.get("email"),
            phone=decoded.get("phone_number"),
            name=decoded.get("name"),
            email_verified=bool(decoded.get("email_verified", False)),
        )


_GOOGLE_JWKS_URL = "https://www.googleapis.com/oauth2/v3/certs"
_GOOGLE_TOKENINFO_URL = "https://oauth2.googleapis.com/tokeninfo"
_GOOGLE_USERINFO_URL = "https://openidconnect.googleapis.com/v1/userinfo"
_GOOGLE_ISSUERS = ("accounts.google.com", "https://accounts.google.com")
_DEFAULT_GOOGLE_TIMEOUT_SECONDS = 10.0


class GoogleOAuthVerifier:
    """Direct Google OAuth token verifier (ID token via JWKS or web access_token via tokeninfo)."""

    def __init__(
        self,
        *,
        jwks_client: jwt.PyJWKClient | None = None,
        timeout_seconds: float = _DEFAULT_GOOGLE_TIMEOUT_SECONDS,
        transport: httpx.AsyncBaseTransport | None = None,
    ) -> None:
        self._jwks_client = jwks_client or jwt.PyJWKClient(
            _GOOGLE_JWKS_URL,
            cache_keys=True,
            lifespan=3600,
        )
        self._timeout_seconds = timeout_seconds
        self._transport = transport

    async def verify_id_token(
        self, id_token: str, allowed_client_ids: list[str]
    ) -> VerifiedExternalIdentity:
        """Verify a Google OpenID Connect ID token against Google's JWKS and client audiences."""
        if not allowed_client_ids:
            raise AppError(
                ErrorCode.SERVICE_UNAVAILABLE,
                "Google OAuth is not configured on the server.",
                status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            )

        def _decode_and_verify() -> dict[str, Any]:
            signing_key = self._jwks_client.get_signing_key_from_jwt(id_token)
            decoded = jwt.decode(
                id_token,
                signing_key.key,
                algorithms=["RS256"],
                audience=allowed_client_ids,
                options={"require": ["exp", "sub", "email"]},
            )
            return dict(decoded)

        try:
            claims = await asyncio.wait_for(
                asyncio.to_thread(_decode_and_verify),
                timeout=self._timeout_seconds,
            )
        except TimeoutError as exc:
            raise AppError(
                ErrorCode.SERVICE_UNAVAILABLE,
                "Google sign-in verification timed out. Please try again.",
                status_code=status.HTTP_504_GATEWAY_TIMEOUT,
            ) from exc
        except Exception as exc:
            raise AppError(
                ErrorCode.UNAUTHENTICATED,
                "Google ID token verification failed.",
                status_code=status.HTTP_401_UNAUTHORIZED,
            ) from exc

        issuer = str(claims.get("iss") or "")
        if issuer not in _GOOGLE_ISSUERS:
            raise AppError(
                ErrorCode.UNAUTHENTICATED,
                "Invalid Google token issuer.",
                status_code=status.HTTP_401_UNAUTHORIZED,
            )
        if not bool(claims.get("email_verified", False)):
            raise AppError(
                ErrorCode.UNAUTHENTICATED,
                "Google account email address must be verified.",
                status_code=status.HTTP_401_UNAUTHORIZED,
            )

        sub = str(claims.get("sub") or "").strip()
        email = str(claims.get("email") or "").strip().lower()
        if not sub or not email:
            raise AppError(
                ErrorCode.UNAUTHENTICATED,
                "Google token missing required identity claims.",
                status_code=status.HTTP_401_UNAUTHORIZED,
            )
        name = str(claims["name"]).strip() if claims.get("name") else None
        return VerifiedExternalIdentity(
            uid=f"google:{sub}",
            provider="google",
            email=email,
            name=name,
            email_verified=True,
        )

    async def verify_access_token(
        self, access_token: str, allowed_client_ids: list[str]
    ) -> VerifiedExternalIdentity:
        """Verify a Google OAuth2 web access token via tokeninfo audience + userinfo profile."""
        if not allowed_client_ids:
            raise AppError(
                ErrorCode.SERVICE_UNAVAILABLE,
                "Google OAuth is not configured on the server.",
                status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            )

        try:
            async with httpx.AsyncClient(
                timeout=self._timeout_seconds, transport=self._transport
            ) as client:
                info_resp = await client.get(
                    _GOOGLE_TOKENINFO_URL,
                    params={"access_token": access_token},
                )
                if info_resp.status_code != 200:
                    raise AppError(
                        ErrorCode.UNAUTHENTICATED,
                        "Google access token verification failed.",
                        status_code=status.HTTP_401_UNAUTHORIZED,
                    )
                token_info = info_resp.json()
                if not isinstance(token_info, dict):
                    raise AppError(
                        ErrorCode.UNAUTHENTICATED,
                        "Invalid Google tokeninfo payload.",
                        status_code=status.HTTP_401_UNAUTHORIZED,
                    )

                aud = str(token_info.get("aud") or token_info.get("azp") or "").strip()
                if aud not in allowed_client_ids:
                    raise AppError(
                        ErrorCode.UNAUTHENTICATED,
                        "Google access token audience does not match this application.",
                        status_code=status.HTTP_401_UNAUTHORIZED,
                    )
                if str(token_info.get("email_verified", "")).lower() != "true":
                    raise AppError(
                        ErrorCode.UNAUTHENTICATED,
                        "Google account email address must be verified.",
                        status_code=status.HTTP_401_UNAUTHORIZED,
                    )

                sub = str(token_info.get("sub") or "").strip()
                email = str(token_info.get("email") or "").strip().lower()
                name: str | None = None

                profile_resp = await client.get(
                    _GOOGLE_USERINFO_URL,
                    headers={"Authorization": f"Bearer {access_token}"},
                )
                if profile_resp.status_code == 200:
                    profile = profile_resp.json()
                    if isinstance(profile, dict):
                        sub = sub or str(profile.get("sub") or "").strip()
                        email = email or str(profile.get("email") or "").strip().lower()
                        raw_name = profile.get("name")
                        if isinstance(raw_name, str) and raw_name.strip():
                            name = raw_name.strip()
        except AppError:
            raise
        except httpx.TimeoutException as exc:
            raise AppError(
                ErrorCode.SERVICE_UNAVAILABLE,
                "Google sign-in verification timed out. Please try again.",
                status_code=status.HTTP_504_GATEWAY_TIMEOUT,
            ) from exc
        except Exception as exc:
            raise AppError(
                ErrorCode.UNAUTHENTICATED,
                "Google access token verification failed.",
                status_code=status.HTTP_401_UNAUTHORIZED,
            ) from exc

        if not sub or not email:
            raise AppError(
                ErrorCode.UNAUTHENTICATED,
                "Google account did not return verified email claims.",
                status_code=status.HTTP_401_UNAUTHORIZED,
            )

        return VerifiedExternalIdentity(
            uid=f"google:{sub}",
            provider="google",
            email=email,
            name=name,
            email_verified=True,
        )


_default_google_verifier: GoogleOAuthVerifier | None = None


def get_google_oauth_verifier() -> GoogleOAuthVerifier:
    """Return shared GoogleOAuthVerifier (caches JWKS keys across requests)."""
    global _default_google_verifier
    if _default_google_verifier is None:
        _default_google_verifier = GoogleOAuthVerifier()
    return _default_google_verifier


def build_auth_provider(settings: Settings) -> AuthProviderAdapter:
    if settings.auth_mode == AuthMode.DEV:
        return DevAuthProvider(settings.secret_key)
    return FirebaseAuthProvider(settings)

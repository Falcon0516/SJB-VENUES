"""Authentication provider adapter: Dev signed tokens vs Firebase Auth."""

import hashlib
import hmac
import json
from abc import ABC, abstractmethod
from dataclasses import dataclass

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


def build_auth_provider(settings: Settings) -> AuthProviderAdapter:
    if settings.auth_mode == AuthMode.DEV:
        return DevAuthProvider(settings.secret_key)
    return FirebaseAuthProvider(settings)

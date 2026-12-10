"""Adapter bundle factory selected by runtime configuration."""

from dataclasses import dataclass
from functools import lru_cache

from app.adapters.auth_provider import AuthProviderAdapter, build_auth_provider
from app.adapters.email import EmailAdapter, build_email_adapter
from app.adapters.llm import LLMAdapter, build_llm_adapter
from app.adapters.payment_provider import PaymentProviderAdapter, build_payment_provider
from app.adapters.push import PushAdapter, build_push_adapter
from app.adapters.sms import SMSAdapter, build_sms_adapter
from app.adapters.storage import StorageAdapter, build_storage_adapter
from app.core.config import get_settings


@dataclass(slots=True)
class AdapterRegistry:
    auth: AuthProviderAdapter
    payment: PaymentProviderAdapter
    sms: SMSAdapter
    email: EmailAdapter
    storage: StorageAdapter
    push: PushAdapter
    llm: LLMAdapter


@lru_cache(maxsize=1)
def get_adapters() -> AdapterRegistry:
    settings = get_settings()
    return AdapterRegistry(
        auth=build_auth_provider(settings),
        payment=build_payment_provider(settings),
        sms=build_sms_adapter(settings),
        email=build_email_adapter(settings),
        storage=build_storage_adapter(settings),
        push=build_push_adapter(settings),
        llm=build_llm_adapter(settings),
    )

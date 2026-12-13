"""LLM provider adapter for customiser parsing & explanation (none, Gemini, OpenAI, Grok, Groq, Anthropic)."""

from abc import ABC, abstractmethod
from dataclasses import dataclass

import httpx

from app.core.config import Settings
from app.core.enums import LLMProviderType


@dataclass(slots=True)
class LLMResponse:
    text: str
    input_tokens: int
    output_tokens: int
    model: str
    provider: str


class LLMAdapter(ABC):
    @abstractmethod
    async def complete(
        self,
        *,
        system_prompt: str,
        user_prompt: str,
        max_tokens: int = 512,
    ) -> LLMResponse | None:
        """Return completion response, or None when LLM is disabled (deterministic fallback)."""


class NoneLLMAdapter(LLMAdapter):
    async def complete(
        self,
        *,
        system_prompt: str,
        user_prompt: str,
        max_tokens: int = 512,
    ) -> LLMResponse | None:
        return None


_OPENAI_COMPAT_DEFAULTS: dict[LLMProviderType, tuple[str, str]] = {
    LLMProviderType.OPENAI: ("https://api.openai.com/v1/chat/completions", "gpt-4o-mini"),
    LLMProviderType.GROK: ("https://api.x.ai/v1/chat/completions", "grok-3-mini"),
    LLMProviderType.GROQ: (
        "https://api.groq.com/openai/v1/chat/completions",
        "llama-3.3-70b-versatile",
    ),
}


class OpenAILLMAdapter(LLMAdapter):
    DEFAULT_BASE_URL = "https://api.openai.com/v1/chat/completions"

    def __init__(
        self,
        api_key: str,
        model: str = "",
        *,
        base_url: str = DEFAULT_BASE_URL,
        provider_name: str = LLMProviderType.OPENAI.value,
    ) -> None:
        self.api_key = api_key
        default_model = {
            LLMProviderType.GROK.value: "grok-3-mini",
            LLMProviderType.GROQ.value: "llama-3.3-70b-versatile",
        }.get(provider_name, "gpt-4o-mini")
        self.model = model.strip() or default_model
        self.base_url = base_url.strip() or self.DEFAULT_BASE_URL
        self.provider_name = provider_name

    async def complete(
        self,
        *,
        system_prompt: str,
        user_prompt: str,
        max_tokens: int = 512,
    ) -> LLMResponse | None:
        async with httpx.AsyncClient(timeout=15.0) as client:
            resp = await client.post(
                self.base_url,
                headers={"Authorization": f"Bearer {self.api_key}"},
                json={
                    "model": self.model,
                    "max_tokens": max_tokens,
                    "messages": [
                        {"role": "system", "content": system_prompt},
                        {"role": "user", "content": user_prompt},
                    ],
                },
            )
            resp.raise_for_status()
            data = resp.json()
            usage = data.get("usage", {})
            return LLMResponse(
                text=str(data["choices"][0]["message"]["content"]),
                input_tokens=int(usage.get("prompt_tokens", 0)),
                output_tokens=int(usage.get("completion_tokens", 0)),
                model=self.model,
                provider=self.provider_name,
            )


class GeminiLLMAdapter(LLMAdapter):
    def __init__(self, api_key: str, model: str) -> None:
        self.api_key = api_key
        self.model = model or "gemini-2.0-flash"

    async def complete(
        self,
        *,
        system_prompt: str,
        user_prompt: str,
        max_tokens: int = 512,
    ) -> LLMResponse | None:
        url = (
            f"https://generativelanguage.googleapis.com/v1beta/models/"
            f"{self.model}:generateContent?key={self.api_key}"
        )
        async with httpx.AsyncClient(timeout=15.0) as client:
            resp = await client.post(
                url,
                json={
                    "systemInstruction": {"parts": [{"text": system_prompt}]},
                    "contents": [{"parts": [{"text": user_prompt}]}],
                    "generationConfig": {"maxOutputTokens": max_tokens},
                },
            )
            resp.raise_for_status()
            data = resp.json()
            usage = data.get("usageMetadata", {})
            text = data["candidates"][0]["content"]["parts"][0]["text"]
            return LLMResponse(
                text=str(text),
                input_tokens=int(usage.get("promptTokenCount", 0)),
                output_tokens=int(usage.get("candidatesTokenCount", 0)),
                model=self.model,
                provider=LLMProviderType.GEMINI.value,
            )


class AnthropicLLMAdapter(LLMAdapter):
    def __init__(self, api_key: str, model: str) -> None:
        self.api_key = api_key
        self.model = model or "claude-3-5-haiku-latest"

    async def complete(
        self,
        *,
        system_prompt: str,
        user_prompt: str,
        max_tokens: int = 512,
    ) -> LLMResponse | None:
        async with httpx.AsyncClient(timeout=15.0) as client:
            resp = await client.post(
                "https://api.anthropic.com/v1/messages",
                headers={
                    "x-api-key": self.api_key,
                    "anthropic-version": "2023-06-01",
                },
                json={
                    "model": self.model,
                    "max_tokens": max_tokens,
                    "system": system_prompt,
                    "messages": [{"role": "user", "content": user_prompt}],
                },
            )
            resp.raise_for_status()
            data = resp.json()
            usage = data.get("usage", {})
            return LLMResponse(
                text=str(data["content"][0]["text"]),
                input_tokens=int(usage.get("input_tokens", 0)),
                output_tokens=int(usage.get("output_tokens", 0)),
                model=self.model,
                provider=LLMProviderType.ANTHROPIC.value,
            )


def build_llm_adapter(settings: Settings) -> LLMAdapter:
    if settings.llm_provider == LLMProviderType.NONE or not settings.llm_api_key:
        return NoneLLMAdapter()
    if settings.llm_provider in _OPENAI_COMPAT_DEFAULTS:
        default_url, default_model = _OPENAI_COMPAT_DEFAULTS[settings.llm_provider]
        return OpenAILLMAdapter(
            settings.llm_api_key,
            settings.llm_model or default_model,
            base_url=settings.llm_base_url.strip() or default_url,
            provider_name=settings.llm_provider.value,
        )
    if settings.llm_provider == LLMProviderType.GEMINI:
        return GeminiLLMAdapter(settings.llm_api_key, settings.llm_model)
    if settings.llm_provider == LLMProviderType.ANTHROPIC:
        return AnthropicLLMAdapter(settings.llm_api_key, settings.llm_model)
    return NoneLLMAdapter()

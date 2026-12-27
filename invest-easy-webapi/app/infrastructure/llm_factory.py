import hashlib
import json
import logging
import threading
from dataclasses import dataclass, field
from typing import Any, Dict, Optional
from urllib.parse import urlparse

from langchain.chat_models import init_chat_model
from langchain_core.language_models import BaseChatModel

from ..config import Settings, settings as default_settings


class LLMConfigError(ValueError):
    """Raised when the LLM configuration is missing or invalid."""


SUPPORTED_PROVIDERS = (
    "deepseek",
    "openai",
    "anthropic",
    "azure_openai",
    "azure_ai",
    "cohere",
    "google_vertexai",
    "google_genai",
    "fireworks",
    "ollama",
    "together",
    "mistralai",
    "huggingface",
    "groq",
    "bedrock",
    "bedrock_converse",
    "google_anthropic_vertex",
    "nvidia",
    "ibm",
    "xai",
    "perplexity",
)


@dataclass(frozen=True)
class LLMConfig:
    provider: str
    model: str
    api_key: str
    base_url: Optional[str] = None
    temperature: Optional[float] = None
    max_tokens: Optional[int] = None
    extra_body: Dict[str, Any] = field(default_factory=dict)


def _deep_merge(base: Dict[str, Any], override: Dict[str, Any]) -> Dict[str, Any]:
    merged = dict(base)
    for key, value in override.items():
        if isinstance(value, dict) and isinstance(merged.get(key), dict):
            merged[key] = _deep_merge(merged[key], value)
        else:
            merged[key] = value
    return merged


def _parse_extra_body(raw: str) -> Dict[str, Any]:
    raw = (raw or "").strip()
    if not raw:
        return {}
    try:
        parsed = json.loads(raw)
    except json.JSONDecodeError as exc:
        raise LLMConfigError(
            f"LLM_EXTRA_BODY is not valid JSON: {exc}"
        ) from exc
    if not isinstance(parsed, dict):
        raise LLMConfigError("LLM_EXTRA_BODY must be a JSON object")
    return parsed


def _default_extra_body(provider: str, model: str) -> Dict[str, Any]:
    # DeepSeek V4 models support disabling thinking; other providers/models
    # must not receive this provider-specific parameter.
    if provider == "deepseek" and model.startswith("deepseek-v4"):
        return {"thinking": {"type": "disabled"}}
    return {}


def resolve_llm_config(source: Optional[Settings] = None) -> LLMConfig:
    """Read and validate LLM settings, applying legacy DeepSeek fallbacks."""
    source = source or default_settings

    provider = (source.llm_provider or "").strip().lower()
    if not provider:
        raise LLMConfigError(
            "LLM_PROVIDER is not configured. "
            f"Supported providers: {', '.join(SUPPORTED_PROVIDERS)}"
        )
    if provider not in SUPPORTED_PROVIDERS:
        raise LLMConfigError(
            f"Unsupported LLM_PROVIDER '{provider}'. "
            f"Supported providers: {', '.join(SUPPORTED_PROVIDERS)}"
        )

    model = (source.llm_model or "").strip()
    if not model:
        raise LLMConfigError("LLM_MODEL is not configured")

    api_key = (source.llm_api_key or "").strip()
    if not api_key and provider == "deepseek":
        api_key = (source.deepseek_api_key or "").strip()
    if not api_key:
        hint = (
            "Set LLM_API_KEY (or DEEPSEEK_API_KEY when LLM_PROVIDER=deepseek)"
        )
        raise LLMConfigError(f"LLM API key is not configured: {hint}")

    base_url = (source.llm_base_url or "").strip()
    if not base_url and provider == "deepseek":
        base_url = (source.deepseek_api_base or "").strip()
    base_url = base_url or None
    if base_url:
        parsed = urlparse(base_url)
        if parsed.scheme not in ("http", "https") or not parsed.netloc:
            raise LLMConfigError(
                f"LLM_BASE_URL is not a valid http(s) URL: '{base_url}'"
            )

    if source.llm_max_tokens is not None and source.llm_max_tokens <= 0:
        raise LLMConfigError("LLM_MAX_TOKENS must be greater than 0")

    extra_body = _deep_merge(
        _default_extra_body(provider, model),
        _parse_extra_body(source.llm_extra_body),
    )

    config = LLMConfig(
        provider=provider,
        model=model,
        api_key=api_key,
        base_url=base_url,
        temperature=source.llm_temperature,
        max_tokens=source.llm_max_tokens,
        extra_body=extra_body,
    )
    logging.info(
        "Using LLM provider=%s model=%s base_url=%s",
        config.provider,
        config.model,
        config.base_url or "<provider default>",
    )
    return config


def create_chat_model(
    config: LLMConfig,
    *,
    streaming: bool = True,
) -> BaseChatModel:
    """Create a chat model from a validated LLMConfig."""
    kwargs: Dict[str, Any] = {
        "model": config.model,
        "model_provider": config.provider,
        "api_key": config.api_key,
        "streaming": streaming,
    }
    if config.base_url:
        # langchain-deepseek exposes the endpoint as api_base, while
        # langchain-openai and most other integrations use base_url.
        if config.provider == "deepseek":
            kwargs["api_base"] = config.base_url
        else:
            kwargs["base_url"] = config.base_url
    if config.temperature is not None:
        kwargs["temperature"] = config.temperature
    if config.max_tokens is not None:
        kwargs["max_tokens"] = config.max_tokens
    if config.extra_body:
        kwargs["extra_body"] = config.extra_body

    try:
        return init_chat_model(**kwargs)
    except (ValueError, ImportError) as exc:
        raise LLMConfigError(
            f"Failed to initialize LLM provider '{config.provider}' "
            f"with model '{config.model}': {exc}"
        ) from exc


_MODEL_CACHE: Dict[str, BaseChatModel] = {}
_MODEL_CACHE_LOCK = threading.Lock()


def llm_config_cache_key(config: LLMConfig) -> str:
    """Return a stable, non-reversible cache key for an LLM configuration."""
    payload = json.dumps(
        {
            "provider": config.provider,
            "model": config.model,
            "api_key": config.api_key,
            "base_url": config.base_url,
            "temperature": config.temperature,
            "max_tokens": config.max_tokens,
            "extra_body": config.extra_body,
        },
        sort_keys=True,
        ensure_ascii=False,
    )
    return hashlib.sha256(payload.encode("utf-8")).hexdigest()


def get_chat_model(
    config: Optional[LLMConfig] = None,
    *,
    streaming: bool = True,
) -> BaseChatModel:
    """Return a cached chat model for the given configuration.

    Models are reused across requests as long as the resolved LLM config is
    unchanged. Changing environment/settings produces a different key and a
    new model instance.
    """
    resolved = config or resolve_llm_config()
    key = f"{streaming}:{llm_config_cache_key(resolved)}"
    with _MODEL_CACHE_LOCK:
        model = _MODEL_CACHE.get(key)
        if model is None:
            model = create_chat_model(resolved, streaming=streaming)
            _MODEL_CACHE[key] = model
        return model


def clear_chat_model_cache() -> None:
    """Clear cached chat models (mainly useful for tests)."""
    with _MODEL_CACHE_LOCK:
        _MODEL_CACHE.clear()

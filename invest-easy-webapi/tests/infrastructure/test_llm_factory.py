import pytest
from langchain_deepseek import ChatDeepSeek
from langchain_openai import ChatOpenAI

from app.config import Settings
from app.infrastructure import llm_factory
from app.infrastructure.llm_factory import (
    LLMConfig,
    LLMConfigError,
    create_chat_model,
    resolve_llm_config,
)
from app.services import report_service


def make_settings(**overrides) -> Settings:
    values = {
        "_env_file": None,
        "llm_provider": "deepseek",
        "llm_model": "deepseek-v4-pro",
        "llm_api_key": "",
        "llm_base_url": "",
        "llm_temperature": None,
        "llm_max_tokens": None,
        "llm_extra_body": "",
        "deepseek_api_key": "",
    }
    values.update(overrides)
    return Settings(**values)


class TestResolveLLMConfig:
    def test_default_deepseek_uses_legacy_key_and_thinking_disabled(self):
        config = resolve_llm_config(make_settings(deepseek_api_key="sk-legacy"))

        assert config.provider == "deepseek"
        assert config.model == "deepseek-v4-pro"
        assert config.api_key == "sk-legacy"
        assert config.base_url is None
        assert config.extra_body == {"thinking": {"type": "disabled"}}

    def test_llm_api_key_takes_precedence_over_legacy_deepseek_key(self):
        config = resolve_llm_config(
            make_settings(
                llm_api_key="sk-new",
                deepseek_api_key="sk-legacy",
            )
        )

        assert config.api_key == "sk-new"

    def test_openai_compatible_provider_with_custom_base_url(self):
        config = resolve_llm_config(
            make_settings(
                llm_provider="openai",
                llm_model="qwen-plus",
                llm_api_key="sk-qwen",
                llm_base_url="https://dashscope.aliyuncs.com/compatible-mode/v1",
                llm_temperature=0.2,
                llm_max_tokens=1024,
                llm_extra_body='{"enable_thinking": false}',
            )
        )

        assert config.provider == "openai"
        assert config.model == "qwen-plus"
        assert config.api_key == "sk-qwen"
        assert (
            config.base_url
            == "https://dashscope.aliyuncs.com/compatible-mode/v1"
        )
        assert config.temperature == 0.2
        assert config.max_tokens == 1024
        assert config.extra_body == {"enable_thinking": False}
        assert "thinking" not in config.extra_body

    def test_deepseek_non_v4_model_does_not_receive_thinking_param(self):
        config = resolve_llm_config(
            make_settings(
                llm_model="deepseek-chat",
                deepseek_api_key="sk-legacy",
            )
        )

        assert config.extra_body == {}

    def test_non_deepseek_provider_does_not_receive_thinking_param(self):
        config = resolve_llm_config(
            make_settings(
                llm_provider="openai",
                llm_model="deepseek-v4-pro",
                llm_api_key="sk-openai",
            )
        )

        assert config.extra_body == {}

    def test_user_extra_body_overrides_deepseek_default(self):
        config = resolve_llm_config(
            make_settings(
                deepseek_api_key="sk-legacy",
                llm_extra_body='{"thinking": {"type": "enabled"}, "foo": 1}',
            )
        )

        assert config.extra_body == {"thinking": {"type": "enabled"}, "foo": 1}

    def test_missing_api_key_raises_clear_error(self):
        with pytest.raises(LLMConfigError, match="LLM_API_KEY"):
            resolve_llm_config(make_settings())

    def test_missing_api_key_for_openai_raises_clear_error(self):
        with pytest.raises(LLMConfigError, match="LLM_API_KEY"):
            resolve_llm_config(
                make_settings(
                    llm_provider="openai",
                    llm_model="gpt-4o-mini",
                )
            )

    def test_missing_model_raises_clear_error(self):
        with pytest.raises(LLMConfigError, match="LLM_MODEL"):
            resolve_llm_config(
                make_settings(
                    llm_model="  ",
                    deepseek_api_key="sk-legacy",
                )
            )

    def test_empty_provider_raises_clear_error(self):
        with pytest.raises(LLMConfigError, match="LLM_PROVIDER"):
            resolve_llm_config(
                make_settings(
                    llm_provider="",
                    deepseek_api_key="sk-legacy",
                )
            )

    def test_unsupported_provider_raises_clear_error(self):
        with pytest.raises(LLMConfigError, match="Unsupported LLM_PROVIDER"):
            resolve_llm_config(
                make_settings(
                    llm_provider="not-a-provider",
                    deepseek_api_key="sk-legacy",
                )
            )

    @pytest.mark.parametrize("base_url", ["not-a-url", "ftp://example.com", "http://"])
    def test_invalid_base_url_raises_clear_error(self, base_url):
        with pytest.raises(LLMConfigError, match="LLM_BASE_URL"):
            resolve_llm_config(
                make_settings(
                    llm_base_url=base_url,
                    deepseek_api_key="sk-legacy",
                )
            )

    def test_invalid_extra_body_json_raises_clear_error(self):
        with pytest.raises(LLMConfigError, match="LLM_EXTRA_BODY"):
            resolve_llm_config(
                make_settings(
                    deepseek_api_key="sk-legacy",
                    llm_extra_body="{invalid",
                )
            )

    def test_non_object_extra_body_raises_clear_error(self):
        with pytest.raises(LLMConfigError, match="LLM_EXTRA_BODY"):
            resolve_llm_config(
                make_settings(
                    deepseek_api_key="sk-legacy",
                    llm_extra_body='["not", "an", "object"]',
                )
            )

    def test_non_positive_max_tokens_raises_clear_error(self):
        with pytest.raises(LLMConfigError, match="LLM_MAX_TOKENS"):
            resolve_llm_config(
                make_settings(
                    deepseek_api_key="sk-legacy",
                    llm_max_tokens=0,
                )
            )

    def test_reads_configuration_from_environment(self, monkeypatch):
        monkeypatch.setenv("LLM_PROVIDER", "openai")
        monkeypatch.setenv("LLM_MODEL", "qwen-plus")
        monkeypatch.setenv("LLM_API_KEY", "sk-env")
        monkeypatch.setenv("LLM_BASE_URL", "http://127.0.0.1:8000/v1")
        monkeypatch.setenv("LLM_EXTRA_BODY", '{"foo": "bar"}')
        monkeypatch.setenv("LLM_TEMPERATURE", "0.5")
        monkeypatch.setenv("LLM_MAX_TOKENS", "512")

        config = resolve_llm_config(Settings(_env_file=None, deepseek_api_key=""))

        assert config.provider == "openai"
        assert config.model == "qwen-plus"
        assert config.api_key == "sk-env"
        assert config.base_url == "http://127.0.0.1:8000/v1"
        assert config.extra_body == {"foo": "bar"}
        assert config.temperature == 0.5
        assert config.max_tokens == 512


class TestCreateChatModel:
    def test_passes_deepseek_compatible_kwargs(self, monkeypatch):
        captured = {}
        sentinel = object()

        def fake_init_chat_model(**kwargs):
            captured.update(kwargs)
            return sentinel

        monkeypatch.setattr(llm_factory, "init_chat_model", fake_init_chat_model)
        config = resolve_llm_config(make_settings(deepseek_api_key="sk-legacy"))

        model = create_chat_model(config)

        assert model is sentinel
        assert captured == {
            "model": "deepseek-v4-pro",
            "model_provider": "deepseek",
            "api_key": "sk-legacy",
            "streaming": True,
            "extra_body": {"thinking": {"type": "disabled"}},
        }

    def test_passes_openai_compatible_kwargs(self, monkeypatch):
        captured = {}
        sentinel = object()

        def fake_init_chat_model(**kwargs):
            captured.update(kwargs)
            return sentinel

        monkeypatch.setattr(llm_factory, "init_chat_model", fake_init_chat_model)
        config = resolve_llm_config(
            make_settings(
                llm_provider="openai",
                llm_model="qwen-plus",
                llm_api_key="sk-qwen",
                llm_base_url="https://dashscope.aliyuncs.com/compatible-mode/v1",
                llm_temperature=0.2,
                llm_max_tokens=1024,
                llm_extra_body='{"enable_thinking": false}',
            )
        )

        model = create_chat_model(config)

        assert model is sentinel
        assert captured == {
            "model": "qwen-plus",
            "model_provider": "openai",
            "api_key": "sk-qwen",
            "streaming": True,
            "base_url": "https://dashscope.aliyuncs.com/compatible-mode/v1",
            "temperature": 0.2,
            "max_tokens": 1024,
            "extra_body": {"enable_thinking": False},
        }

    def test_deepseek_base_url_maps_to_api_base(self, monkeypatch):
        captured = {}

        def fake_init_chat_model(**kwargs):
            captured.update(kwargs)
            return object()

        monkeypatch.setattr(llm_factory, "init_chat_model", fake_init_chat_model)
        config = LLMConfig(
            provider="deepseek",
            model="deepseek-v4-pro",
            api_key="sk-legacy",
            base_url="http://127.0.0.1:9999/v1",
        )

        create_chat_model(config, streaming=False)

        assert captured["api_base"] == "http://127.0.0.1:9999/v1"
        assert "base_url" not in captured
        assert captured["streaming"] is False

    def test_creates_real_provider_models_without_external_calls(self, monkeypatch):
        monkeypatch.setenv("DEEPSEEK_API_BASE", "http://127.0.0.1:9999/v1")
        deepseek_config = resolve_llm_config(
            make_settings(deepseek_api_key="sk-legacy")
        )
        deepseek_model = create_chat_model(deepseek_config)

        assert isinstance(deepseek_model, ChatDeepSeek)
        assert deepseek_model.model_name == "deepseek-v4-pro"
        # LLM_BASE_URL unset: DEEPSEEK_API_BASE env fallback must stay working.
        assert deepseek_model.api_base == "http://127.0.0.1:9999/v1"

        openai_config = resolve_llm_config(
            make_settings(
                llm_provider="openai",
                llm_model="qwen-plus",
                llm_api_key="sk-qwen",
                llm_base_url="http://127.0.0.1:9999/v1",
            )
        )
        openai_model = create_chat_model(openai_config)

        assert isinstance(openai_model, ChatOpenAI)
        assert openai_model.model_name == "qwen-plus"
        assert openai_model.openai_api_base == "http://127.0.0.1:9999/v1"

    def test_initialization_failure_wrapped_with_config_error(self, monkeypatch):
        def fake_init_chat_model(**kwargs):
            raise ImportError("missing integration package")

        monkeypatch.setattr(llm_factory, "init_chat_model", fake_init_chat_model)
        config = LLMConfig(
            provider="anthropic",
            model="claude-3-5-sonnet-latest",
            api_key="sk-test",
        )

        with pytest.raises(LLMConfigError, match="anthropic"):
            create_chat_model(config)


class TestGetChatModel:
    def test_reuses_model_for_same_config_and_rebuilds_when_config_changes(
        self, monkeypatch
    ):
        calls = []

        def fake_create_chat_model(config, *, streaming=True):
            model = object()
            calls.append((config, streaming, model))
            return model

        monkeypatch.setattr(llm_factory, "create_chat_model", fake_create_chat_model)
        llm_factory.clear_chat_model_cache()

        config = LLMConfig(
            provider="deepseek",
            model="deepseek-v4-pro",
            api_key="sk-test",
            base_url="http://127.0.0.1:9100/v1",
        )
        first = llm_factory.get_chat_model(config)
        second = llm_factory.get_chat_model(config)

        assert first is second
        assert len(calls) == 1
        assert calls[0][1] is True

        changed = LLMConfig(
            provider="deepseek",
            model="deepseek-v4-pro",
            api_key="sk-test",
            base_url="http://127.0.0.1:9101/v1",
        )
        third = llm_factory.get_chat_model(changed)

        assert third is not first
        assert len(calls) == 2


class TestReportServiceLLMIntegration:
    def test_report_service_uses_llm_factory(self, monkeypatch):
        sentinel = object()
        captured = {}
        config = LLMConfig(
            provider="deepseek",
            model="deepseek-v4-pro",
            api_key="sk-test",
        )

        def fake_get_chat_model(resolved, *, streaming=True):
            captured["config"] = resolved
            captured["streaming"] = streaming
            return sentinel

        monkeypatch.setattr(
            report_service, "resolve_llm_config", lambda: config
        )
        monkeypatch.setattr(report_service, "get_chat_model", fake_get_chat_model)

        service = report_service.ReportService(session=object())

        assert service.model is sentinel
        assert captured == {"config": config, "streaming": True}

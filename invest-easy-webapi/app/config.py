from functools import lru_cache
import os
from typing import List
from pydantic_settings import BaseSettings, SettingsConfigDict
import logging


class Settings(BaseSettings):
    allow_origins: str = "*"  # Default value, will be overridden by .env
    futu_openD_host: str = "127.0.0.1"
    futu_openD_port: int = 1000
    news_api_key: str = ""
    log_path: str = "./logs"  # Default log path
    log_level: str = "INFO"  # Default log level
    log_max_size: int = 50  # Default max log size in MB
    log_backup_count: int = 5  # Default backup count
    enable_ak_initialization: bool = False  # Default value, will be overridden by .env
    deepseek_api_key: str = ""
    # Report generation LLM configuration. Defaults preserve the legacy
    # DeepSeek behavior; DEEPSEEK_API_KEY remains a fallback for provider deepseek.
    llm_provider: str = "deepseek"
    llm_model: str = "deepseek-v4-pro"
    llm_api_key: str = ""
    llm_base_url: str = ""
    llm_temperature: float | None = None
    llm_max_tokens: int | None = None
    llm_extra_body: str = ""  # JSON object merged into model extra_body
    enable_proto_encrypt: bool = False  # Enable FutuOpenD protocol encryption
    rsa_file_path: str = "./certs/rsa_private_key.pem"  # Path to RSA private key file for encryption

    model_config = SettingsConfigDict(
        env_file=os.path.abspath(
            os.path.join(os.path.dirname(__file__), "../env/.env")
        ),
        env_file_encoding="utf-8",
        case_sensitive=False,
    )

    @property
    def allow_origins_list(self) -> List[str]:
        list = [origin.strip() for origin in self.allow_origins.split(",")]
        for item in list:
            logging.warning(f"Allow origin: {item}")
        return list


@lru_cache
def get_settings():
    settings = Settings()
    logging.warning(f"Current allow_origins value: {settings.allow_origins}")
    if settings.allow_origins == "*":
        logging.warning(
            "Using default allow_origins value - check .env file configuration"
        )
    logging.warning(f"futu openD host on: {settings.futu_openD_host}")
    logging.warning(f"futu openD port on: {settings.futu_openD_port}")
    return settings


settings = get_settings()

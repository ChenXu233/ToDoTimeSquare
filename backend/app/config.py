"""Application configuration settings."""
from functools import lru_cache
from pathlib import Path

from pydantic import AliasChoices, Field, model_validator
from pydantic_settings import BaseSettings, SettingsConfigDict

_BACKEND_DIR = Path(__file__).resolve().parent.parent
_DEV_SECRET = "dev-only-insecure-secret-key"
_INSECURE_SECRETS = {
    _DEV_SECRET,
    "your-secret-key-change-in-production",
    "change-me",
    "secret",
}


class Settings(BaseSettings):
    """Application settings loaded from environment variables / backend/.env."""

    model_config = SettingsConfigDict(
        env_file=str(_BACKEND_DIR / ".env"),
        case_sensitive=False,
        extra="ignore",
        populate_by_name=True,
    )

    # Runtime environment: development / test / production
    environment: str = "development"

    # JWT Settings — 生产环境必须显式提供强随机密钥
    secret_key: str = Field(
        default="",
        validation_alias=AliasChoices("JWT_SECRET_KEY", "SECRET_KEY"),
    )
    algorithm: str = "HS256"
    access_token_expire_minutes: int = 15
    refresh_token_expire_days: int = 7

    # Database Settings
    database_path: Path = _BACKEND_DIR / "database" / "todo_time_square.db"

    # Comma-separated allowed origins; avoid "*" together with credentials.
    cors_origins: str = "http://localhost:8000,http://127.0.0.1:8000"

    @property
    def is_production(self) -> bool:
        return self.environment.strip().lower() in {"production", "prod"}

    @property
    def cors_origin_list(self) -> list[str]:
        return [
            origin.strip().rstrip("/")
            for origin in self.cors_origins.split(",")
            if origin.strip()
        ]

    @model_validator(mode="after")
    def _validate_secret_key(self) -> "Settings":
        self.secret_key = self.secret_key.strip()
        if self.is_production:
            if not self.secret_key:
                raise ValueError("JWT_SECRET_KEY must be set in production")
            if self.secret_key.lower() in _INSECURE_SECRETS or len(self.secret_key) < 16:
                raise ValueError(
                    "JWT_SECRET_KEY must be a strong non-placeholder value "
                    "(at least 16 characters) in production"
                )
            if "*" in self.cors_origin_list:
                raise ValueError(
                    "CORS_ORIGINS must list explicit origins in production "
                    "(wildcard '*' is not allowed)"
                )
        elif not self.secret_key:
            # 仅用于本地开发/测试，生产环境会在上面直接拒绝启动
            self.secret_key = _DEV_SECRET
        return self


@lru_cache()
def get_settings() -> Settings:
    """Get cached settings instance."""
    return Settings()


settings = get_settings()

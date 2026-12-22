import pytest
from pydantic import ValidationError

from app.config import Settings, _DEV_SECRET


def _settings(monkeypatch, **overrides):
    monkeypatch.delenv("JWT_SECRET_KEY", raising=False)
    monkeypatch.delenv("SECRET_KEY", raising=False)
    return Settings(_env_file=None, **overrides)


def test_development_uses_explicit_dev_fallback_when_secret_missing(monkeypatch):
    s = _settings(monkeypatch, environment="development", secret_key="")
    assert s.secret_key == _DEV_SECRET


def test_production_requires_secret_key(monkeypatch):
    with pytest.raises(ValidationError):
        _settings(monkeypatch, environment="production", secret_key="")


@pytest.mark.parametrize(
    "weak",
    ["short", "your-secret-key-change-in-production", _DEV_SECRET, "secret", "change-me"],
)
def test_production_rejects_weak_or_placeholder_secrets(monkeypatch, weak):
    with pytest.raises(ValidationError):
        _settings(monkeypatch, environment="production", secret_key=weak)


def test_production_accepts_strong_secret_and_parses_cors(monkeypatch):
    s = _settings(
        monkeypatch,
        environment="production",
        secret_key="x" * 32,
        cors_origins="https://app.example.com, https://admin.example.com/ ,",
    )
    assert s.is_production
    assert s.cors_origin_list == [
        "https://app.example.com",
        "https://admin.example.com",
    ]


@pytest.mark.parametrize("environment", ["production", "prod", " PROD "])
@pytest.mark.parametrize("origins", ["*", "https://app.example.com, *"])
def test_production_rejects_wildcard_cors_origin(monkeypatch, environment, origins):
    with pytest.raises(ValidationError):
        _settings(
            monkeypatch,
            environment=environment,
            secret_key="x" * 32,
            cors_origins=origins,
        )


@pytest.mark.parametrize("environment", ["development", "test"])
def test_non_production_allows_wildcard_cors_origin(monkeypatch, environment):
    s = _settings(monkeypatch, environment=environment, secret_key="", cors_origins="*")
    assert s.cors_origin_list == ["*"]


def test_secret_key_is_read_from_jwt_secret_key_env(monkeypatch):
    monkeypatch.setenv("JWT_SECRET_KEY", "env-provided-secret-0123456789abcdef")
    s = Settings(_env_file=None)
    assert s.secret_key == "env-provided-secret-0123456789abcdef"

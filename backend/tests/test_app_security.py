import uuid

from fastapi.testclient import TestClient

from app.config import settings
from app.main import app


def test_health_endpoint():
    with TestClient(app) as client:
        response = client.get("/health")
        assert response.status_code == 200
        body = response.json()
        assert body["status"] == "healthy"


def test_cors_allows_configured_origin_and_rejects_unknown():
    with TestClient(app) as client:
        allowed_origin = settings.cors_origin_list[0]
        allowed = client.options(
            "/health",
            headers={
                "Origin": allowed_origin,
                "Access-Control-Request-Method": "GET",
            },
        )
        assert allowed.status_code == 200
        assert allowed.headers.get("access-control-allow-origin") == allowed_origin

        rejected = client.options(
            "/health",
            headers={
                "Origin": "https://evil.example",
                "Access-Control-Request-Method": "GET",
            },
        )
        assert "access-control-allow-origin" not in rejected.headers


def test_register_login_and_me_flow():
    username = f"user_{uuid.uuid4().hex[:10]}"
    password = "StrongPass123!"
    email = f"{username}@example.com"

    with TestClient(app) as client:
        register = client.post(
            "/auth/register",
            json={"username": username, "email": email, "password": password},
        )
        assert register.status_code == 201, register.text
        assert register.json()["username"] == username

        duplicate = client.post(
            "/auth/register",
            json={"username": username, "email": email, "password": password},
        )
        assert duplicate.status_code == 400

        login = client.post(
            "/auth/login",
            data={"username": username, "password": password},
        )
        assert login.status_code == 200, login.text
        tokens = login.json()
        assert tokens["access_token"]
        assert tokens["refresh_token"]

        me = client.get(
            "/users/me",
            headers={"Authorization": f"Bearer {tokens['access_token']}"},
        )
        assert me.status_code == 200, me.text
        assert me.json()["username"] == username

        bad_login = client.post(
            "/auth/login",
            data={"username": username, "password": "wrong-password"},
        )
        assert bad_login.status_code == 401

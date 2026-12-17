import time
import uuid

from fastapi.testclient import TestClient

from app.main import app


def _register_and_login(client: TestClient):
    username = f"sync_{uuid.uuid4().hex[:10]}"
    password = "StrongPass123!"
    register = client.post(
        "/auth/register",
        json={
            "username": username,
            "email": f"{username}@example.com",
            "password": password,
        },
    )
    assert register.status_code == 201, register.text
    user_id = register.json()["id"]
    login = client.post(
        "/auth/login",
        data={"username": username, "password": password},
    )
    assert login.status_code == 200, login.text
    return str(user_id), login.json()["access_token"]


def test_sync_create_record_roundtrip_preserves_payload_fields():
    with TestClient(app) as client:
        user_id, token = _register_and_login(client)
        headers = {"Authorization": f"Bearer {token}"}
        now_ms = int(time.time() * 1000)
        record_data = {
            "id": "sync-todo-1",
            "title": "Roundtrip task",
            "importance": 3,
            "is_completed": 0,
            "sort_order": 7,
            "created_at": now_ms - 1000,
            "updated_at": now_ms,
        }
        payload = {
            "client_timestamp": 0,
            "user_id": user_id,
            "device_id": "test-device",
            "records": [
                {
                    "id": "todo_sync-todo-1",
                    "entity_type": "todo",
                    "entity_id": "sync-todo-1",
                    "operation": "create",
                    "data": record_data,
                    "timestamp": now_ms,
                    "version": 1,
                }
            ],
        }

        response = client.post("/sync", json=payload, headers=headers)
        assert response.status_code == 200, response.text
        body = response.json()
        assert body["success"] is True
        assert body["client_applied"] == 1
        assert body["server_timestamp"] > 0

        matched = [
            r
            for r in body["server_records"]
            if r["entity_type"] == "todo" and r["entity_id"] == "sync-todo-1"
        ]
        assert matched, body
        assert matched[0]["data"]["title"] == "Roundtrip task"
        assert matched[0]["data"]["sort_order"] == 7
        assert matched[0]["data"]["is_completed"] == 0

        # 后续以较新的时间戳拉取不应再次返回该记录（增量语义）
        next_payload = {
            "client_timestamp": body["server_timestamp"] + 1000,
            "user_id": user_id,
            "device_id": "test-device",
            "records": [],
        }
        second = client.post("/sync", json=next_payload, headers=headers)
        assert second.status_code == 200, second.text
        assert second.json()["server_records"] == []


def test_sync_rejects_other_users_id():
    with TestClient(app) as client:
        _user_id, token = _register_and_login(client)
        response = client.post(
            "/sync",
            json={
                "client_timestamp": 0,
                "user_id": "some-other-user-id",
                "device_id": "test-device",
                "records": [],
            },
            headers={"Authorization": f"Bearer {token}"},
        )
        assert response.status_code == 403


def test_sync_requires_authentication():
    with TestClient(app) as client:
        response = client.post(
            "/sync",
            json={
                "client_timestamp": 0,
                "user_id": "1",
                "device_id": "test-device",
                "records": [],
            },
        )
        assert response.status_code == 401

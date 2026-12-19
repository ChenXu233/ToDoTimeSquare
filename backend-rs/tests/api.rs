use axum::body::Body;
use axum::http::{header, Method, Request, StatusCode};
use axum::Router;
use http_body_util::BodyExt;
use serde_json::{json, Value};
use tempfile::TempDir;
use todotime_server::config::Config;
use todotime_server::{build_router, AppState};
use tower::ServiceExt;

struct TestApp {
    app: Router,
    _tmp: TempDir,
}

fn test_app() -> TestApp {
    let tmp = tempfile::tempdir().expect("tempdir");
    let config = Config::for_tests(
        tmp.path().join("test.db"),
        "test-only-secret-key-0123456789abcdef",
        "http://localhost:8000,https://app.example.com",
    );
    let state = AppState::new(config).expect("state");
    TestApp { app: build_router(state), _tmp: tmp }
}

async fn send(app: &Router, request: Request<Body>) -> (StatusCode, axum::http::HeaderMap, Value) {
    let response = app.clone().oneshot(request).await.expect("response");
    let status = response.status();
    let headers = response.headers().clone();
    let bytes = response.into_body().collect().await.expect("body").to_bytes();
    let json = if bytes.is_empty() { Value::Null } else { serde_json::from_slice(&bytes).unwrap_or(Value::Null) };
    (status, headers, json)
}

fn json_request(method: Method, uri: &str, body: Value, token: Option<&str>) -> Request<Body> {
    let mut builder = Request::builder()
        .method(method)
        .uri(uri)
        .header(header::CONTENT_TYPE, "application/json");
    if let Some(token) = token {
        builder = builder.header(header::AUTHORIZATION, format!("Bearer {token}"));
    }
    builder.body(Body::from(body.to_string())).unwrap()
}

fn get_request(uri: &str, token: Option<&str>) -> Request<Body> {
    let mut builder = Request::builder().method(Method::GET).uri(uri);
    if let Some(token) = token {
        builder = builder.header(header::AUTHORIZATION, format!("Bearer {token}"));
    }
    builder.body(Body::empty()).unwrap()
}

async fn register_and_login(app: &Router, username: &str, password: &str) -> (i64, String, String) {
    let register = send(
        app,
        json_request(
            Method::POST,
            "/auth/register",
            json!({ "username": username, "email": format!("{username}@example.com"), "password": password }),
            None,
        ),
    )
    .await;
    assert_eq!(register.0, StatusCode::CREATED, "register: {}", register.2);
    let user_id = register.2["id"].as_i64().unwrap();
    let login = app
        .clone()
        .oneshot(
            Request::builder()
                .method(Method::POST)
                .uri("/auth/login")
                .header(header::CONTENT_TYPE, "application/x-www-form-urlencoded")
                .body(Body::from(format!("username={username}&password={password}")))
                .unwrap(),
        )
        .await
        .unwrap();
    assert_eq!(login.status(), StatusCode::OK);
    let bytes = login.into_body().collect().await.unwrap().to_bytes();
    let tokens: Value = serde_json::from_slice(&bytes).unwrap();
    (
        user_id,
        tokens["access_token"].as_str().unwrap().to_string(),
        tokens["refresh_token"].as_str().unwrap().to_string(),
    )
}

#[tokio::test]
async fn health_endpoint_and_spa_root() {
    let t = test_app();
    let (status, _, body) = send(&t.app, get_request("/health", None)).await;
    assert_eq!(status, StatusCode::OK);
    assert_eq!(body["status"], "healthy");
    assert_eq!(body["jwt_algorithm"], "HS256");

    let (status, headers, _) = send(&t.app, get_request("/", None)).await;
    assert_eq!(status, StatusCode::OK);
    assert_eq!(headers.get(header::CONTENT_TYPE).unwrap(), "text/html; charset=utf-8");

    let (status, _, body) = send(&t.app, get_request("/auth/does-not-exist", None)).await;
    assert_eq!(status, StatusCode::NOT_FOUND);
    assert_eq!(body["detail"], "Not Found");
}

#[tokio::test]
async fn cors_allows_configured_origin_and_rejects_unknown() {
    let t = test_app();
    let allowed = Request::builder()
        .method(Method::OPTIONS)
        .uri("/health")
        .header(header::ORIGIN, "http://localhost:8000")
        .header(header::ACCESS_CONTROL_REQUEST_METHOD, "GET")
        .body(Body::empty())
        .unwrap();
    let (status, headers, _) = send(&t.app, allowed).await;
    assert_eq!(status, StatusCode::OK);
    assert_eq!(headers.get(header::ACCESS_CONTROL_ALLOW_ORIGIN).unwrap(), "http://localhost:8000");

    let rejected = Request::builder()
        .method(Method::OPTIONS)
        .uri("/health")
        .header(header::ORIGIN, "https://evil.example")
        .header(header::ACCESS_CONTROL_REQUEST_METHOD, "GET")
        .body(Body::empty())
        .unwrap();
    let (_, headers, _) = send(&t.app, rejected).await;
    assert!(headers.get(header::ACCESS_CONTROL_ALLOW_ORIGIN).is_none());
}

#[tokio::test]
async fn register_login_refresh_and_me_flow() {
    let t = test_app();
    let (user_id, token, refresh) = register_and_login(&t.app, "alice", "StrongPass123!").await;
    assert!(user_id > 0);

    let (status, _, body) = send(
        &t.app,
        json_request(
            Method::POST,
            "/auth/register",
            json!({ "username": "alice", "email": "alice@example.com", "password": "StrongPass123!" }),
            None,
        ),
    )
    .await;
    assert_eq!(status, StatusCode::BAD_REQUEST);
    assert_eq!(body["detail"], "Username or email already registered");

    for uri in ["/auth/me", "/users/me"] {
        let (status, _, body) = send(&t.app, get_request(uri, Some(&token))).await;
        assert_eq!(status, StatusCode::OK);
        assert_eq!(body["username"], "alice");
        assert_eq!(body["email"], "alice@example.com");
        assert!(body["created_at"].as_str().unwrap().contains('T'));
    }

    let (status, _, body) = send(&t.app, get_request("/auth/me", None)).await;
    assert_eq!(status, StatusCode::UNAUTHORIZED);
    assert_eq!(body["detail"], "Not authenticated");

    let (status, _, body) = send(&t.app, get_request("/auth/me", Some(&refresh))).await;
    assert_eq!(status, StatusCode::UNAUTHORIZED);

    let (status, _, body) = send(
        &t.app,
        json_request(Method::POST, "/auth/refresh", json!({ "refresh_token": refresh }), None),
    )
    .await;
    assert_eq!(status, StatusCode::OK);
    assert!(body["access_token"].as_str().unwrap().len() > 20);
    assert!(body["refresh_token"].as_str().unwrap().len() > 20);

    let (status, _, _) = send(
        &t.app,
        json_request(Method::POST, "/auth/refresh", json!({ "refresh_token": token }), None),
    )
    .await;
    assert_eq!(status, StatusCode::UNAUTHORIZED);

    let bad_login = Request::builder()
        .method(Method::POST)
        .uri("/auth/login")
        .header(header::CONTENT_TYPE, "application/x-www-form-urlencoded")
        .body(Body::from("username=alice&password=wrong-password"))
        .unwrap();
    let (status, _, body) = send(&t.app, bad_login).await;
    assert_eq!(status, StatusCode::UNAUTHORIZED);
    assert_eq!(body["detail"], "Incorrect username or password");

    let logout = send(&t.app, json_request(Method::POST, "/auth/logout", json!({}), None)).await;
    assert_eq!(logout.0, StatusCode::OK);
    assert_eq!(logout.2["message"], "Successfully logged out");
}

#[tokio::test]
async fn users_update_and_lookup() {
    let t = test_app();
    let (user_id, token, _) = register_and_login(&t.app, "bob", "StrongPass123!").await;
    let (status, _, body) = send(
        &t.app,
        json_request(
            Method::PUT,
            "/users/me",
            json!({ "username": "bobby", "email": "bobby@example.com" }),
            Some(&token),
        ),
    )
    .await;
    assert_eq!(status, StatusCode::OK, "{body}");
    assert_eq!(body["username"], "bobby");
    assert_eq!(body["email"], "bobby@example.com");

    let (status, _, body) = send(&t.app, get_request(&format!("/users/{user_id}"), Some(&token))).await;
    assert_eq!(status, StatusCode::OK);
    assert_eq!(body["username"], "bobby");

    let (status, _, body) = send(&t.app, get_request("/users/999999", Some(&token))).await;
    assert_eq!(status, StatusCode::NOT_FOUND);
    assert_eq!(body["detail"], "User not found");
}

#[tokio::test]
async fn sync_roundtrip_incremental_delete_and_logs() {
    let t = test_app();
    let (user_id, token, _) = register_and_login(&t.app, "carol", "StrongPass123!").await;
    let uid = user_id.to_string();
    let now_ms = chrono::Utc::now().timestamp_millis();
    let record_data = json!({
        "id": "sync-todo-1",
        "title": "Roundtrip task",
        "importance": 3,
        "is_completed": 0,
        "sort_order": 7,
        "created_at": now_ms - 1000,
        "updated_at": now_ms,
    });
    let payload = json!({
        "client_timestamp": 0,
        "user_id": uid,
        "device_id": "test-device",
        "records": [{
            "id": "todo_sync-todo-1",
            "entity_type": "todo",
            "entity_id": "sync-todo-1",
            "operation": "create",
            "data": record_data,
            "timestamp": now_ms,
            "version": 1,
        }],
    });
    let (status, _, body) = send(&t.app, json_request(Method::POST, "/sync", payload, Some(&token))).await;
    assert_eq!(status, StatusCode::OK, "{body}");
    assert_eq!(body["success"], true);
    assert_eq!(body["client_applied"], 1);
    let server_timestamp = body["server_timestamp"].as_i64().unwrap();
    assert!(server_timestamp > 0);
    let matched: Vec<&Value> = body["server_records"]
        .as_array()
        .unwrap()
        .iter()
        .filter(|r| r["entity_type"] == "todo" && r["entity_id"] == "sync-todo-1")
        .collect();
    assert_eq!(matched.len(), 1, "{body}");
    assert_eq!(matched[0]["data"]["title"], "Roundtrip task");
    assert_eq!(matched[0]["data"]["sort_order"], 7);
    assert_eq!(matched[0]["data"]["is_completed"], 0);
    assert_eq!(matched[0]["operation"], "update");

    // Incremental pull with a newer timestamp must not return the record again.
    let second_payload = json!({
        "client_timestamp": server_timestamp + 1000,
        "user_id": uid,
        "device_id": "test-device",
        "records": [],
    });
    let (status, _, body) =
        send(&t.app, json_request(Method::POST, "/sync", second_payload, Some(&token))).await;
    assert_eq!(status, StatusCode::OK);
    assert_eq!(body["server_records"], json!([]));

    // Update the same entity.
    let update_payload = json!({
        "client_timestamp": server_timestamp,
        "user_id": uid,
        "device_id": "test-device-2",
        "records": [{
            "id": "todo_sync-todo-1",
            "entity_type": "todo",
            "entity_id": "sync-todo-1",
            "operation": "update",
            "data": { "id": "sync-todo-1", "title": "Updated", "sort_order": 9 },
            "timestamp": now_ms + 2000,
            "version": 2,
        }],
    });
    let (status, _, body) =
        send(&t.app, json_request(Method::POST, "/sync", update_payload, Some(&token))).await;
    assert_eq!(status, StatusCode::OK);
    assert_eq!(body["client_applied"], 1);
    assert_eq!(body["server_records"][0]["data"]["title"], "Updated");
    assert_eq!(body["server_records"][0]["version"], 2);

    // Delete tombstones are returned as delete with empty data.
    let delete_payload = json!({
        "client_timestamp": 0,
        "user_id": uid,
        "device_id": "test-device",
        "records": [{
            "id": "todo_sync-todo-1",
            "entity_type": "todo",
            "entity_id": "sync-todo-1",
            "operation": "delete",
            "timestamp": now_ms + 3000,
            "version": 3,
        }],
    });
    let (status, _, body) =
        send(&t.app, json_request(Method::POST, "/sync", delete_payload, Some(&token))).await;
    assert_eq!(status, StatusCode::OK);
    let deleted: Vec<&Value> = body["server_records"]
        .as_array()
        .unwrap()
        .iter()
        .filter(|r| r["entity_id"] == "sync-todo-1")
        .collect();
    assert_eq!(deleted.len(), 1);
    assert_eq!(deleted[0]["operation"], "delete");
    assert_eq!(deleted[0]["data"], json!({}));

    let (status, _, body) = send(&t.app, get_request("/sync/status", Some(&token))).await;
    assert_eq!(status, StatusCode::OK);
    assert!(body["last_sync_timestamp"].as_i64().is_some());
    assert_eq!(body["pending_changes"], 0);
    assert_eq!(body["sync_enabled"], true);

    let (status, _, body) = send(&t.app, get_request("/sync/logs?limit=2", Some(&token))).await;
    assert_eq!(status, StatusCode::OK);
    assert_eq!(body["logs"].as_array().unwrap().len(), 2);
    assert!(body["logs"][0]["created_at"].as_str().unwrap().contains('T'));
}

#[tokio::test]
async fn sync_auth_user_mismatch_and_resolve_conflict() {
    let t = test_app();
    let (user_id, token, _) = register_and_login(&t.app, "dave", "StrongPass123!").await;
    let (_, other_token, _) = register_and_login(&t.app, "erin", "StrongPass123!").await;
    let uid = user_id.to_string();

    let (status, _, _) = send(
        &t.app,
        json_request(
            Method::POST,
            "/sync",
            json!({ "client_timestamp": 0, "user_id": "1", "device_id": "d", "records": [] }),
            None,
        ),
    )
    .await;
    assert_eq!(status, StatusCode::UNAUTHORIZED);

    let (status, _, body) = send(
        &t.app,
        json_request(
            Method::POST,
            "/sync",
            json!({ "client_timestamp": 0, "user_id": "some-other-user-id", "device_id": "d", "records": [] }),
            Some(&token),
        ),
    )
    .await;
    assert_eq!(status, StatusCode::FORBIDDEN);
    assert_eq!(body["detail"], "User ID mismatch");

    // Other user cannot see dave's records.
    let create = json!({
        "client_timestamp": 0, "user_id": uid, "device_id": "d",
        "records": [{
            "id": "habit_h1", "entity_type": "habit", "entity_id": "h1", "operation": "create",
            "data": { "name": "read" }, "timestamp": 1000, "version": 1,
        }],
    });
    let (_, _, _) = send(&t.app, json_request(Method::POST, "/sync", create, Some(&token))).await;
    let other_uid = {
        let me = send(&t.app, get_request("/users/me", Some(&other_token))).await;
        me.2["id"].as_i64().unwrap().to_string()
    };
    let (_, _, body) = send(
        &t.app,
        json_request(
            Method::POST,
            "/sync",
            json!({ "client_timestamp": 0, "user_id": other_uid, "device_id": "d", "records": [] }),
            Some(&other_token),
        ),
    )
    .await;
    assert_eq!(body["server_records"], json!([]));

    // keep_local=false marks the server copy deleted.
    let resolve = send(
        &t.app,
        json_request(
            Method::POST,
            "/sync/resolve",
            json!({ "entity_type": "habit", "entity_id": "h1", "keep_local": false }),
            Some(&token),
        ),
    )
    .await;
    assert_eq!(resolve.0, StatusCode::OK);
    assert_eq!(resolve.2["message"], "Conflict resolved successfully");

    // keep_local=true with data creates/updates the entity with data.
    let resolve_local = send(
        &t.app,
        json_request(
            Method::POST,
            "/sync/resolve",
            json!({ "entity_type": "todo", "entity_id": "t9", "keep_local": true, "local_data": { "title": "Local wins" } }),
            Some(&token),
        ),
    )
    .await;
    assert_eq!(resolve_local.0, StatusCode::OK);

    let (_, _, body) = send(
        &t.app,
        json_request(
            Method::POST,
            "/sync",
            json!({ "client_timestamp": 0, "user_id": uid, "device_id": "d", "records": [] }),
            Some(&token),
        ),
    )
    .await;
    let records = body["server_records"].as_array().unwrap();
    let todo = records.iter().find(|r| r["entity_id"] == "t9").expect("todo t9");
    assert_eq!(todo["data"]["title"], "Local wins");
    let habit = records.iter().find(|r| r["entity_id"] == "h1").expect("habit h1");
    assert_eq!(habit["operation"], "delete");
}


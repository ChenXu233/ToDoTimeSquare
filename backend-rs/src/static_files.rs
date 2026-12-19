use axum::body::Body;
use axum::http::{header, Method, StatusCode, Uri};
use axum::response::{IntoResponse, Response};
use axum::Json;
use rust_embed::RustEmbed;
use serde_json::json;

#[derive(RustEmbed)]
#[folder = "web_dist"]
struct Assets;

fn json_not_found() -> Response {
    (StatusCode::NOT_FOUND, Json(json!({ "detail": "Not Found" }))).into_response()
}

fn is_api_path(path: &str) -> bool {
    matches!(path.split('/').next().unwrap_or(""), "auth" | "users" | "sync" | "health")
}

fn cache_control(path: &str) -> &'static str {
    if path == "index.html"
        || path == "flutter_bootstrap.js"
        || path == "flutter_service_worker.js"
        || path == "manifest.json"
        || path == "version.json"
    {
        "no-cache"
    } else if path.starts_with("assets/") {
        "public, max-age=31536000, immutable"
    } else {
        "public, max-age=3600"
    }
}

pub async fn static_handler(method: Method, uri: Uri) -> Response {
    let trimmed = uri.path().trim_start_matches('/');
    if is_api_path(trimmed) {
        return json_not_found();
    }
    if method != Method::GET && method != Method::HEAD {
        return (
            StatusCode::METHOD_NOT_ALLOWED,
            [(header::ALLOW, "GET, HEAD")],
            Json(json!({ "detail": "Method Not Allowed" })),
        )
            .into_response();
    }
    if trimmed.contains("..") || trimmed.contains('\\') || trimmed.contains('\0') {
        return json_not_found();
    }

    let candidate = if trimmed.is_empty() { "index.html" } else { trimmed };
    let (mut asset, mut served) = match Assets::get(candidate) {
        Some(asset) => (Some(asset), candidate),
        None => (None, candidate),
    };
    if asset.is_none() {
        let last_segment = candidate.rsplit('/').next().unwrap_or("");
        if !last_segment.contains('.') {
            asset = Assets::get("index.html");
            served = "index.html";
        }
    }
    let Some(asset) = asset else {
        return json_not_found();
    };

    let mime = mime_guess::from_path(served).first_or_octet_stream();
    let content_type = if mime.type_() == mime_guess::mime::TEXT || served.ends_with(".js") || served.ends_with(".json") || served.ends_with(".svg") {
        format!("{}; charset=utf-8", mime.essence_str())
    } else {
        mime.essence_str().to_string()
    };
    let body = if method == Method::HEAD {
        Body::empty()
    } else {
        Body::from(asset.data.into_owned())
    };
    let mut response = Response::new(body);
    let headers = response.headers_mut();
    headers.insert(header::CONTENT_TYPE, header::HeaderValue::from_str(&content_type).unwrap_or(header::HeaderValue::from_static("application/octet-stream")));
    headers.insert(header::CACHE_CONTROL, header::HeaderValue::from_static(cache_control(served)));
    headers.insert(header::X_CONTENT_TYPE_OPTIONS, header::HeaderValue::from_static("nosniff"));
    response
}


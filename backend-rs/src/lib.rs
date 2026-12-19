pub mod auth;
pub mod config;
pub mod db;
pub mod error;
pub mod routes;
pub mod static_files;
pub mod sync_service;
pub mod validation;

use std::sync::{Arc, Mutex};

use axum::extract::{DefaultBodyLimit, State};
use axum::http::{HeaderValue, Method};
use axum::routing::{get, post};
use axum::{Json, Router};
use serde_json::{json, Value};
use tower_http::cors::{AllowHeaders, AllowMethods, AllowOrigin, Any, CorsLayer};

use crate::config::Config;

#[derive(Clone)]
pub struct AppState {
    pub db: Arc<Mutex<rusqlite::Connection>>,
    pub config: Arc<Config>,
}

impl AppState {
    pub fn new(config: Config) -> Result<Self, String> {
        let conn = db::open_database(&config.database_path)
            .map_err(|err| format!("failed to open database {}: {err}", config.database_path.display()))?;
        Ok(Self { db: Arc::new(Mutex::new(conn)), config: Arc::new(config) })
    }
}

async fn health(State(state): State<AppState>) -> Json<Value> {
    Json(json!({
        "status": "healthy",
        "api_version": "1.0.0",
        "jwt_algorithm": "HS256",
        "token_expire_minutes": state.config.access_token_expire_minutes,
    }))
}

pub fn build_router(state: AppState) -> Router {
    let cors = if state.config.cors_origins.iter().any(|origin| origin == "*") {
        CorsLayer::new().allow_origin(Any).allow_methods(Any).allow_headers(Any)
    } else {
        let origins: Vec<HeaderValue> = state
            .config
            .cors_origins
            .iter()
            .filter_map(|origin| HeaderValue::from_str(origin).ok())
            .collect();
        CorsLayer::new()
            .allow_origin(AllowOrigin::list(origins))
            .allow_credentials(true)
            .allow_methods(AllowMethods::list(vec![
                Method::GET,
                Method::POST,
                Method::PUT,
                Method::DELETE,
                Method::OPTIONS,
                Method::HEAD,
                Method::PATCH,
            ]))
            .allow_headers(AllowHeaders::mirror_request())
    };

    Router::new()
        .route("/health", get(health))
        .route("/auth/register", post(routes::auth::register))
        .route("/auth/login", post(routes::auth::login))
        .route("/auth/refresh", post(routes::auth::refresh))
        .route("/auth/logout", post(routes::auth::logout))
        .route("/auth/me", get(routes::auth::me))
        .route("/users/me", get(routes::users::get_me).put(routes::users::update_me))
        .route("/users/{user_id}", get(routes::users::get_user))
        .route("/sync", post(routes::sync::sync_data))
        .route("/sync/resolve", post(routes::sync::resolve))
        .route("/sync/status", get(routes::sync::status))
        .route("/sync/logs", get(routes::sync::logs))
        .fallback(static_files::static_handler)
        .layer(DefaultBodyLimit::max(16 * 1024 * 1024))
        .layer(cors)
        .with_state(state)
}


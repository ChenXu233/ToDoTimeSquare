use axum::extract::{Form, State};
use axum::http::{HeaderMap, StatusCode};
use axum::Json;
use chrono::Utc;
use serde::{Deserialize, Serialize};

use crate::auth::{authenticate, create_tokens, decode_token, hash_password, verify_password};
use crate::db::{
    find_user_by_id, find_user_by_username, fmt_db, user_exists, UserRow,
};
use crate::error::ApiError;
use crate::validation::{validate_email, validate_password, validate_username};
use crate::AppState;

#[derive(Debug, Deserialize)]
pub struct RegisterInput {
    pub username: String,
    pub email: String,
    pub password: String,
}

#[derive(Debug, Deserialize)]
pub struct LoginForm {
    pub username: String,
    pub password: String,
}

#[derive(Debug, Deserialize)]
pub struct RefreshInput {
    pub refresh_token: String,
}

#[derive(Debug, Serialize)]
pub struct UserResponse {
    pub id: i64,
    pub username: String,
    pub email: String,
    pub created_at: String,
    pub updated_at: String,
}

impl From<UserRow> for UserResponse {
    fn from(user: UserRow) -> Self {
        UserResponse {
            id: user.id,
            username: user.username,
            email: user.email,
            created_at: crate::db::iso_naive_utc(&user.created_at),
            updated_at: crate::db::iso_naive_utc(&user.updated_at),
        }
    }
}

#[derive(Debug, Serialize)]
pub struct TokenResponse {
    pub access_token: String,
    pub refresh_token: String,
    pub token_type: String,
}

#[derive(Debug, Serialize)]
pub struct MessageResponse {
    pub message: String,
}

pub async fn register(
    State(state): State<AppState>,
    Json(input): Json<RegisterInput>,
) -> Result<(StatusCode, Json<UserResponse>), ApiError> {
    validate_username(&input.username).map_err(ApiError::unprocessable)?;
    validate_email(&input.email).map_err(ApiError::unprocessable)?;
    validate_password(&input.password).map_err(ApiError::unprocessable)?;

    {
        let conn = state.db.lock().map_err(|_| ApiError::internal("Internal server error"))?;
        if user_exists(&conn, &input.username, &input.email)? {
            return Err(ApiError::bad_request("Username or email already registered"));
        }
    }

    let hashed_password = hash_password(&input.password)?;
    let now = fmt_db(Utc::now());
    let conn = state.db.lock().map_err(|_| ApiError::internal("Internal server error"))?;
    let insert = conn.execute(
        "INSERT INTO users (username, email, hashed_password, created_at, updated_at) VALUES (?1, ?2, ?3, ?4, ?5)",
        rusqlite::params![input.username, input.email, hashed_password, now, now],
    );
    if let Err(err) = insert {
        let message = err.to_string();
        if message.contains("UNIQUE constraint failed") {
            return Err(ApiError::bad_request("Username or email already registered"));
        }
        return Err(ApiError::from(err));
    }
    let user_id = conn.last_insert_rowid();
    let user = find_user_by_id(&conn, user_id)?
        .ok_or_else(|| ApiError::internal("Failed to load created user"))?;
    Ok((StatusCode::CREATED, Json(UserResponse::from(user))))
}

pub async fn login(
    State(state): State<AppState>,
    Form(form): Form<LoginForm>,
) -> Result<Json<TokenResponse>, ApiError> {
    let user = {
        let conn = state.db.lock().map_err(|_| ApiError::internal("Internal server error"))?;
        find_user_by_username(&conn, &form.username)?
    };
    let Some(user) = user else {
        return Err(ApiError::unauthorized("Incorrect username or password", true));
    };
    if !verify_password(&form.password, &user.hashed_password) {
        return Err(ApiError::unauthorized("Incorrect username or password", true));
    }
    let tokens = create_tokens(&state.config, user.id)?;
    Ok(Json(TokenResponse {
        access_token: tokens.access_token,
        refresh_token: tokens.refresh_token,
        token_type: "bearer".to_string(),
    }))
}

pub async fn refresh(
    State(state): State<AppState>,
    Json(input): Json<RefreshInput>,
) -> Result<Json<TokenResponse>, ApiError> {
    let invalid = || ApiError::unauthorized("Invalid refresh token", true);
    let claims = decode_token(&input.refresh_token, &state.config).map_err(|_| invalid())?;
    if claims.r#type.as_deref() != Some("refresh") {
        return Err(invalid());
    }
    let user_id: i64 = claims.sub.parse().map_err(|_| invalid())?;
    let user = {
        let conn = state.db.lock().map_err(|_| ApiError::internal("Internal server error"))?;
        find_user_by_id(&conn, user_id)?
    };
    if user.is_none() {
        return Err(ApiError::unauthorized("User not found", false));
    }
    let tokens = create_tokens(&state.config, user_id)?;
    Ok(Json(TokenResponse {
        access_token: tokens.access_token,
        refresh_token: tokens.refresh_token,
        token_type: "bearer".to_string(),
    }))
}

pub async fn logout() -> Json<MessageResponse> {
    Json(MessageResponse { message: "Successfully logged out".to_string() })
}

pub async fn me(
    State(state): State<AppState>,
    headers: HeaderMap,
) -> Result<Json<UserResponse>, ApiError> {
    let user = authenticate(&state, &headers)?;
    Ok(Json(UserResponse::from(user)))
}


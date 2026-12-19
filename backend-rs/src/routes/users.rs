use axum::extract::{Path, State};
use axum::http::HeaderMap;
use axum::Json;
use chrono::Utc;
use serde::Deserialize;

use crate::auth::authenticate;
use crate::db::{
    find_user_by_email, find_user_by_id, find_user_by_username, fmt_db, UserRow,
};
use crate::error::ApiError;
use crate::routes::auth::UserResponse;
use crate::validation::{validate_email, validate_username};
use crate::AppState;

#[derive(Debug, Deserialize)]
pub struct UpdateUserInput {
    pub username: Option<String>,
    pub email: Option<String>,
}

pub async fn get_me(
    State(state): State<AppState>,
    headers: HeaderMap,
) -> Result<Json<UserResponse>, ApiError> {
    let user = authenticate(&state, &headers)?;
    Ok(Json(UserResponse::from(user)))
}

pub async fn update_me(
    State(state): State<AppState>,
    headers: HeaderMap,
    Json(input): Json<UpdateUserInput>,
) -> Result<Json<UserResponse>, ApiError> {
    let user = authenticate(&state, &headers)?;

    if let Some(username) = &input.username {
        validate_username(username).map_err(ApiError::unprocessable)?;
    }
    if let Some(email) = &input.email {
        validate_email(email).map_err(ApiError::unprocessable)?;
    }

    let conn = state.db.lock().map_err(|_| ApiError::internal("Internal server error"))?;
    if let Some(username) = &input.username {
        if username != &user.username {
            if let Some(other) = find_user_by_username(&conn, username)? {
                if other.id != user.id {
                    return Err(ApiError::bad_request("Username already taken"));
                }
            }
        }
    }
    if let Some(email) = &input.email {
        if email != &user.email {
            if let Some(other) = find_user_by_email(&conn, email)? {
                if other.id != user.id {
                    return Err(ApiError::bad_request("Email already registered"));
                }
            }
        }
    }

    let username = input.username.unwrap_or(user.username.clone());
    let email = input.email.unwrap_or(user.email.clone());
    let now = fmt_db(Utc::now());
    let update = conn.execute(
        "UPDATE users SET username = ?1, email = ?2, updated_at = ?3 WHERE id = ?4",
        rusqlite::params![username, email, now, user.id],
    );
    if let Err(err) = update {
        let message = err.to_string();
        if message.contains("UNIQUE constraint failed") {
            return Err(ApiError::bad_request("Username or email already registered"));
        }
        return Err(ApiError::from(err));
    }
    let updated: UserRow = find_user_by_id(&conn, user.id)?
        .ok_or_else(|| ApiError::internal("Failed to load updated user"))?;
    Ok(Json(UserResponse::from(updated)))
}

pub async fn get_user(
    State(state): State<AppState>,
    headers: HeaderMap,
    Path(user_id): Path<i64>,
) -> Result<Json<UserResponse>, ApiError> {
    let _current = authenticate(&state, &headers)?;
    let conn = state.db.lock().map_err(|_| ApiError::internal("Internal server error"))?;
    let user = find_user_by_id(&conn, user_id)?
        .ok_or_else(|| ApiError::not_found("User not found"))?;
    Ok(Json(UserResponse::from(user)))
}


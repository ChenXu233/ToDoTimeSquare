use axum::http::{header, HeaderMap};
use chrono::Utc;
use jsonwebtoken::{decode, encode, Algorithm, DecodingKey, EncodingKey, Header, Validation};
use serde::{Deserialize, Serialize};

use crate::config::Config;
use crate::db::{find_user_by_id, UserRow};
use crate::error::ApiError;
use crate::AppState;

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Claims {
    pub sub: String,
    pub exp: usize,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub r#type: Option<String>,
}

pub struct TokenPair {
    pub access_token: String,
    pub refresh_token: String,
}

pub fn create_tokens(config: &Config, user_id: i64) -> Result<TokenPair, ApiError> {
    let now = Utc::now().timestamp();
    let access_exp = now + config.access_token_expire_minutes * 60;
    let refresh_exp = now + config.refresh_token_expire_days * 86_400;
    if access_exp < 0 || refresh_exp < 0 {
        return Err(ApiError::internal("Token lifetime configuration is invalid"));
    }
    let key = EncodingKey::from_secret(config.secret_key.as_bytes());

    let access_claims = Claims { sub: user_id.to_string(), exp: access_exp as usize, r#type: None };
    let access_token = encode(&Header::new(Algorithm::HS256), &access_claims, &key)
        .map_err(|err| {
            eprintln!("failed to encode access token: {err}");
            ApiError::internal("Failed to create access token")
        })?;

    let refresh_claims =
        Claims { sub: user_id.to_string(), exp: refresh_exp as usize, r#type: Some("refresh".to_string()) };
    let refresh_token = encode(&Header::new(Algorithm::HS256), &refresh_claims, &key)
        .map_err(|err| {
            eprintln!("failed to encode refresh token: {err}");
            ApiError::internal("Failed to create refresh token")
        })?;

    Ok(TokenPair { access_token, refresh_token })
}

pub fn decode_token(token: &str, config: &Config) -> Result<Claims, jsonwebtoken::errors::Error> {
    let mut validation = Validation::new(Algorithm::HS256);
    validation.leeway = 0;
    validation.validate_exp = true;
    let data = decode::<Claims>(
        token,
        &DecodingKey::from_secret(config.secret_key.as_bytes()),
        &validation,
    )?;
    Ok(data.claims)
}

pub fn hash_password(password: &str) -> Result<String, ApiError> {
    bcrypt::hash(password, bcrypt::DEFAULT_COST).map_err(|err| {
        eprintln!("failed to hash password: {err}");
        ApiError::internal("Failed to hash password")
    })
}

pub fn verify_password(password: &str, hashed_password: &str) -> bool {
    bcrypt::verify(password, hashed_password).unwrap_or(false)
}

/// Extract and validate a bearer access token, then load the matching user.
pub fn authenticate(state: &AppState, headers: &HeaderMap) -> Result<UserRow, ApiError> {
    let raw = headers
        .get(header::AUTHORIZATION)
        .and_then(|value| value.to_str().ok())
        .ok_or_else(|| ApiError::unauthorized("Not authenticated", true))?;

    let mut parts = raw.splitn(2, ' ');
    let scheme = parts.next().unwrap_or("");
    let token = parts.next().unwrap_or("").trim();
    if !scheme.eq_ignore_ascii_case("bearer") || token.is_empty() {
        return Err(ApiError::unauthorized("Not authenticated", true));
    }

    let claims = decode_token(token, &state.config)
        .map_err(|_| ApiError::unauthorized("Could not validate credentials", true))?;
    if claims.r#type.as_deref() == Some("refresh") {
        return Err(ApiError::unauthorized("Could not validate credentials", true));
    }
    let user_id: i64 = claims
        .sub
        .parse()
        .map_err(|_| ApiError::unauthorized("Could not validate credentials", true))?;

    let conn = state.db.lock().map_err(|_| ApiError::internal("Internal server error"))?;
    let user = find_user_by_id(&conn, user_id)
        .map_err(|_| ApiError::unauthorized("Could not validate credentials", true))?;
    user.ok_or_else(|| ApiError::unauthorized("Could not validate credentials", true))
}


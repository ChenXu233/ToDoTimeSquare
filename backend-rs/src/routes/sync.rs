use axum::extract::{Query, State};
use axum::http::HeaderMap;
use axum::Json;
use serde::Deserialize;
use serde_json::{json, Value};

use crate::auth::authenticate;
use crate::error::ApiError;
use crate::sync_service::{
    get_sync_logs, get_sync_status, handle_sync, resolve_conflict, ConflictResolveRequest,
    SyncLogsResponse, SyncRequest, SyncResponse, SyncStatusResponse,
};
use crate::AppState;

#[derive(Debug, Deserialize)]
pub struct LogsQuery {
    pub limit: Option<i64>,
}

pub async fn sync_data(
    State(state): State<AppState>,
    headers: HeaderMap,
    Json(request): Json<SyncRequest>,
) -> Result<Json<SyncResponse>, ApiError> {
    let user = authenticate(&state, &headers)?;
    if request.user_id != user.id.to_string() {
        return Err(ApiError::forbidden("User ID mismatch"));
    }
    let conn = state.db.lock().map_err(|_| ApiError::internal("Internal server error"))?;
    Ok(Json(handle_sync(&conn, &request)))
}

pub async fn resolve(
    State(state): State<AppState>,
    headers: HeaderMap,
    Json(request): Json<ConflictResolveRequest>,
) -> Result<Json<Value>, ApiError> {
    let user = authenticate(&state, &headers)?;
    let conn = state.db.lock().map_err(|_| ApiError::internal("Internal server error"))?;
    match resolve_conflict(&conn, &user.id.to_string(), &request) {
        Ok(true) => Ok(Json(json!({ "message": "Conflict resolved successfully" }))),
        Ok(false) | Err(_) => Err(ApiError::internal("Failed to resolve conflict")),
    }
}

pub async fn status(
    State(state): State<AppState>,
    headers: HeaderMap,
) -> Result<Json<SyncStatusResponse>, ApiError> {
    let user = authenticate(&state, &headers)?;
    let conn = state.db.lock().map_err(|_| ApiError::internal("Internal server error"))?;
    Ok(Json(get_sync_status(&conn, &user.id.to_string())?))
}

pub async fn logs(
    State(state): State<AppState>,
    headers: HeaderMap,
    Query(query): Query<LogsQuery>,
) -> Result<Json<SyncLogsResponse>, ApiError> {
    let user = authenticate(&state, &headers)?;
    let limit = query.limit.unwrap_or(20);
    let conn = state.db.lock().map_err(|_| ApiError::internal("Internal server error"))?;
    let logs = get_sync_logs(&conn, &user.id.to_string(), limit)?;
    Ok(Json(SyncLogsResponse { logs }))
}


use chrono::{DateTime, Utc};
use rusqlite::{params, Connection, OptionalExtension};
use serde::{Deserialize, Serialize};
use serde_json::{Map, Value};

use crate::db::{fmt_db, ms_to_db_time, parse_db_time, utc_now};

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct SyncRecord {
    pub id: String,
    pub entity_type: String,
    pub entity_id: String,
    pub operation: String,
    #[serde(default)]
    pub data: Option<Value>,
    pub timestamp: i64,
    pub version: i64,
}

#[derive(Debug, Deserialize)]
pub struct SyncRequest {
    pub client_timestamp: i64,
    #[serde(default)]
    pub records: Vec<SyncRecord>,
    pub user_id: String,
    pub device_id: String,
}

#[derive(Debug, Serialize)]
pub struct ConflictInfo {
    pub entity_type: String,
    pub entity_id: String,
    pub local_version: i64,
    pub server_version: i64,
    pub local_data: Value,
    pub server_data: Value,
    pub local_timestamp: i64,
    pub server_timestamp: i64,
}

#[derive(Debug, Serialize)]
pub struct SyncResponse {
    pub success: bool,
    pub server_timestamp: i64,
    pub client_applied: i64,
    pub server_records: Vec<SyncRecord>,
    pub conflicts: Vec<ConflictInfo>,
    pub message: Option<String>,
}

#[derive(Debug, Deserialize)]
pub struct ConflictResolveRequest {
    pub entity_type: String,
    pub entity_id: String,
    pub keep_local: bool,
    #[serde(default)]
    pub local_data: Option<Value>,
}

#[derive(Debug, Serialize)]
pub struct SyncStatusResponse {
    pub last_sync_timestamp: Option<i64>,
    pub pending_changes: i64,
    pub conflicts_count: i64,
    pub sync_enabled: bool,
}

#[derive(Debug, Serialize)]
pub struct SyncLogOut {
    pub id: i64,
    pub device_id: String,
    pub sync_timestamp: i64,
    pub records_sent: i64,
    pub records_received: i64,
    pub conflicts_count: i64,
    pub status: String,
    pub created_at: String,
}

#[derive(Debug, Serialize)]
pub struct SyncLogsResponse {
    pub logs: Vec<SyncLogOut>,
}

fn empty_object() -> Value {
    Value::Object(Map::new())
}

/// Python truthiness for the JSON values accepted as sync payload data.
fn is_truthy(value: &Value) -> bool {
    match value {
        Value::Null => false,
        Value::Bool(b) => *b,
        Value::Number(n) => n.as_f64().map(|v| v != 0.0).unwrap_or(true),
        Value::String(s) => !s.is_empty(),
        Value::Array(items) => !items.is_empty(),
        Value::Object(map) => !map.is_empty(),
    }
}

fn data_to_db_string(data: &Option<Value>) -> String {
    match data {
        Some(value) if is_truthy(value) => serde_json::to_string(value).unwrap_or_else(|_| "{}".to_string()),
        _ => "{}".to_string(),
    }
}

fn data_to_output(data: &Option<Value>) -> Value {
    match data {
        Some(value) if !value.is_null() => value.clone(),
        _ => empty_object(),
    }
}

fn parse_data_column(raw: Option<String>) -> Value {
    match raw {
        Some(text) if !text.is_empty() => serde_json::from_str::<Value>(&text).unwrap_or_else(|_| empty_object()),
        _ => empty_object(),
    }
}

fn timestamp_ms(dt: DateTime<Utc>) -> i64 {
    dt.timestamp_millis()
}

fn apply_client_records(conn: &Connection, user_id: &str, records: &[SyncRecord]) -> i64 {
    let mut applied = 0i64;
    for record in records {
        match apply_one_record(conn, user_id, record) {
            Ok(()) => applied += 1,
            Err(err) => eprintln!("Failed to apply sync record {}: {err}", record.id),
        }
    }
    applied
}

fn apply_one_record(conn: &Connection, user_id: &str, record: &SyncRecord) -> rusqlite::Result<()> {
    let existing_id: Option<i64> = conn
        .query_row(
            "SELECT id FROM sync_entities WHERE user_id = ?1 AND entity_type = ?2 AND entity_id = ?3 LIMIT 1",
            params![user_id, record.entity_type, record.entity_id],
            |row| row.get(0),
        )
        .optional()?;
    let now = fmt_db(utc_now());

    match record.operation.as_str() {
        "create" | "update" => {
            let data = data_to_db_string(&record.data);
            if let Some(id) = existing_id {
                conn.execute(
                    "UPDATE sync_entities SET data = ?1, version = ?2, is_deleted = 0, updated_at = ?3 WHERE id = ?4",
                    params![data, record.version, now, id],
                )?;
            } else {
                conn.execute(
                    "INSERT INTO sync_entities (user_id, entity_type, entity_id, data, version, is_deleted, created_at, updated_at) \
                     VALUES (?1, ?2, ?3, ?4, ?5, 0, ?6, ?6)",
                    params![user_id, record.entity_type, record.entity_id, data, record.version, now],
                )?;
            }
        }
        "delete" => {
            if let Some(id) = existing_id {
                conn.execute(
                    "UPDATE sync_entities SET is_deleted = 1, updated_at = ?1 WHERE id = ?2",
                    params![now, id],
                )?;
            }
        }
        // The Python implementation silently accepts unknown operations (still counting them applied).
        _ => {}
    }
    Ok(())
}

fn get_server_changes(
    conn: &Connection,
    user_id: &str,
    since_timestamp_ms: i64,
    server_time_ms: i64,
) -> rusqlite::Result<Vec<SyncRecord>> {
    let since_str = ms_to_db_time(since_timestamp_ms);
    let mut stmt = conn.prepare(
        "SELECT entity_type, entity_id, data, version, is_deleted, updated_at \
         FROM sync_entities WHERE user_id = ?1 AND updated_at > ?2 ORDER BY updated_at ASC, id ASC",
    )?;
    let rows = stmt.query_map(params![user_id, since_str], |row| {
        let entity_type: String = row.get(0)?;
        let entity_id: String = row.get(1)?;
        let data_raw: Option<String> = row.get(2)?;
        let version: i64 = row.get(3)?;
        let is_deleted: bool = row.get::<_, i64>(4)? != 0;
        let updated_at_raw: String = row.get(5)?;
        Ok((entity_type, entity_id, data_raw, version, is_deleted, updated_at_raw))
    })?;

    let mut records = Vec::new();
    for row in rows {
        let (entity_type, entity_id, data_raw, version, is_deleted, updated_at_raw) = row?;
        let (operation, data) = if is_deleted {
            ("delete".to_string(), empty_object())
        } else {
            ("update".to_string(), parse_data_column(data_raw))
        };
        let timestamp = parse_db_time(&updated_at_raw).map(timestamp_ms).unwrap_or(server_time_ms);
        records.push(SyncRecord {
            id: format!("{entity_type}_{entity_id}"),
            entity_type,
            entity_id,
            operation,
            data: Some(data),
            timestamp,
            version,
        });
    }
    Ok(records)
}

fn detect_conflicts(
    conn: &Connection,
    user_id: &str,
    client_records: &[SyncRecord],
    client_timestamp_ms: i64,
) -> rusqlite::Result<Vec<ConflictInfo>> {
    let mut conflicts = Vec::new();
    let Some(since_dt) = DateTime::<Utc>::from_timestamp_millis(client_timestamp_ms) else {
        return Ok(conflicts);
    };

    for record in client_records {
        if record.operation == "create" {
            continue;
        }
        let server: Option<(Option<String>, i64, i64, String)> = conn
            .query_row(
                "SELECT data, version, is_deleted, updated_at FROM sync_entities \
                 WHERE user_id = ?1 AND entity_type = ?2 AND entity_id = ?3 LIMIT 1",
                params![user_id, record.entity_type, record.entity_id],
                |row| {
                    Ok((
                        row.get::<_, Option<String>>(0)?,
                        row.get::<_, i64>(1)?,
                        row.get::<_, i64>(2)?,
                        row.get::<_, String>(3)?,
                    ))
                },
            )
            .optional()?;
        let Some((data_raw, server_version, is_deleted, updated_at_raw)) = server else {
            continue;
        };
        let updated_dt = parse_db_time(&updated_at_raw);
        let server_ts = updated_dt.map(timestamp_ms).unwrap_or(0);

        if is_deleted != 0 && record.operation == "update" {
            conflicts.push(ConflictInfo {
                entity_type: record.entity_type.clone(),
                entity_id: record.entity_id.clone(),
                local_version: record.version,
                server_version,
                local_data: data_to_output(&record.data),
                server_data: empty_object(),
                local_timestamp: record.timestamp,
                server_timestamp: server_ts,
            });
            continue;
        }

        let both_modified = is_deleted == 0
            && record.operation == "update"
            && updated_dt.map(|dt| dt > since_dt).unwrap_or(false)
            && record.timestamp > server_ts;
        if both_modified {
            let server_data = parse_data_column(data_raw);
            let local_raw = record.data.clone().unwrap_or(Value::Null);
            if local_raw != server_data {
                conflicts.push(ConflictInfo {
                    entity_type: record.entity_type.clone(),
                    entity_id: record.entity_id.clone(),
                    local_version: record.version,
                    server_version,
                    local_data: data_to_output(&record.data),
                    server_data,
                    local_timestamp: record.timestamp,
                    server_timestamp: server_ts,
                });
            }
        }
    }
    Ok(conflicts)
}

fn log_sync(
    conn: &Connection,
    user_id: &str,
    device_id: &str,
    sync_timestamp: i64,
    records_sent: usize,
    records_received: usize,
    conflicts_count: usize,
    status: &str,
) -> rusqlite::Result<()> {
    conn.execute(
        "INSERT INTO sync_logs (user_id, device_id, sync_timestamp, records_sent, records_received, conflicts_count, status, created_at) \
         VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8)",
        params![
            user_id,
            device_id,
            sync_timestamp,
            records_sent as i64,
            records_received as i64,
            conflicts_count as i64,
            status,
            fmt_db(utc_now())
        ],
    )?;
    Ok(())
}

pub fn handle_sync(conn: &Connection, request: &SyncRequest) -> SyncResponse {
    let server_timestamp = Utc::now().timestamp_millis();
    let user_id = request.user_id.as_str();

    let result: rusqlite::Result<(i64, Vec<SyncRecord>, Vec<ConflictInfo>)> = (|| {
        let applied = apply_client_records(conn, user_id, &request.records);
        let server_records =
            get_server_changes(conn, user_id, request.client_timestamp, server_timestamp)?;
        let conflicts = detect_conflicts(conn, user_id, &request.records, request.client_timestamp)?;
        let status = if conflicts.is_empty() { "success" } else { "partial" };
        log_sync(
            conn,
            user_id,
            &request.device_id,
            server_timestamp,
            request.records.len(),
            server_records.len(),
            conflicts.len(),
            status,
        )?;
        Ok((applied, server_records, conflicts))
    })();

    match result {
        Ok((client_applied, server_records, conflicts)) => SyncResponse {
            success: true,
            server_timestamp,
            client_applied,
            server_records,
            conflicts,
            message: None,
        },
        Err(err) => {
            eprintln!("Sync error: {err}");
            let _ = log_sync(
                conn,
                user_id,
                &request.device_id,
                server_timestamp,
                request.records.len(),
                0,
                0,
                "error",
            );
            SyncResponse {
                success: false,
                server_timestamp,
                client_applied: 0,
                server_records: Vec::new(),
                conflicts: Vec::new(),
                message: Some(format!("Sync failed: {err}")),
            }
        }
    }
}

pub fn resolve_conflict(
    conn: &Connection,
    user_id: &str,
    request: &ConflictResolveRequest,
) -> rusqlite::Result<bool> {
    let existing_id: Option<(i64, i64)> = conn
        .query_row(
            "SELECT id, version FROM sync_entities WHERE user_id = ?1 AND entity_type = ?2 AND entity_id = ?3 LIMIT 1",
            params![user_id, request.entity_type, request.entity_id],
            |row| Ok((row.get(0)?, row.get(1)?)),
        )
        .optional()?;
    let now = fmt_db(utc_now());

    let keep_local_data = request.keep_local
        && request.local_data.as_ref().map(is_truthy).unwrap_or(false);
    if keep_local_data {
        let local_data = request.local_data.as_ref().unwrap();
        let data = serde_json::to_string(local_data).unwrap_or_else(|_| "{}".to_string());
        if let Some((id, version)) = existing_id {
            conn.execute(
                "UPDATE sync_entities SET data = ?1, version = ?2, is_deleted = 0, updated_at = ?3 WHERE id = ?4",
                params![data, version + 1, now, id],
            )?;
        } else {
            conn.execute(
                "INSERT INTO sync_entities (user_id, entity_type, entity_id, data, version, is_deleted, created_at, updated_at) \
                 VALUES (?1, ?2, ?3, ?4, 1, 0, ?5, ?5)",
                params![user_id, request.entity_type, request.entity_id, data, now],
            )?;
        }
    } else if let Some((id, _)) = existing_id {
        conn.execute(
            "UPDATE sync_entities SET is_deleted = 1, updated_at = ?1 WHERE id = ?2",
            params![now, id],
        )?;
    }
    Ok(true)
}

pub fn get_sync_status(conn: &Connection, user_id: &str) -> rusqlite::Result<SyncStatusResponse> {
    let last_sync_timestamp: Option<i64> = conn
        .query_row(
            "SELECT sync_timestamp FROM sync_logs WHERE user_id = ?1 ORDER BY created_at DESC, id DESC LIMIT 1",
            params![user_id],
            |row| row.get(0),
        )
        .optional()?;
    Ok(SyncStatusResponse {
        last_sync_timestamp,
        pending_changes: 0,
        conflicts_count: 0,
        sync_enabled: true,
    })
}

pub fn get_sync_logs(conn: &Connection, user_id: &str, limit: i64) -> rusqlite::Result<Vec<SyncLogOut>> {
    let mut stmt = conn.prepare(
        "SELECT id, device_id, sync_timestamp, records_sent, records_received, conflicts_count, status, created_at \
         FROM sync_logs WHERE user_id = ?1 ORDER BY created_at DESC, id DESC LIMIT ?2",
    )?;
    let rows = stmt.query_map(params![user_id, limit], |row| {
        let created_at_raw: String = row.get(7)?;
        Ok(SyncLogOut {
            id: row.get(0)?,
            device_id: row.get(1)?,
            sync_timestamp: row.get(2)?,
            records_sent: row.get(3)?,
            records_received: row.get(4)?,
            conflicts_count: row.get(5)?,
            status: row.get(6)?,
            created_at: crate::db::iso_naive_utc(&created_at_raw),
        })
    })?;
    let mut logs = Vec::new();
    for row in rows {
        logs.push(row?);
    }
    Ok(logs)
}


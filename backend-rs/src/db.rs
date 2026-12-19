use std::path::Path;

use chrono::{DateTime, NaiveDateTime, SecondsFormat, Utc};
use rusqlite::{params, Connection, OptionalExtension, Row};

pub const DB_TIME_FORMAT: &str = "%Y-%m-%d %H:%M:%S%.6f";

pub fn utc_now() -> DateTime<Utc> {
    Utc::now()
}

pub fn now_ms() -> i64 {
    Utc::now().timestamp_millis()
}

/// Format a UTC instant exactly like SQLAlchemy stores it in SQLite (naive UTC, microseconds).
pub fn fmt_db(dt: DateTime<Utc>) -> String {
    dt.format(DB_TIME_FORMAT).to_string()
}

pub fn parse_db_time(raw: &str) -> Option<DateTime<Utc>> {
    NaiveDateTime::parse_from_str(raw, DB_TIME_FORMAT)
        .or_else(|_| NaiveDateTime::parse_from_str(raw, "%Y-%m-%d %H:%M:%S"))
        .ok()
        .map(|naive| naive.and_utc())
}

/// ISO-8601 rendering without timezone suffix, matching Python's naive datetime.isoformat().
pub fn iso_naive_utc(raw: &str) -> String {
    match parse_db_time(raw) {
        Some(dt) => dt.format("%Y-%m-%dT%H:%M:%S%.6f").to_string(),
        None => raw.to_string(),
    }
}

pub fn ms_to_db_time(ms: i64) -> String {
    let secs = ms.div_euclid(1000);
    let millis = ms.rem_euclid(1000) as u32;
    match DateTime::<Utc>::from_timestamp(secs, millis * 1_000_000) {
        Some(dt) => fmt_db(dt),
        None => fmt_db(DateTime::<Utc>::UNIX_EPOCH),
    }
}

pub fn open_database(path: &Path) -> rusqlite::Result<Connection> {
    if let Some(parent) = path.parent() {
        if !parent.as_os_str().is_empty() {
            let _ = std::fs::create_dir_all(parent);
        }
    }
    let conn = Connection::open(path)?;
    conn.busy_timeout(std::time::Duration::from_secs(5))?;
    conn.pragma_update(None, "journal_mode", "WAL")?;
    conn.pragma_update(None, "synchronous", "NORMAL")?;
    // Keep SQLite's page cache small so RSS stays well under the 20MB budget.
    conn.pragma_update(None, "cache_size", -2000)?;
    conn.pragma_update(None, "temp_store", "FILE")?;
    init_schema(&conn)?;
    Ok(conn)
}

pub fn init_schema(conn: &Connection) -> rusqlite::Result<()> {
    conn.execute_batch(
        r#"
        CREATE TABLE IF NOT EXISTS users (
            id INTEGER NOT NULL,
            username VARCHAR(50) NOT NULL,
            email VARCHAR(100) NOT NULL,
            hashed_password VARCHAR(255) NOT NULL,
            created_at DATETIME NOT NULL,
            updated_at DATETIME NOT NULL,
            PRIMARY KEY (id)
        );
        CREATE UNIQUE INDEX IF NOT EXISTS ix_users_username ON users (username);
        CREATE UNIQUE INDEX IF NOT EXISTS ix_users_email ON users (email);
        CREATE INDEX IF NOT EXISTS ix_users_id ON users (id);

        CREATE TABLE IF NOT EXISTS sync_entities (
            id INTEGER NOT NULL,
            user_id VARCHAR(255) NOT NULL,
            entity_type VARCHAR(50) NOT NULL,
            entity_id VARCHAR(255) NOT NULL,
            data TEXT,
            version INTEGER NOT NULL,
            is_deleted BOOLEAN NOT NULL,
            created_at DATETIME NOT NULL,
            updated_at DATETIME NOT NULL,
            PRIMARY KEY (id)
        );
        CREATE INDEX IF NOT EXISTS ix_sync_entities_entity_type ON sync_entities (entity_type);
        CREATE INDEX IF NOT EXISTS ix_sync_entities_user_id ON sync_entities (user_id);

        CREATE TABLE IF NOT EXISTS sync_logs (
            id INTEGER NOT NULL,
            user_id VARCHAR(100) NOT NULL,
            device_id VARCHAR(100) NOT NULL,
            sync_timestamp INTEGER NOT NULL,
            records_sent INTEGER NOT NULL,
            records_received INTEGER NOT NULL,
            conflicts_count INTEGER NOT NULL,
            status VARCHAR(20) NOT NULL,
            created_at DATETIME NOT NULL,
            PRIMARY KEY (id)
        );
        CREATE INDEX IF NOT EXISTS ix_sync_logs_device_id ON sync_logs (device_id);
        CREATE INDEX IF NOT EXISTS ix_sync_logs_user_id ON sync_logs (user_id);
        "#,
    )
}

#[derive(Debug, Clone)]
pub struct UserRow {
    pub id: i64,
    pub username: String,
    pub email: String,
    pub hashed_password: String,
    pub created_at: String,
    pub updated_at: String,
}

pub fn user_from_row(row: &Row<'_>) -> rusqlite::Result<UserRow> {
    Ok(UserRow {
        id: row.get(0)?,
        username: row.get(1)?,
        email: row.get(2)?,
        hashed_password: row.get(3)?,
        created_at: row.get(4)?,
        updated_at: row.get(5)?,
    })
}

const USER_COLUMNS: &str = "id, username, email, hashed_password, created_at, updated_at";

pub fn find_user_by_username(conn: &Connection, username: &str) -> rusqlite::Result<Option<UserRow>> {
    conn.query_row(
        &format!("SELECT {USER_COLUMNS} FROM users WHERE username = ?1 LIMIT 1"),
        params![username],
        user_from_row,
    )
    .optional()
}

pub fn find_user_by_id(conn: &Connection, user_id: i64) -> rusqlite::Result<Option<UserRow>> {
    conn.query_row(
        &format!("SELECT {USER_COLUMNS} FROM users WHERE id = ?1 LIMIT 1"),
        params![user_id],
        user_from_row,
    )
    .optional()
}

pub fn user_exists(conn: &Connection, username: &str, email: &str) -> rusqlite::Result<bool> {
    let found: Option<i64> = conn
        .query_row(
            "SELECT id FROM users WHERE username = ?1 OR email = ?2 LIMIT 1",
            params![username, email],
            |row| row.get(0),
        )
        .optional()?;
    Ok(found.is_some())
}

pub fn find_user_by_email(conn: &Connection, email: &str) -> rusqlite::Result<Option<UserRow>> {
    conn.query_row(
        &format!("SELECT {USER_COLUMNS} FROM users WHERE email = ?1 LIMIT 1"),
        params![email],
        user_from_row,
    )
    .optional()
}

pub fn digits_iso_from_unix(secs: i64) -> String {
    DateTime::<Utc>::from_timestamp(secs, 0)
        .map(|dt| dt.to_rfc3339_opts(SecondsFormat::Secs, true))
        .unwrap_or_default()
}


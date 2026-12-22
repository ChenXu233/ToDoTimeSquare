use std::env;
use std::path::PathBuf;

pub const DEV_SECRET: &str = "dev-only-insecure-secret-key";

const INSECURE_SECRETS: &[&str] = &[
    DEV_SECRET,
    "your-secret-key-change-in-production",
    "change-me",
    "secret",
];

#[derive(Debug, Clone)]
pub struct Config {
    pub environment: String,
    pub secret_key: String,
    pub access_token_expire_minutes: i64,
    pub refresh_token_expire_days: i64,
    pub database_path: PathBuf,
    pub cors_origins: Vec<String>,
    pub host: String,
    pub port: u16,
}

impl Config {
    pub fn from_env() -> Result<Self, String> {
        let environment = env::var("ENVIRONMENT").unwrap_or_else(|_| "development".to_string());
        let raw_secret = env::var("JWT_SECRET_KEY")
            .ok()
            .filter(|v| !v.trim().is_empty())
            .or_else(|| env::var("SECRET_KEY").ok())
            .unwrap_or_default();
        let secret_key = raw_secret.trim().to_string();
        let is_production = is_production_env(&environment);
        let secret_key = if is_production {
            if secret_key.is_empty() {
                return Err("JWT_SECRET_KEY must be set in production".to_string());
            }
            if secret_key.to_lowercase() == "secret"
                || INSECURE_SECRETS.contains(&secret_key.to_lowercase().as_str())
                || secret_key.chars().count() < 16
            {
                return Err(
                    "JWT_SECRET_KEY must be a strong non-placeholder value (at least 16 characters) in production"
                        .to_string(),
                );
            }
            secret_key
        } else if secret_key.is_empty() {
            DEV_SECRET.to_string()
        } else {
            secret_key
        };

        let access_token_expire_minutes = parse_env::<i64>("ACCESS_TOKEN_EXPIRE_MINUTES", 15)?;
        let refresh_token_expire_days = parse_env::<i64>("REFRESH_TOKEN_EXPIRE_DAYS", 7)?;
        let database_path = env::var("DATABASE_PATH")
            .ok()
            .filter(|v| !v.trim().is_empty())
            .map(PathBuf::from)
            .unwrap_or_else(|| PathBuf::from("data/todo_time_square.db"));
        let cors_raw = env::var("CORS_ORIGINS")
            .unwrap_or_else(|_| "http://localhost:8000,http://127.0.0.1:8000".to_string());
        let cors_origins = resolve_cors_origins(&environment, &cors_raw)?;
        let host = env::var("HOST").unwrap_or_else(|_| "0.0.0.0".to_string());
        let port = parse_env::<u16>("PORT", 8000)?;

        Ok(Config {
            environment,
            secret_key,
            access_token_expire_minutes,
            refresh_token_expire_days,
            database_path,
            cors_origins,
            host,
            port,
        })
    }

    pub fn is_production(&self) -> bool {
        is_production_env(&self.environment)
    }

    pub fn for_tests(database_path: PathBuf, secret_key: &str, cors_origins: &str) -> Self {
        Config {
            environment: "test".to_string(),
            secret_key: secret_key.to_string(),
            access_token_expire_minutes: 15,
            refresh_token_expire_days: 7,
            database_path,
            cors_origins: parse_cors_origins(cors_origins),
            host: "127.0.0.1".to_string(),
            port: 0,
        }
    }
}

pub fn is_production_env(environment: &str) -> bool {
    matches!(environment.trim().to_lowercase().as_str(), "production" | "prod")
}

pub fn parse_cors_origins(raw: &str) -> Vec<String> {
    raw.split(',')
        .map(|origin| origin.trim().trim_end_matches('/').to_string())
        .filter(|origin| !origin.is_empty())
        .collect()
}

pub fn resolve_cors_origins(environment: &str, raw: &str) -> Result<Vec<String>, String> {
    let origins = parse_cors_origins(raw);
    if is_production_env(environment) && origins.iter().any(|origin| origin == "*") {
        return Err(
            "CORS_ORIGINS must list explicit origins in production (wildcard '*' is not allowed)".to_string(),
        );
    }
    Ok(origins)
}

fn parse_env<T: std::str::FromStr>(name: &str, default: T) -> Result<T, String> {
    match env::var(name) {
        Ok(raw) if !raw.trim().is_empty() => raw
            .trim()
            .parse::<T>()
            .map_err(|_| format!("invalid value for {name}: {raw}")),
        _ => Ok(default),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn cors_origins_are_trimmed_and_normalized() {
        assert_eq!(
            parse_cors_origins("https://app.example.com, https://admin.example.com/ ,"),
            vec!["https://app.example.com", "https://admin.example.com"]
        );
    }

    #[test]
    fn production_env_detection() {
        assert!(is_production_env("production"));
        assert!(is_production_env(" PROD "));
        assert!(!is_production_env("development"));
        assert!(!is_production_env("test"));
    }

    #[test]
    fn production_rejects_wildcard_cors_origin() {
        for env in ["production", "PROD", " prod "] {
            assert!(resolve_cors_origins(env, "*").is_err());
            assert!(resolve_cors_origins(env, "https://app.example.com, *").is_err());
        }
        assert_eq!(
            resolve_cors_origins("production", "https://app.example.com, https://admin.example.com/").unwrap(),
            vec!["https://app.example.com", "https://admin.example.com"]
        );
    }

    #[test]
    fn development_still_allows_wildcard_cors_origin() {
        assert_eq!(resolve_cors_origins("development", "*").unwrap(), vec!["*"]);
        assert_eq!(resolve_cors_origins("test", "*").unwrap(), vec!["*"]);
    }
}

/// Validation helpers mirroring the Pydantic schemas of the original backend.

pub fn validate_username(username: &str) -> Result<(), String> {
    let len = username.chars().count();
    if len < 3 {
        return Err("Username must be at least 3 characters long".to_string());
    }
    if len > 50 {
        return Err("Username must be at most 50 characters long".to_string());
    }
    Ok(())
}

pub fn validate_email(email: &str) -> Result<(), String> {
    if email.is_empty() || email.chars().count() > 254 {
        return Err("Invalid email address".to_string());
    }
    if email.chars().any(|c| c.is_whitespace() || c.is_control()) {
        return Err("Invalid email address".to_string());
    }
    let mut parts = email.split('@');
    let local = parts.next().unwrap_or("");
    let domain = match parts.next() {
        Some(value) => value,
        None => return Err("Invalid email address".to_string()),
    };
    if parts.next().is_some() || local.is_empty() || local.len() > 64 || domain.is_empty() {
        return Err("Invalid email address".to_string());
    }
    if domain.len() > 253
        || !domain.contains('.')
        || domain.starts_with('.')
        || domain.ends_with('.')
        || domain.contains("..")
    {
        return Err("Invalid email address".to_string());
    }
    let labels_valid = domain
        .split('.')
        .all(|label| !label.is_empty() && label.len() <= 63 && !label.starts_with('-') && !label.ends_with('-'));
    let tld = domain.rsplit('.').next().unwrap_or("");
    if !labels_valid || tld.len() < 2 || !tld.chars().all(|c| c.is_ascii_alphabetic()) {
        return Err("Invalid email address".to_string());
    }
    let local_valid = local
        .chars()
        .all(|c| c.is_ascii_alphanumeric() || ".-_+%".contains(c));
    if !local_valid {
        return Err("Invalid email address".to_string());
    }
    Ok(())
}

pub fn validate_password(password: &str) -> Result<(), String> {
    let len = password.chars().count();
    if len < 6 {
        return Err("Password must be at least 6 characters long".to_string());
    }
    if len > 100 {
        return Err("Password must be at most 100 characters long".to_string());
    }
    Ok(())
}


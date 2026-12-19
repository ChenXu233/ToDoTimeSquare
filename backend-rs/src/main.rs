use std::process::exit;

use tokio::net::TcpListener;
use todotime_server::config::Config;
use todotime_server::{build_router, AppState};

#[tokio::main(flavor = "current_thread")]
async fn main() {
    let config = match Config::from_env() {
        Ok(config) => config,
        Err(err) => {
            eprintln!("configuration error: {err}");
            exit(1);
        }
    };
    let address = format!("{}:{}", config.host, config.port);
    let state = match AppState::new(config) {
        Ok(state) => state,
        Err(err) => {
            eprintln!("startup error: {err}");
            exit(1);
        }
    };
    let app = build_router(state);
    let listener = match TcpListener::bind(&address).await {
        Ok(listener) => listener,
        Err(err) => {
            eprintln!("failed to bind {address}: {err}");
            exit(1);
        }
    };
    eprintln!("todotime-server listening on http://{address}");
    if let Err(err) = axum::serve(listener, app).with_graceful_shutdown(shutdown_signal()).await {
        eprintln!("server error: {err}");
        exit(1);
    }
}

async fn shutdown_signal() {
    let ctrl_c = async {
        let _ = tokio::signal::ctrl_c().await;
    };
    #[cfg(unix)]
    let terminate = async {
        if let Ok(mut signal) = tokio::signal::unix::signal(tokio::signal::unix::SignalKind::terminate()) {
            signal.recv().await;
        }
    };
    #[cfg(not(unix))]
    let terminate = std::future::pending::<()>();
    tokio::select! {
        _ = ctrl_c => {},
        _ = terminate => {},
    }
}


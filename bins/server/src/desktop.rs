//! Desktop mode: no Telegram sign-in, every browser id gets its own account.
//!
//! When `TRADOOR_DESKTOP_MODE=true`:
//! - The Telegram sign-in flow is skipped entirely
//! - Every browser id (x-tradoor-owner) is treated as an account id
//! - Journal, training, flow, favourites work without signing in
//! - `TRADOOR_DESKTOP_WIPE=true` clears journal/training on boot

use axum::extract::{Request, State};
use axum::http::HeaderValue;
use axum::middleware::Next;
use axum::response::Response;

use crate::api::{AppState, OWNER_HEADER, valid_owner};

/// Middleware for desktop mode: every browser id becomes an account.
/// Runs before the regular session middleware.
pub async fn desktop_mode_middleware(State(state): State<AppState>, mut req: Request, next: Next) -> Response {
    let desktop_mode = state.desktop_mode;

    if !desktop_mode {
        return next.run(req).await;
    }

    // In desktop mode, the x-tradoor-owner header IS the account id.
    // If it's valid, treat it as an account (like a session would).
    if let Some(id) = req.headers().get(OWNER_HEADER).and_then(|v| v.to_str().ok()) {
        if valid_owner(id) {
            // Write the owner over whatever came in (same as session middleware does for accounts)
            if let Ok(v) = HeaderValue::from_str(id) {
                req.headers_mut().insert(OWNER_HEADER, v);
            }
        }
    }

    next.run(req).await
}

#[cfg(test)]
mod tests {
    use super::*;
    use axum::http::HeaderMap;

    #[test]
    fn valid_owner_works() {
        assert!(valid_owner("e6a9ab8350808f3e8e1d6ae47f423b31"));
        assert!(!valid_owner("short"));
        assert!(!valid_owner("has spaces in it"));
    }
}
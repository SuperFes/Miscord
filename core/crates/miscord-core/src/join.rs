//! Joining a friend's game, as Discord's Join button does. A game that
//! talks to Discord can say it can be joined, with a secret that lets
//! others in ([`crate::activity_rpc`]); the profile only says which game
//! can be joined, never the secret.
//!
//! A friend asks in our DM (`com.miscord.join.ask`, `{"app"}`), and our
//! Miscord answers there (`com.miscord.join.answer`, `{"app", "secret"}`,
//! the secret left out when the game isn't taking joins): only to friends,
//! only while the game's on, in the DM, which is encrypted. Their Miscord
//! then hands the secret to their copy of the game, started if it isn't,
//! as Discord would.

use std::collections::HashMap;
use std::sync::Mutex;
use std::time::Duration;

use serde_json::Value;
use tokio::sync::oneshot;

pub const ASK: &str = "com.miscord.join.ask";
pub const ANSWER: &str = "com.miscord.join.answer";

/// Older asks and answers, caught up on, are left alone.
const FRESH: u64 = 2 * 60 * 1000;
/// How long an ask waits for its answer.
pub const WAIT: Duration = Duration::from_secs(45);

/// What was heard in a DM.
#[derive(Debug, PartialEq, Eq)]
pub enum Heard {
    Ask {
        from: String,
        app: String,
    },
    Answer {
        from: String,
        app: String,
        secret: Option<String>,
    },
}

fn valid_app(app: &str) -> bool {
    !app.is_empty() && app.len() <= 24 && app.bytes().all(|b| b.is_ascii_digit())
}

/// An ask or answer in `json`, sent by someone else lately.
pub fn heard(json: &str, me: &str, now: u64) -> Option<Heard> {
    if !json.contains("com.miscord.join.") {
        return None;
    }
    let event: Value = serde_json::from_str(json).ok()?;
    let from = event["sender"].as_str().filter(|s| *s != me)?.to_owned();
    let at = event["origin_server_ts"].as_u64()?;
    if now.saturating_sub(at) > FRESH {
        return None;
    }
    let app = event["content"]["app"].as_str().filter(|a| valid_app(a))?.to_owned();
    match event["type"].as_str()? {
        ASK => Some(Heard::Ask { from, app }),
        ANSWER => Some(Heard::Answer {
            from,
            app,
            secret: event["content"]["secret"]
                .as_str()
                .filter(|s| !s.is_empty() && s.len() <= 512)
                .map(str::to_owned),
        }),
        _ => None,
    }
}

/// Who was asked, and for which game.
type Asked = (String, String);

/// Asks waiting for their answers.
#[derive(Default)]
pub struct Waits(Mutex<HashMap<Asked, oneshot::Sender<Option<String>>>>);

impl Waits {
    pub fn wait(&self, user: &str, app: &str) -> oneshot::Receiver<Option<String>> {
        let (tx, rx) = oneshot::channel();
        self.0.lock().unwrap().insert((user.to_owned(), app.to_owned()), tx);
        rx
    }

    /// An answer came: to the ask waiting for it, if any.
    pub fn answered(&self, user: &str, app: &str, secret: Option<String>) {
        if let Some(tx) = self.0.lock().unwrap().remove(&(user.to_owned(), app.to_owned())) {
            let _ = tx.send(secret);
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    fn event(kind: &str, sender: &str, at: u64, content: Value) -> String {
        json!({ "type": kind, "sender": sender, "origin_server_ts": at, "content": content }).to_string()
    }

    #[test]
    fn hears_fresh_asks_and_answers_from_others() {
        let now = 10_000_000;
        assert_eq!(
            heard(&event(ASK, "@b:x", now - 1000, json!({ "app": "123" })), "@a:x", now),
            Some(Heard::Ask {
                from: "@b:x".into(),
                app: "123".into()
            })
        );
        assert_eq!(
            heard(
                &event(ANSWER, "@b:x", now, json!({ "app": "123", "secret": "s" })),
                "@a:x",
                now
            ),
            Some(Heard::Answer {
                from: "@b:x".into(),
                app: "123".into(),
                secret: Some("s".into())
            })
        );
        assert_eq!(
            heard(&event(ANSWER, "@b:x", now, json!({ "app": "123" })), "@a:x", now),
            Some(Heard::Answer {
                from: "@b:x".into(),
                app: "123".into(),
                secret: None
            })
        );
        // Ours, old, or not an application.
        assert_eq!(
            heard(&event(ASK, "@a:x", now, json!({ "app": "123" })), "@a:x", now),
            None
        );
        assert_eq!(
            heard(
                &event(ASK, "@b:x", now - FRESH - 1, json!({ "app": "123" })),
                "@a:x",
                now
            ),
            None
        );
        assert_eq!(
            heard(&event(ASK, "@b:x", now, json!({ "app": "../x" })), "@a:x", now),
            None
        );
    }

    #[test]
    fn answers_reach_the_ask_waiting() {
        let waits = Waits::default();
        let mut rx = waits.wait("@b:x", "123");
        waits.answered("@c:x", "123", Some("no".into()));
        assert!(rx.try_recv().is_err());
        waits.answered("@b:x", "123", Some("yes".into()));
        assert_eq!(rx.try_recv().unwrap(), Some("yes".into()));
    }
}

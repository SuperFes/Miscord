//! Problem reports: a panic kept on this device, in a `reports` folder beside
//! the log, for the app to offer on its next start. Nothing is sent from
//! here, and what's kept has been through [`scrub`] first: no message
//! text, names, room or user IDs, homeservers or addresses. The app keeps
//! its own errors there too, scrubbed the same way, and shows the person
//! exactly what would go before anything does.

use std::path::PathBuf;
use std::sync::{LazyLock, Mutex};
use std::time::{SystemTime, UNIX_EPOCH};

use regex::Regex;

/// At most this many are kept; older ones go.
const KEEP: usize = 20;

/// The app's version as reports name it, kept in each when it's made, so a
/// report sent after an update still says what it happened in.
static VERSION: Mutex<String> = Mutex::new(String::new());

pub(crate) fn set_version(version: String) {
    *VERSION.lock().unwrap_or_else(|e| e.into_inner()) = version;
}

/// The folder reports are kept in: `reports` beside the log.
pub(crate) fn dir() -> Option<PathBuf> {
    Some(crate::logging::log_path()?.parent()?.join("reports"))
}

/// From now on a panic is kept as a report, as well as everything that
/// already happened with one (the log, the bridge's own hook).
pub(crate) fn install() {
    let previous = std::panic::take_hook();
    std::panic::set_hook(Box::new(move |info| {
        let message = match (
            info.payload().downcast_ref::<&str>(),
            info.payload().downcast_ref::<String>(),
        ) {
            (Some(s), _) => (*s).to_owned(),
            (_, Some(s)) => s.clone(),
            _ => "a panic".to_owned(),
        };
        let at = info
            .location()
            .map(|l| format!("{}:{}", l.file(), l.line()))
            .unwrap_or_default();
        let thread = std::thread::current().name().unwrap_or("unnamed").to_owned();
        // In the log too, as it's the last thing there when one takes the
        // app down; the log stays on the device, so it's said as it is.
        tracing::error!("panicked at {at} (thread {thread}): {message}");
        keep(&message, &format!("at {at} (thread {thread})"));
        previous(info);
    }));
}

fn keep(message: &str, stack: &str) {
    let Some(dir) = dir() else { return };
    if std::fs::create_dir_all(&dir).is_err() {
        return;
    }
    let now = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_millis())
        .unwrap_or(0);
    let id = format!("{now}-core");
    let report = serde_json::json!({
        "id": id,
        "at": now as u64,
        "kind": "core",
        "message": scrub(message),
        "stack": scrub(stack),
        "version": VERSION.lock().map(|v| v.clone()).unwrap_or_default(),
    });
    let _ = std::fs::write(dir.join(format!("{id}.json")), report.to_string());
    prune(&dir);
}

/// The oldest go once there are more than [`KEEP`].
fn prune(dir: &std::path::Path) {
    let Ok(entries) = std::fs::read_dir(dir) else { return };
    let mut files: Vec<_> = entries
        .filter_map(|e| e.ok().map(|e| e.path()))
        .filter(|p| p.extension().is_some_and(|x| x == "json"))
        .collect();
    files.sort();
    let extra = files.len().saturating_sub(KEEP);
    for old in &files[..extra] {
        let _ = std::fs::remove_file(old);
    }
}

static RULES: LazyLock<Vec<(Regex, &'static str)>> = LazyLock::new(|| {
    let rule = |pattern: &str, with: &'static str| (Regex::new(pattern).expect("a scrubbing rule"), with);
    vec![
        // Quoted text: what someone wrote, a name, a room's.
        rule(r#""[^"\n]*""#, "\"<text>\""),
        // Single quotes that open a quotation, not an apostrophe (couldn't).
        rule(r"(^|[\s(\[{:=,])'[^'\n]*'", "$1'<text>'"),
        rule(r"(?i)\bmxc://\S+", "<media>"),
        rule(r"(?i)\b(?:https?|wss?)://\S+", "<link>"),
        rule(r"(?i)\b[\w.+-]+@[\w-]+(?:\.[\w-]+)+\b", "<email>"),
        // Matrix IDs: @user:server, !room:server, #alias:server, $event:server.
        rule(r"@[^\s:'<>]+:[\w.-]+(?::\d+)?", "<user>"),
        rule(r"![^\s:'<>]+:[\w.-]+(?::\d+)?", "<room>"),
        rule(r"#[^\s:'<>]+:[\w.-]+(?::\d+)?", "<alias>"),
        rule(r"\$[\w+/=-]{10,}(?::[\w.-]+)?", "<event>"),
        rule(r"\b\d{1,3}(?:\.\d{1,3}){3}(?::\d+)?\b", "<ip>"),
        rule(r"(?i)\b(?:[0-9a-f]{1,4}:){3,7}[0-9a-f]{1,4}\b", "<ip>"),
        // Hosts (a homeserver, a site), but not a file of ours.
        rule(
            r"(?i)\b(?:[a-z0-9-]+\.)+(?:com|org|net|io|me|im|dev|chat|app|xyz|space|social|de|fr|uk|eu|nl|ru|jp|cn|br|ca|au|ch|se|no|fi|pl|it|es|cz|at|be|dk|us|info|online|site|tech|cloud|host|zone|club|one|page|link|tv|cc|co|gg|is)\b(?::\d+)?",
            "<server>",
        ),
        // Tokens and keys: long runs of base64 or hex.
        rule(r"\b[A-Za-z0-9+/_-]{32,}={0,2}", "<secret>"),
    ]
});

/// [text] without what could say who someone is or what they wrote: quoted
/// text, Matrix IDs, media, links, addresses, hosts, tokens. Kept: what went
/// wrong, and where in Miscord.
pub fn scrub(text: &str) -> String {
    let mut out = text.to_owned();
    for (re, with) in RULES.iter() {
        out = re.replace_all(&out, *with).into_owned();
    }
    out
}

#[cfg(test)]
mod tests {
    use super::scrub;

    #[test]
    fn who_and_what_go_where_it_went_wrong_stays() {
        let said = scrub(
            "couldn't send \"see you at eight\" to !abc:matrix.org for @kai:example.org \
             ($Xy7_long_event_id_here_1234) via https://matrix.example.org/_matrix/x \
             from 192.168.1.20, token syt_bG9uZ3Rva2VuYmFzZTY0YmxhaGJsYWhibGFo, \
             at crates/miscord-core/src/session.rs:120, mxc://example.org/abc",
        );
        for gone in [
            "see you",
            "abc:",
            "kai",
            "matrix.org",
            "example.org",
            "192.168",
            "syt_",
            "Xy7",
        ] {
            assert!(!said.contains(gone), "{gone} still in: {said}");
        }
        assert!(said.contains("couldn't send"));
        assert!(said.contains("crates/miscord-core/src/session.rs:120"), "{said}");
    }
}

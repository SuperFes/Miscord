//! Spelling and grammar for the message box, from what's installed: Hunspell
//! dictionaries (the ones LibreOffice and Firefox use) for spelling, and
//! Harper's language server, when it's on the PATH, for grammar. Android
//! checks spelling itself, so nothing here is needed there.
//!
//! Offsets are in UTF-16 code units, as Dart's strings count.

use std::collections::{HashMap, HashSet};
use std::path::{Path, PathBuf};
use std::process::Stdio;
use std::sync::{Arc, LazyLock, Mutex};
use std::time::Duration;

use serde_json::{Value, json};
use spellbook::Dictionary;
use tokio::io::{AsyncBufReadExt, AsyncReadExt, AsyncWriteExt, BufReader};
use tokio::process::{Child, ChildStdin, Command};
use tokio::sync::{mpsc, oneshot};
use tracing::debug;

/// Something to look at in a message: a misspelled word, or grammar.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Issue {
    /// Where it starts and ends, in UTF-16 code units.
    pub start: usize,
    pub end: usize,
    /// Grammar or style rather than spelling.
    pub grammar: bool,
    /// What's wrong, for grammar.
    pub message: Option<String>,
    /// What it could be instead, best first.
    pub suggestions: Vec<String>,
}

/// Dictionaries installed, as language tags ("en_US", "de_DE").
pub fn languages() -> Vec<String> {
    let mut found: Vec<String> = dictionary_dirs()
        .iter()
        .filter_map(|dir| std::fs::read_dir(dir).ok())
        .flatten()
        .flatten()
        .filter_map(|entry| {
            let path = entry.path();
            let name = path.file_name()?.to_str()?;
            let lang = name.strip_suffix(".dic")?;
            path.with_extension("aff").exists().then(|| lang.to_owned())
        })
        // hyph_en_US.dic and the like are hyphenation patterns.
        .filter(|lang| !lang.starts_with("hyph_") && !lang.starts_with("th_"))
        .collect();
    found.sort();
    found.dedup();
    found
}

/// The installed dictionary nearest `locale` ("en_US", "en-GB", "de"):
/// the same one, else the same language anywhere.
pub fn best_language(locale: &str) -> Option<String> {
    let wanted = locale.replace('-', "_");
    let installed = languages();
    if installed.contains(&wanted) {
        return Some(wanted);
    }
    let language = wanted.split('_').next().unwrap_or_default();
    // Plain "en_US" over "en_US-large" and the like.
    let mut same: Vec<&String> =
        installed.iter().filter(|l| l.split(['_', '-']).next() == Some(language)).collect();
    same.sort_by_key(|l| l.len());
    same.first().map(|l| (*l).clone())
}

/// Whether Harper is installed, for grammar.
pub fn grammar_available() -> bool {
    harper_path().is_some()
}

/// Words the user taught us; never flagged.
static PERSONAL: LazyLock<Mutex<HashSet<String>>> = LazyLock::new(Default::default);

/// Never flag these words again.
pub fn add_words(words: impl IntoIterator<Item = String>) {
    PERSONAL.lock().unwrap().extend(words);
}

/// Spelling, and grammar too when `grammar` and Harper are there, of
/// `text` in `language` (a tag from [`languages`]). Sorted, and never
/// overlapping.
pub async fn check(text: String, language: String, grammar: bool) -> Vec<Issue> {
    let spelling = {
        let (text, language) = (text.clone(), language.clone());
        tokio::task::spawn_blocking(move || check_spelling(&text, &language)).await.unwrap_or_default()
    };
    let grammar = if grammar && language.starts_with("en") {
        match harper().await {
            Some(harper) => harper.check(&text, &language).await,
            None => Vec::new(),
        }
    } else {
        Vec::new()
    };
    merge(spelling, grammar)
}

/// Both, sorted; where they overlap, the spelling stays.
fn merge(spelling: Vec<Issue>, grammar: Vec<Issue>) -> Vec<Issue> {
    let mut all = spelling.clone();
    for g in grammar {
        if !spelling.iter().any(|s| s.start < g.end && g.start < s.end) {
            all.push(g);
        }
    }
    all.sort_by_key(|i| (i.start, i.end));
    let mut out: Vec<Issue> = Vec::with_capacity(all.len());
    for issue in all {
        if out.last().is_none_or(|last| last.end <= issue.start) {
            out.push(issue);
        }
    }
    out
}

// Spelling ------------------------------------------------------------------

/// Where Hunspell dictionaries are found: `DICPATH`, ours, the distro's.
fn dictionary_dirs() -> Vec<PathBuf> {
    let mut dirs: Vec<PathBuf> = std::env::var_os("DICPATH").map(|p| std::env::split_paths(&p).collect()).unwrap_or_default();
    let data_home = std::env::var_os("XDG_DATA_HOME")
        .map(PathBuf::from)
        .or_else(|| std::env::var_os("HOME").map(|h| Path::new(&h).join(".local/share")));
    if let Some(home) = data_home {
        dirs.push(home.join("hunspell"));
    }
    let data_dirs = std::env::var("XDG_DATA_DIRS").unwrap_or_else(|_| "/usr/local/share:/usr/share".into());
    for dir in data_dirs.split(':').filter(|d| !d.is_empty()) {
        let dir = Path::new(dir);
        dirs.extend([dir.join("hunspell"), dir.join("myspell"), dir.join("myspell/dicts")]);
    }
    for dir in ["/usr/share/hunspell", "/usr/share/myspell", "/usr/share/myspell/dicts"] {
        let dir = PathBuf::from(dir);
        if !dirs.contains(&dir) {
            dirs.push(dir);
        }
    }
    dirs
}

/// Loaded dictionaries, by language; none when one wouldn't load.
static DICTIONARIES: LazyLock<Mutex<HashMap<String, Option<Arc<Dictionary>>>>> = LazyLock::new(Default::default);

fn dictionary(language: &str) -> Option<Arc<Dictionary>> {
    if let Some(loaded) = DICTIONARIES.lock().unwrap().get(language) {
        return loaded.clone();
    }
    let loaded = load_dictionary(language).map(Arc::new);
    DICTIONARIES.lock().unwrap().insert(language.to_owned(), loaded.clone());
    loaded
}

fn load_dictionary(language: &str) -> Option<Dictionary> {
    let dic = dictionary_dirs().into_iter().map(|d| d.join(format!("{language}.dic"))).find(|p| p.exists())?;
    let aff = read_dictionary_file(&dic.with_extension("aff"))?;
    let words = read_dictionary_file(&dic)?;
    match Dictionary::new(&aff, &words) {
        Ok(dictionary) => Some(dictionary),
        Err(e) => {
            debug!("couldn't read the {language} dictionary: {e}");
            None
        }
    }
}

/// A dictionary file: UTF-8, or Latin-1 as older ones are.
fn read_dictionary_file(path: &Path) -> Option<String> {
    let bytes = std::fs::read(path).ok()?;
    Some(match String::from_utf8(bytes) {
        Ok(text) => text,
        Err(e) => e.into_bytes().into_iter().map(char::from).collect(),
    })
}

fn check_spelling(text: &str, language: &str) -> Vec<Issue> {
    let Some(dictionary) = dictionary(language) else { return Vec::new() };
    let personal = PERSONAL.lock().unwrap().clone();
    words(text)
        .into_iter()
        .filter(|w| !personal.contains(w.text) && !personal.contains(&w.text.to_lowercase()))
        .filter_map(|w| {
            // Dictionaries spell "don't" with a straight apostrophe.
            let word = w.text.replace('’', "'");
            if dictionary.check(&word) {
                return None;
            }
            let mut suggestions = Vec::new();
            dictionary.suggest(&word, &mut suggestions);
            suggestions.truncate(5);
            Some(Issue { start: w.start, end: w.end, grammar: false, message: None, suggestions })
        })
        .collect()
}

/// A word to check, and where it is in UTF-16.
#[derive(Debug, PartialEq, Eq)]
struct Word<'a> {
    text: &'a str,
    start: usize,
    end: usize,
}

/// The words worth checking: not code, links, mentions, `:emoji:`,
/// numbers, acronyms or single letters.
fn words(text: &str) -> Vec<Word<'_>> {
    let skipped = code_spans(text);
    let mut words = Vec::new();
    // Byte offset, and the UTF-16 offset there.
    let mut utf16 = 0;
    let mut chunk_start: Option<(usize, usize)> = None;
    let mut chunks = Vec::new();
    for (i, ch) in text.char_indices().chain(std::iter::once((text.len(), ' '))) {
        if ch.is_whitespace() {
            if let Some((b, u)) = chunk_start.take() {
                chunks.push((b, u, &text[b..i]));
            }
        } else if chunk_start.is_none() {
            chunk_start = Some((i, utf16));
        }
        utf16 += ch.len_utf16();
    }
    for (byte, utf16, chunk) in chunks {
        if skipped.iter().any(|r| r.contains(&byte)) || not_prose(chunk) {
            continue;
        }
        let mut u = utf16;
        let mut current: Option<(usize, usize)> = None;
        let chars: Vec<(usize, char)> = chunk.char_indices().collect();
        for (n, &(i, ch)) in chars.iter().enumerate() {
            // An apostrophe between letters belongs to the word.
            let joins = matches!(ch, '\'' | '’')
                && current.is_some()
                && chars.get(n + 1).is_some_and(|(_, next)| next.is_alphabetic());
            if ch.is_alphabetic() || joins || (current.is_some() && is_mark(ch)) {
                if current.is_none() {
                    current = Some((i, u));
                }
            } else if let Some((s, su)) = current.take() {
                push_word(&mut words, chunk, s, i, su, u, ch);
            }
            u += ch.len_utf16();
        }
        if let Some((s, su)) = current {
            push_word(&mut words, chunk, s, chunk.len(), su, u, ' ');
        }
    }
    words
}

fn push_word<'a>(words: &mut Vec<Word<'a>>, chunk: &'a str, start: usize, end: usize, u_start: usize, u_end: usize, next: char) {
    let text = &chunk[start..end];
    // Glued to a digit or underscore, it's an identifier, not a word.
    let glued = |c: Option<char>| c.is_some_and(|c| c.is_ascii_digit() || c == '_');
    if glued(chunk[..start].chars().next_back()) || glued(Some(next)) {
        return;
    }
    let letters = text.chars().filter(|c| c.is_alphabetic()).count();
    let acronym = letters > 1 && text.chars().filter(|c| c.is_alphabetic()).all(char::is_uppercase);
    if letters < 2 || acronym {
        return;
    }
    words.push(Word { text, start: u_start, end: u_end });
}

/// Combining marks, which belong to the letter before them.
fn is_mark(ch: char) -> bool {
    matches!(ch as u32, 0x0300..=0x036F | 0x1AB0..=0x1AFF | 0x1DC0..=0x1DFF | 0x20D0..=0x20FF | 0xFE20..=0xFE2F)
}

/// Links, mentions, emails, `:emoji:` and paths.
fn not_prose(chunk: &str) -> bool {
    let trimmed = chunk.trim_matches(|c: char| matches!(c, '(' | ')' | '[' | ']' | '<' | '>' | '"' | ',' | '.' | '!' | '?'));
    trimmed.contains("://")
        || trimmed.starts_with("www.")
        || trimmed.starts_with(['@', '#', '!', '+', '/', '~'])
        || (trimmed.contains('@') && trimmed.contains('.'))
        || (trimmed.len() > 2 && trimmed.starts_with(':') && trimmed.ends_with(':'))
        || trimmed.matches('/').count() > 1
}

/// Byte ranges inside `code` and ```blocks```.
fn code_spans(text: &str) -> Vec<std::ops::Range<usize>> {
    let mut spans = Vec::new();
    let bytes = text.as_bytes();
    let mut i = 0;
    while i < bytes.len() {
        if bytes[i] != b'`' {
            i += 1;
            continue;
        }
        let ticks = bytes[i..].iter().take_while(|&&b| b == b'`').count();
        let fence = &text[i..i + ticks];
        let after = i + ticks;
        // Unclosed: the rest is code being typed.
        let end = text[after..].find(fence).map_or(text.len(), |at| after + at + ticks);
        spans.push(i..end);
        i = end;
    }
    spans
}

// Grammar -------------------------------------------------------------------

fn harper_path() -> Option<PathBuf> {
    let path = std::env::var_os("PATH")?;
    std::env::split_paths(&path).map(|dir| dir.join("harper-ls")).find(|p| p.is_file())
}

/// Harper's language server, started when first wanted; none when it isn't
/// installed or won't start.
static HARPER: tokio::sync::Mutex<Option<Arc<Harper>>> = tokio::sync::Mutex::const_new(None);

async fn harper() -> Option<Arc<Harper>> {
    let mut slot = HARPER.lock().await;
    if let Some(harper) = slot.as_ref()
        && harper.alive()
    {
        return Some(harper.clone());
    }
    let harper = Arc::new(Harper::start(&harper_path()?).await?);
    *slot = Some(harper.clone());
    Some(harper)
}

const DOCUMENT: &str = "untitled:message.md";

/// How long a check waits for Harper.
const HARPER_TIMEOUT: Duration = Duration::from_secs(3);

type Stdin = Arc<tokio::sync::Mutex<ChildStdin>>;

struct Harper {
    child: Mutex<Child>,
    stdin: Stdin,
    next_id: Mutex<u64>,
    replies: Arc<Mutex<HashMap<u64, oneshot::Sender<Value>>>>,
    diagnostics: tokio::sync::Mutex<mpsc::UnboundedReceiver<Value>>,
    /// What Harper is told when it asks for its configuration, which it
    /// does on every change.
    settings: Arc<Mutex<Value>>,
    /// The message's version Harper has, and the dialect it was checked in.
    state: tokio::sync::Mutex<(i64, Option<&'static str>)>,
}

impl Harper {
    async fn start(path: &Path) -> Option<Self> {
        let mut child = Command::new(path)
            .arg("--stdio")
            // Where it looks for a workspace dictionary: nowhere of ours.
            .current_dir(std::env::temp_dir())
            .stdin(Stdio::piped())
            .stdout(Stdio::piped())
            .stderr(Stdio::null())
            .kill_on_drop(true)
            .spawn()
            .inspect_err(|e| debug!("couldn't start Harper: {e}"))
            .ok()?;
        let stdin: Stdin = Arc::new(tokio::sync::Mutex::new(child.stdin.take()?));
        let stdout = child.stdout.take()?;
        let replies: Arc<Mutex<HashMap<u64, oneshot::Sender<Value>>>> = Arc::default();
        let settings = Arc::new(Mutex::new(harper_settings("American")));
        let (diagnostics_tx, diagnostics) = mpsc::unbounded_channel();
        tokio::spawn(read_messages(
            BufReader::new(stdout),
            stdin.clone(),
            replies.clone(),
            settings.clone(),
            diagnostics_tx,
        ));
        let harper = Self {
            child: Mutex::new(child),
            stdin,
            next_id: Mutex::new(0),
            replies,
            diagnostics: tokio::sync::Mutex::new(diagnostics),
            settings,
            state: tokio::sync::Mutex::new((0, None)),
        };
        harper
            .request("initialize", json!({ "processId": std::process::id(), "rootUri": null, "capabilities": {} }))
            .await?;
        harper.notify("initialized", json!({})).await?;
        Some(harper)
    }

    fn alive(&self) -> bool {
        matches!(self.child.lock().unwrap().try_wait(), Ok(None))
    }

    async fn send(&self, message: Value) -> Option<()> {
        write_message(&self.stdin, message).await
    }

    async fn notify(&self, method: &str, params: Value) -> Option<()> {
        self.send(json!({ "jsonrpc": "2.0", "method": method, "params": params })).await
    }

    async fn request(&self, method: &str, params: Value) -> Option<Value> {
        let id = {
            let mut next = self.next_id.lock().unwrap();
            *next += 1;
            *next
        };
        let (tx, rx) = oneshot::channel();
        self.replies.lock().unwrap().insert(id, tx);
        self.send(json!({ "jsonrpc": "2.0", "id": id, "method": method, "params": params })).await?;
        let reply = tokio::time::timeout(HARPER_TIMEOUT, rx).await;
        self.replies.lock().unwrap().remove(&id);
        reply.ok()?.ok()
    }

    async fn check(&self, text: &str, language: &str) -> Vec<Issue> {
        let dialect = match language {
            l if l.starts_with("en_GB") => "British",
            l if l.starts_with("en_AU") => "Australian",
            l if l.starts_with("en_CA") => "Canadian",
            _ => "American",
        };
        // One check at a time, so diagnostics are for the text we sent.
        let mut state = self.state.lock().await;
        let mut diagnostics = self.diagnostics.lock().await;
        while diagnostics.try_recv().is_ok() {}
        // A document keeps the dialect it was opened in: open it again.
        if state.1 != Some(dialect) {
            if state.0 > 0 {
                self.notify("textDocument/didClose", json!({ "textDocument": { "uri": DOCUMENT } })).await;
            }
            *self.settings.lock().unwrap() = harper_settings(dialect);
            state.0 = 0;
            state.1 = Some(dialect);
        }
        state.0 += 1;
        let version = state.0;
        let sent = if version == 1 {
            let document = json!({ "uri": DOCUMENT, "languageId": "markdown", "version": version, "text": text });
            self.notify("textDocument/didOpen", json!({ "textDocument": document })).await
        } else {
            let document = json!({ "uri": DOCUMENT, "version": version });
            self.notify("textDocument/didChange", json!({ "textDocument": document, "contentChanges": [{ "text": text }] }))
                .await
        };
        if sent.is_none() {
            return Vec::new();
        }
        let found = loop {
            let Ok(Some(params)) = tokio::time::timeout(HARPER_TIMEOUT, diagnostics.recv()).await else {
                return Vec::new();
            };
            if params["uri"] != DOCUMENT || params["version"].as_i64().is_some_and(|v| v != version) {
                continue;
            }
            break params["diagnostics"].as_array().cloned().unwrap_or_default();
        };
        drop(diagnostics);
        if found.is_empty() {
            return Vec::new();
        }
        let lines = LineStarts::new(text);
        // Harper gives the fixes for what's at a range's start: ask at each.
        let replies = futures_util::future::join_all(found.iter().map(|d| {
            self.request(
                "textDocument/codeAction",
                json!({ "textDocument": { "uri": DOCUMENT }, "range": d["range"], "context": { "diagnostics": [d] } }),
            )
        }))
        .await;
        // Replacements, by the range they replace.
        let mut fixes: HashMap<(usize, usize), Vec<String>> = HashMap::new();
        for action in replies.iter().flatten().filter_map(Value::as_array).flatten() {
            let Some(edits) = action["edit"]["changes"][DOCUMENT].as_array() else { continue };
            if let [edit] = edits.as_slice()
                && let Some(range) = lines.range(&edit["range"])
                && let Some(new) = edit["newText"].as_str()
            {
                let list = fixes.entry(range).or_default();
                if !list.iter().any(|s| s == new) {
                    list.push(new.to_owned());
                }
            }
        }
        found
            .iter()
            .filter_map(|d| {
                let (start, end) = lines.range(&d["range"])?;
                let suggestions = fixes.get(&(start, end)).cloned().unwrap_or_default();
                Some(Issue {
                    start,
                    end: end.max(start + 1),
                    grammar: true,
                    message: d["message"].as_str().map(str::to_owned),
                    suggestions,
                })
            })
            .collect()
    }
}

/// Harper's configuration: spelling is the dictionary's, since Harper's own
/// knows only English.
fn harper_settings(dialect: &str) -> Value {
    json!({ "harper-ls": { "dialect": dialect, "linters": { "SpellCheck": false }, "diagnosticDelayMs": 0 } })
}

async fn write_message(stdin: &Stdin, message: Value) -> Option<()> {
    let body = message.to_string();
    let mut stdin = stdin.lock().await;
    stdin.write_all(format!("Content-Length: {}\r\n\r\n{body}", body.len()).as_bytes()).await.ok()?;
    stdin.flush().await.ok()
}

/// Reads Harper's messages: replies to our requests, diagnostics to the
/// channel, and answers its own requests (for its configuration).
async fn read_messages(
    mut out: BufReader<tokio::process::ChildStdout>,
    stdin: Stdin,
    replies: Arc<Mutex<HashMap<u64, oneshot::Sender<Value>>>>,
    settings: Arc<Mutex<Value>>,
    diagnostics: mpsc::UnboundedSender<Value>,
) {
    loop {
        let mut length = None;
        loop {
            let mut line = String::new();
            match out.read_line(&mut line).await {
                Ok(0) | Err(_) => return,
                Ok(_) => {}
            }
            let line = line.trim_end();
            if line.is_empty() {
                break;
            }
            if let Some(n) = line.strip_prefix("Content-Length:") {
                length = n.trim().parse::<usize>().ok();
            }
        }
        let Some(length) = length else { continue };
        let mut body = vec![0; length];
        if out.read_exact(&mut body).await.is_err() {
            return;
        }
        let Ok(message) = serde_json::from_slice::<Value>(&body) else { continue };
        let method = message.get("method").and_then(Value::as_str);
        if method == Some("textDocument/publishDiagnostics") {
            let _ = diagnostics.send(message["params"].clone());
        } else if let Some(method) = method
            && let Some(id) = message.get("id")
        {
            let result = match method {
                "workspace/configuration" => json!([settings.lock().unwrap().clone()]),
                _ => Value::Null,
            };
            write_message(&stdin, json!({ "jsonrpc": "2.0", "id": id, "result": result })).await;
        } else if message.get("method").is_none()
            && let Some(id) = message["id"].as_u64()
            && let Some(reply) = replies.lock().unwrap().remove(&id)
        {
            let _ = reply.send(message.get("result").cloned().unwrap_or(Value::Null));
        }
    }
}

/// Turns LSP line and character positions (UTF-16 in a line) into offsets
/// in the whole text.
struct LineStarts {
    /// Where each line starts, in UTF-16.
    starts: Vec<usize>,
    len: usize,
}

impl LineStarts {
    fn new(text: &str) -> Self {
        let mut starts = vec![0];
        let mut at = 0;
        for ch in text.chars() {
            at += ch.len_utf16();
            if ch == '\n' {
                starts.push(at);
            }
        }
        Self { starts, len: at }
    }

    fn offset(&self, position: &Value) -> Option<usize> {
        let line = position["line"].as_u64()? as usize;
        let character = position["character"].as_u64()? as usize;
        Some((self.starts.get(line)? + character).min(self.len))
    }

    fn range(&self, range: &Value) -> Option<(usize, usize)> {
        Some((self.offset(&range["start"])?, self.offset(&range["end"])?))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn texts(text: &str) -> Vec<&str> {
        words(text).into_iter().map(|w| w.text).collect()
    }

    #[test]
    fn picks_out_words() {
        assert_eq!(texts("Don't  worry, it’s fine!"), ["Don't", "worry", "it’s", "fine"]);
        assert_eq!(texts("see https://example.org and @bob:example.org"), ["see", "and"]);
        assert_eq!(texts("run `cargo bulid` then ```\nfoo bar\n``` ok"), ["run", "then", "ok"]);
        assert_eq!(texts("NASA x2 abc123 snake_case :blobcat: a I"), Vec::<&str>::new());
        assert_eq!(texts("state-of-the-art"), ["state", "of", "the", "art"]);
    }

    #[test]
    fn counts_in_utf16() {
        let w = words("🎉 héllo");
        assert_eq!((w[0].start, w[0].end), (3, 8));
    }

    #[test]
    fn spelling_overrides_overlapping_grammar() {
        let issue = |start, end, grammar| Issue { start, end, grammar, message: None, suggestions: vec![] };
        let merged = merge(vec![issue(4, 8, false)], vec![issue(0, 6, true), issue(10, 12, true)]);
        assert_eq!(merged, [issue(4, 8, false), issue(10, 12, true)]);
    }

    #[test]
    fn lsp_positions() {
        let lines = LineStarts::new("ab\n🎉c");
        assert_eq!(lines.offset(&json!({ "line": 1, "character": 2 })), Some(5));
    }

    /// Against the installed dictionaries, when there are any.
    #[tokio::test]
    async fn checks_against_installed_dictionary() {
        let Some(language) = best_language("en_US") else { return };
        let issues = check("This sentense is fine".into(), language, false).await;
        assert_eq!(issues.len(), 1);
        assert_eq!((issues[0].start, issues[0].end), (5, 13));
        assert!(issues[0].suggestions.iter().any(|s| s == "sentence"), "{:?}", issues[0].suggestions);
    }

    /// Against Harper, when it's installed.
    #[tokio::test]
    async fn checks_grammar_with_harper() {
        if !grammar_available() || best_language("en_US").is_none() {
            return;
        }
        let issues = check("This is a apple. It is is fine.".into(), "en_US".into(), true).await;
        assert!(issues.iter().all(|i| i.grammar), "{issues:?}");
        let article = issues.iter().find(|i| i.start == 8).expect("a/an");
        assert!(article.suggestions.iter().any(|s| s == "an"), "{article:?}");
        assert!(issues.iter().any(|i| i.start > 16), "{issues:?}");
        // Again, with the text changed.
        let issues = check("This is an apple.".into(), "en_US".into(), true).await;
        assert!(issues.is_empty(), "{issues:?}");
    }
}

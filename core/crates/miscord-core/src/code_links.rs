//! Cards for links to code: repositories, releases, issues, pull (merge)
//! requests and commits on GitHub, GitLab and Codeberg (and Forgejo), and
//! file links with a line range shown as the lines themselves. Each forge's public API is asked
//! straight from the device, without an account; answers are kept for a
//! while, as GitHub allows 60 such requests an hour.

use std::collections::HashMap;
use std::sync::Mutex;
use std::time::{Duration, Instant};

use matrix_sdk::reqwest::{self, StatusCode, Url};
use serde::Serialize;
use serde_json::Value;

/// How long a card is kept, and a link that has none.
const KEEP_FOR: Duration = Duration::from_secs(10 * 60);
const KEEP_MISSING_FOR: Duration = Duration::from_secs(2 * 60);

/// Most lines a snippet shows, and the largest file read for one.
pub const SNIPPET_MAX_LINES: u32 = 30;
const FILE_MAX_BYTES: usize = 1 << 20;

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize)]
pub enum Forge {
    GitHub,
    GitLab,
    /// Codeberg, and Forgejo and Gitea's API.
    Forgejo,
}

impl Forge {
    pub fn name(self, host: &str) -> String {
        match (self, host) {
            (Forge::GitHub, _) => "GitHub".into(),
            (Forge::GitLab, _) => "GitLab".into(),
            (Forge::Forgejo, "codeberg.org") => "Codeberg".into(),
            (Forge::Forgejo, host) => host.into(),
        }
    }
}

/// What a link points at.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Target {
    /// The repository's front page.
    Repo,
    /// A release by its tag, or the latest one.
    Release(Option<String>),
    Issue(u64),
    Pull(u64),
    Commit(String),
    /// Lines `start..=end` of a file at a branch, tag or commit.
    Lines {
        git_ref: String,
        path: String,
        start: u32,
        end: u32,
    },
}

/// A link to code, taken apart.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct CodeLink {
    pub forge: Forge,
    pub host: String,
    /// `owner/repo`, or a GitLab project's whole path.
    pub repo: String,
    pub target: Target,
}

/// First parts of a forge's own pages, which look like `owner/repo` but
/// aren't repositories.
const NOT_OWNERS: &[&str] = &[
    "about", "admin", "api", "apps", "collections", "dashboard", "enterprise", "events", "explore", "features",
    "groups", "help", "issues", "login", "marketplace", "new", "notifications", "org", "organizations", "orgs",
    "pricing", "pulls", "search", "settings", "sponsors", "topics", "trending", "user", "users",
];

/// The hosts whose links get cards: the big public forges.
fn forge_of(host: &str) -> Option<Forge> {
    match host {
        "github.com" | "www.github.com" => Some(Forge::GitHub),
        "gitlab.com" => Some(Forge::GitLab),
        "codeberg.org" => Some(Forge::Forgejo),
        _ => None,
    }
}

/// `L10-L20`, `L10-20` or `L10` from a fragment, as each forge writes them;
/// the range kept to [`SNIPPET_MAX_LINES`].
fn line_range(fragment: Option<&str>) -> Option<(u32, u32)> {
    let f = fragment?.strip_prefix('L')?;
    let (start, end) = match f.split_once('-') {
        Some((a, b)) => (a.parse().ok()?, b.trim_start_matches('L').parse().ok()?),
        None => {
            let n = f.parse().ok()?;
            (n, n)
        }
    };
    if start == 0 || end < start {
        return None;
    }
    Some((start, end.min(start + SNIPPET_MAX_LINES - 1)))
}

/// The code a link points at, when it's one Miscord makes a card for.
pub fn parse(url: &str) -> Option<CodeLink> {
    let url = Url::parse(url).ok()?;
    if url.scheme() != "https" {
        return None;
    }
    let host = url.host_str()?.to_lowercase();
    let forge = forge_of(&host)?;
    let parts: Vec<&str> = url.path_segments()?.filter(|s| !s.is_empty()).collect();
    let fragment = url.fragment();
    let number = |s: &str| s.parse::<u64>().ok().filter(|n| *n > 0);
    let sha = |s: &str| (7..=64).contains(&s.len()) && s.chars().all(|c| c.is_ascii_hexdigit());
    let (repo, target) = match forge {
        Forge::GitHub | Forge::Forgejo => {
            let (owner, repo, kind, rest): (&str, &str, Option<&str>, &[&str]) = match parts.as_slice() {
                [owner, repo] => (owner, repo, None, &[]),
                [owner, repo, kind, rest @ ..] => (owner, repo, Some(kind), rest),
                _ => return None,
            };
            if NOT_OWNERS.contains(&owner) {
                return None;
            }
            let repo = repo.strip_suffix(".git").unwrap_or(repo);
            let Some(kind) = kind else {
                return Some(CodeLink {
                    forge,
                    host,
                    repo: format!("{owner}/{repo}"),
                    target: Target::Repo,
                });
            };
            let target = match (forge, kind, rest) {
                (_, "releases", ["tag", tag]) => Target::Release(Some((*tag).to_owned())),
                (_, "releases", ["latest"]) => Target::Release(None),
                (_, "issues", [n]) => Target::Issue(number(n)?),
                (Forge::GitHub, "pull", [n, ..]) | (Forge::Forgejo, "pulls", [n, ..]) => Target::Pull(number(n)?),
                (_, "commit", [s, ..]) if sha(s) => Target::Commit((*s).to_owned()),
                (Forge::GitHub, "blob", [git_ref, path @ ..]) if !path.is_empty() => {
                    let (start, end) = line_range(fragment)?;
                    Target::Lines {
                        git_ref: (*git_ref).to_owned(),
                        path: path.join("/"),
                        start,
                        end,
                    }
                }
                // Forgejo: src/branch/main/…, src/commit/abc/…, src/tag/v1/….
                (Forge::Forgejo, "src", [_, git_ref, path @ ..]) if !path.is_empty() => {
                    let (start, end) = line_range(fragment)?;
                    Target::Lines {
                        git_ref: (*git_ref).to_owned(),
                        path: path.join("/"),
                        start,
                        end,
                    }
                }
                _ => return None,
            };
            (format!("{owner}/{repo}"), target)
        }
        Forge::GitLab => {
            // group/subgroup/project/-/issues/1, or the project's own page.
            if parts.first().is_none_or(|p| NOT_OWNERS.contains(p)) {
                return None;
            }
            let Some(dash) = parts.iter().position(|p| *p == "-") else {
                return (parts.len() >= 2).then(|| CodeLink {
                    forge,
                    host,
                    repo: parts.join("/").trim_end_matches(".git").to_owned(),
                    target: Target::Repo,
                });
            };
            if dash < 2 {
                return None;
            }
            let repo = parts[..dash].join("/");
            let target = match &parts[dash + 1..] {
                ["releases", "permalink", "latest"] => Target::Release(None),
                ["releases", tag] => Target::Release(Some((*tag).to_owned())),
                ["issues", n] => Target::Issue(number(n)?),
                ["merge_requests", n, ..] => Target::Pull(number(n)?),
                ["commit", s, ..] if sha(s) => Target::Commit((*s).to_owned()),
                ["blob", git_ref, path @ ..] if !path.is_empty() => {
                    let (start, end) = line_range(fragment)?;
                    Target::Lines {
                        git_ref: (*git_ref).to_owned(),
                        path: path.join("/"),
                        start,
                        end,
                    }
                }
                _ => return None,
            };
            (repo, target)
        }
    };
    Some(CodeLink {
        forge,
        host,
        repo,
        target,
    })
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize)]
pub enum CardKind {
    Repository,
    Release,
    Issue,
    PullRequest,
    Commit,
    Lines,
}

/// Where an issue or pull request stands.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize)]
pub enum CardState {
    Open,
    Draft,
    Merged,
    /// Closed as done.
    Closed,
    /// Closed without being done (GitHub's "not planned").
    NotPlanned,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
pub struct Label {
    pub name: String,
    /// `#rrggbb`, when the forge gives one.
    pub color: Option<String>,
}

/// What a card shows.
#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
pub struct CodeCard {
    pub url: String,
    /// "GitHub", "GitLab", "Codeberg".
    pub forge: String,
    pub repo: String,
    pub kind: CardKind,
    /// Issues and pull requests.
    pub number: Option<u64>,
    /// A repository's whole name, a release's name, an issue's or pull
    /// request's title, a commit's first line, a file's path.
    pub title: String,
    /// What a repository is, or what a release brings: the first
    /// paragraph of its notes.
    pub description: Option<String>,
    /// Repositories.
    pub stars: Option<u32>,
    pub forks: Option<u32>,
    pub language: Option<String>,
    pub archived: bool,
    /// Releases: its tag, and whether it's a pre-release.
    pub tag: Option<String>,
    pub prerelease: bool,
    pub state: Option<CardState>,
    pub author: Option<String>,
    pub labels: Vec<Label>,
    pub comments: Option<u32>,
    /// When it was opened or committed, ms since the epoch.
    pub created_ms: Option<u64>,
    /// Commits: lines added and taken out; and its short hash.
    pub additions: Option<u32>,
    pub deletions: Option<u32>,
    pub short_sha: Option<String>,
    /// File links: the first line's number, and the lines.
    pub first_line: Option<u32>,
    pub lines: Vec<String>,
}

impl CodeCard {
    fn new(url: &str, link: &CodeLink, kind: CardKind, title: String) -> Self {
        Self {
            url: url.to_owned(),
            forge: link.forge.name(&link.host),
            repo: link.repo.clone(),
            kind,
            number: match link.target {
                Target::Issue(n) | Target::Pull(n) => Some(n),
                _ => None,
            },
            title,
            description: None,
            stars: None,
            forks: None,
            language: None,
            archived: false,
            tag: None,
            prerelease: false,
            state: None,
            author: None,
            labels: Vec::new(),
            comments: None,
            created_ms: None,
            additions: None,
            deletions: None,
            short_sha: None,
            first_line: None,
            lines: Vec::new(),
        }
    }
}

fn text(v: &Value, key: &str) -> Option<String> {
    v.get(key)?
        .as_str()
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_owned)
}

fn count(v: &Value, key: &str) -> Option<u32> {
    v.get(key)?.as_u64().and_then(|n| u32::try_from(n).ok())
}

fn time_ms(v: &Value, key: &str) -> Option<u64> {
    let ts: jiff::Timestamp = v.get(key)?.as_str()?.parse().ok()?;
    u64::try_from(ts.as_millisecond()).ok()
}

fn color(c: Option<&str>) -> Option<String> {
    let c = c?.trim_start_matches('#');
    (c.len() == 6 && c.chars().all(|ch| ch.is_ascii_hexdigit())).then(|| format!("#{}", c.to_lowercase()))
}

/// A commit message's first line.
fn first_line(message: &str) -> String {
    message
        .lines()
        .next()
        .unwrap_or_default()
        .trim()
        .chars()
        .take(300)
        .collect()
}

fn flag(v: &Value, key: &str) -> bool {
    v.get(key).and_then(Value::as_bool).unwrap_or(false)
}

/// Text kept to a card's length.
fn clip(text: &str) -> String {
    const MAX: usize = 300;
    if text.chars().count() <= MAX {
        return text.to_owned();
    }
    let cut: String = text.chars().take(MAX - 1).collect();
    format!("{}…", cut.trim_end())
}

/// Release notes' first paragraph of words, past headings, as plain text:
/// the Markdown's emphasis and code marks taken out, its lines joined.
fn first_paragraph(notes: &str) -> Option<String> {
    let notes = notes.replace('\r', "");
    let paragraph = notes
        .split("\n\n")
        .map(str::trim)
        .find(|p| !p.is_empty() && !p.starts_with('#') && !p.starts_with("<!--"))?;
    let plain = paragraph
        .lines()
        .map(str::trim)
        .collect::<Vec<_>>()
        .join(" ")
        .replace("**", "")
        .replace("__", "")
        .replace('`', "");
    Some(clip(&plain))
}

/// A repository from any of the three APIs.
pub fn repo_card(url: &str, link: &CodeLink, repo: &Value) -> Option<CodeCard> {
    // Something with an id, rather than an error or a group.
    repo.get("id")?;
    let name = text(repo, "full_name")
        .or_else(|| text(repo, "path_with_namespace"))
        .unwrap_or_else(|| link.repo.clone());
    let mut card = CodeCard::new(url, link, CardKind::Repository, name);
    card.description = text(repo, "description").map(|d| clip(&d));
    card.stars = count(repo, "stargazers_count")
        .or_else(|| count(repo, "stars_count"))
        .or_else(|| count(repo, "star_count"));
    card.forks = count(repo, "forks_count");
    card.language = text(repo, "language");
    card.archived = flag(repo, "archived");
    Some(card)
}

/// A release from any of the three APIs.
pub fn release_card(url: &str, link: &CodeLink, release: &Value) -> Option<CodeCard> {
    let tag = text(release, "tag_name")?;
    let title = text(release, "name").unwrap_or_else(|| tag.clone());
    let mut card = CodeCard::new(url, link, CardKind::Release, title);
    card.description = text(release, "body")
        .or_else(|| text(release, "description"))
        .and_then(|notes| first_paragraph(&notes));
    // Who published it, unless that was a workflow.
    card.author = release
        .get("author")
        .and_then(|a| text(a, "login").or_else(|| text(a, "username")))
        .filter(|a| !a.ends_with("[bot]"));
    card.created_ms = time_ms(release, "published_at").or_else(|| time_ms(release, "released_at"));
    card.prerelease = flag(release, "prerelease") || flag(release, "upcoming_release");
    card.tag = Some(tag);
    Some(card)
}

/// An issue or pull request from GitHub's or Forgejo's API (they're alike).
/// `merged` comes from the pull request's own endpoint, when asked.
pub fn issue_card(url: &str, link: &CodeLink, issue: &Value, pull: Option<&Value>) -> Option<CodeCard> {
    let is_pull = matches!(link.target, Target::Pull(_)) || issue.get("pull_request").is_some_and(|p| !p.is_null());
    let mut card = CodeCard::new(
        url,
        link,
        if is_pull {
            CardKind::PullRequest
        } else {
            CardKind::Issue
        },
        text(issue, "title")?,
    );
    let details = pull.unwrap_or(issue);
    let merged = details.get("merged").and_then(Value::as_bool).unwrap_or(false)
        || details.get("merged_at").is_some_and(|m| !m.is_null())
        || issue.pointer("/pull_request/merged_at").is_some_and(|m| !m.is_null());
    let draft = details.get("draft").and_then(Value::as_bool).unwrap_or(false);
    card.state = Some(match text(issue, "state").as_deref() {
        Some("open") if draft => CardState::Draft,
        Some("open") => CardState::Open,
        _ if merged => CardState::Merged,
        _ if text(issue, "state_reason").as_deref() == Some("not_planned") => CardState::NotPlanned,
        _ => CardState::Closed,
    });
    card.author = issue.get("user").and_then(|u| text(u, "login"));
    card.labels = issue
        .get("labels")
        .and_then(Value::as_array)
        .map(|labels| {
            labels
                .iter()
                .filter_map(|l| {
                    Some(Label {
                        name: text(l, "name")?,
                        color: color(l.get("color").and_then(Value::as_str)),
                    })
                })
                .take(6)
                .collect()
        })
        .unwrap_or_default();
    card.comments = count(issue, "comments");
    card.created_ms = time_ms(issue, "created_at");
    Some(card)
}

/// An issue or merge request from GitLab's API.
pub fn gitlab_card(url: &str, link: &CodeLink, item: &Value) -> Option<CodeCard> {
    let is_pull = matches!(link.target, Target::Pull(_));
    let mut card = CodeCard::new(
        url,
        link,
        if is_pull {
            CardKind::PullRequest
        } else {
            CardKind::Issue
        },
        text(item, "title")?,
    );
    let draft = item.get("draft").and_then(Value::as_bool).unwrap_or(false)
        || item.get("work_in_progress").and_then(Value::as_bool).unwrap_or(false);
    card.state = Some(match text(item, "state").as_deref() {
        Some("opened") if draft => CardState::Draft,
        Some("opened") => CardState::Open,
        Some("merged") => CardState::Merged,
        _ => CardState::Closed,
    });
    card.author = item.get("author").and_then(|a| text(a, "username"));
    card.labels = item
        .get("labels")
        .and_then(Value::as_array)
        .map(|labels| {
            labels
                .iter()
                .filter_map(|l| match l {
                    Value::String(name) => Some(Label {
                        name: name.clone(),
                        color: None,
                    }),
                    l => Some(Label {
                        name: text(l, "name")?,
                        color: color(l.get("color").and_then(Value::as_str)),
                    }),
                })
                .take(6)
                .collect()
        })
        .unwrap_or_default();
    card.comments = count(item, "user_notes_count");
    card.created_ms = time_ms(item, "created_at");
    Some(card)
}

/// A commit from any of the three APIs.
pub fn commit_card(url: &str, link: &CodeLink, commit: &Value) -> Option<CodeCard> {
    let (message, author, date, sha, stats) = match link.forge {
        Forge::GitLab => (
            text(commit, "message").or_else(|| text(commit, "title"))?,
            text(commit, "author_name"),
            time_ms(commit, "created_at"),
            text(commit, "id"),
            commit.get("stats"),
        ),
        Forge::GitHub | Forge::Forgejo => {
            let inner = commit.get("commit")?;
            (
                text(inner, "message")?,
                commit
                    .get("author")
                    .and_then(|a| text(a, "login"))
                    .or_else(|| inner.get("author").and_then(|a| text(a, "name"))),
                inner.get("author").and_then(|a| time_ms(a, "date")),
                text(commit, "sha"),
                commit.get("stats"),
            )
        }
    };
    let mut card = CodeCard::new(url, link, CardKind::Commit, first_line(&message));
    card.author = author;
    card.created_ms = date;
    card.short_sha = sha.map(|s| s.chars().take(7).collect());
    card.additions = stats.and_then(|s| count(s, "additions"));
    card.deletions = stats.and_then(|s| count(s, "deletions"));
    Some(card)
}

/// Lines `start..=end` of a file's text, as a card.
pub fn lines_card(url: &str, link: &CodeLink, file: &str) -> Option<CodeCard> {
    let Target::Lines { path, start, end, .. } = &link.target else {
        return None;
    };
    let lines: Vec<String> = file
        .lines()
        .skip(*start as usize - 1)
        .take((end - start + 1) as usize)
        .map(|l| l.chars().take(300).collect())
        .collect();
    if lines.is_empty() {
        return None;
    }
    let mut card = CodeCard::new(url, link, CardKind::Lines, path.clone());
    card.first_line = Some(*start);
    card.lines = lines;
    Some(card)
}

/// Encodes a path part for a URL.
fn encode(s: &str) -> String {
    s.bytes()
        .map(|b| match b {
            b'A'..=b'Z' | b'a'..=b'z' | b'0'..=b'9' | b'-' | b'.' | b'_' | b'~' => (b as char).to_string(),
            _ => format!("%{b:02X}"),
        })
        .collect()
}

/// Fetches cards and keeps them for a while.
pub struct CodeCards {
    http: reqwest::Client,
    kept: Mutex<HashMap<String, (Instant, Option<CodeCard>)>>,
    /// GitHub said we're out of requests until then.
    github_until: Mutex<Option<Instant>>,
}

impl Default for CodeCards {
    fn default() -> Self {
        Self {
            http: crate::net::builder()
                .user_agent("Miscord")
                .timeout(Duration::from_secs(10))
                .build()
                .unwrap_or_default(),
            kept: Mutex::default(),
            github_until: Mutex::default(),
        }
    }
}

impl CodeCards {
    /// The card for `url`, or none when it isn't a link to code, the forge
    /// doesn't know it, or it can't be asked just now.
    pub async fn card(&self, url: &str) -> Option<CodeCard> {
        let link = parse(url)?;
        if let Some((at, card)) = self.kept.lock().unwrap().get(url)
            && at.elapsed() < if card.is_some() { KEEP_FOR } else { KEEP_MISSING_FOR }
        {
            return card.clone();
        }
        let card = self.fetch(url, &link).await;
        self.kept
            .lock()
            .unwrap()
            .insert(url.to_owned(), (Instant::now(), card.clone()));
        card
    }

    async fn fetch(&self, url: &str, link: &CodeLink) -> Option<CodeCard> {
        if link.forge == Forge::GitHub
            && self
                .github_until
                .lock()
                .unwrap()
                .is_some_and(|until| Instant::now() < until)
        {
            return None;
        }
        let repo = &link.repo;
        let host = &link.host;
        match (link.forge, &link.target) {
            (Forge::GitHub, Target::Repo) => repo_card(
                url,
                link,
                &self.json(&format!("https://api.github.com/repos/{repo}"), link).await?,
            ),
            (Forge::GitHub, Target::Release(tag)) => {
                let which = tag.as_ref().map_or("latest".to_owned(), |t| format!("tags/{t}"));
                release_card(
                    url,
                    link,
                    &self
                        .json(&format!("https://api.github.com/repos/{repo}/releases/{which}"), link)
                        .await?,
                )
            }
            (Forge::GitHub, Target::Issue(n)) => issue_card(
                url,
                link,
                &self
                    .json(&format!("https://api.github.com/repos/{repo}/issues/{n}"), link)
                    .await?,
                None,
            ),
            (Forge::GitHub, Target::Pull(n)) => {
                let issue = self
                    .json(&format!("https://api.github.com/repos/{repo}/issues/{n}"), link)
                    .await?;
                let pull = self
                    .json(&format!("https://api.github.com/repos/{repo}/pulls/{n}"), link)
                    .await;
                issue_card(url, link, &issue, pull.as_ref())
            }
            (Forge::GitHub, Target::Commit(sha)) => commit_card(
                url,
                link,
                &self
                    .json(&format!("https://api.github.com/repos/{repo}/commits/{sha}"), link)
                    .await?,
            ),
            (Forge::GitHub, Target::Lines { git_ref, path, .. }) => {
                let raw = format!("https://raw.githubusercontent.com/{repo}/{git_ref}/{path}");
                lines_card(url, link, &self.text(&raw).await?)
            }
            (Forge::Forgejo, Target::Repo) => repo_card(
                url,
                link,
                &self.json(&format!("https://{host}/api/v1/repos/{repo}"), link).await?,
            ),
            (Forge::Forgejo, Target::Release(tag)) => {
                let which = tag.as_ref().map_or("latest".to_owned(), |t| format!("tags/{t}"));
                release_card(
                    url,
                    link,
                    &self
                        .json(&format!("https://{host}/api/v1/repos/{repo}/releases/{which}"), link)
                        .await?,
                )
            }
            (Forge::Forgejo, Target::Issue(n) | Target::Pull(n)) => {
                let issue = self
                    .json(&format!("https://{host}/api/v1/repos/{repo}/issues/{n}"), link)
                    .await?;
                let pull = match link.target {
                    Target::Pull(_) => {
                        self.json(&format!("https://{host}/api/v1/repos/{repo}/pulls/{n}"), link)
                            .await
                    }
                    _ => None,
                };
                issue_card(url, link, &issue, pull.as_ref())
            }
            (Forge::Forgejo, Target::Commit(sha)) => commit_card(
                url,
                link,
                &self
                    .json(
                        &format!("https://{host}/api/v1/repos/{repo}/git/commits/{sha}?stat=true"),
                        link,
                    )
                    .await?,
            ),
            (Forge::Forgejo, Target::Lines { git_ref, path, .. }) => {
                let raw = format!("https://{host}/api/v1/repos/{repo}/raw/{path}?ref={}", encode(git_ref));
                lines_card(url, link, &self.text(&raw).await?)
            }
            (Forge::GitLab, target) => {
                let project = format!("https://{host}/api/v4/projects/{}", encode(repo));
                match target {
                    Target::Repo => repo_card(url, link, &self.json(&project, link).await?),
                    Target::Release(tag) => {
                        let which = tag.as_deref().unwrap_or("permalink/latest");
                        release_card(url, link, &self.json(&format!("{project}/releases/{which}"), link).await?)
                    }
                    Target::Issue(n) => {
                        gitlab_card(url, link, &self.json(&format!("{project}/issues/{n}"), link).await?)
                    }
                    Target::Pull(n) => gitlab_card(
                        url,
                        link,
                        &self.json(&format!("{project}/merge_requests/{n}"), link).await?,
                    ),
                    Target::Commit(sha) => commit_card(
                        url,
                        link,
                        &self.json(&format!("{project}/repository/commits/{sha}"), link).await?,
                    ),
                    Target::Lines { git_ref, path, .. } => {
                        let raw = format!(
                            "{project}/repository/files/{}/raw?ref={}",
                            encode(path),
                            encode(git_ref)
                        );
                        lines_card(url, link, &self.text(&raw).await?)
                    }
                }
            }
        }
    }

    async fn get(&self, url: &str) -> Option<reqwest::Response> {
        match self.http.get(url).send().await {
            Ok(response) => Some(response),
            Err(e) => {
                tracing::debug!("code card {url}: {e}");
                None
            }
        }
    }

    async fn json(&self, url: &str, link: &CodeLink) -> Option<Value> {
        let response = self.get(url).await?;
        let status = response.status();
        if link.forge == Forge::GitHub
            && (status == StatusCode::FORBIDDEN || status == StatusCode::TOO_MANY_REQUESTS)
            && response
                .headers()
                .get("x-ratelimit-remaining")
                .and_then(|v| v.to_str().ok())
                == Some("0")
        {
            let reset = response
                .headers()
                .get("x-ratelimit-reset")
                .and_then(|v| v.to_str().ok()?.parse::<u64>().ok())
                .and_then(|reset| {
                    let now = std::time::SystemTime::now()
                        .duration_since(std::time::UNIX_EPOCH)
                        .ok()?
                        .as_secs();
                    Some(Duration::from_secs(reset.saturating_sub(now)))
                })
                .unwrap_or(Duration::from_secs(15 * 60));
            *self.github_until.lock().unwrap() = Some(Instant::now() + reset);
            return None;
        }
        if !status.is_success() {
            return None;
        }
        serde_json::from_slice(&response.bytes().await.ok()?).ok()
    }

    async fn text(&self, url: &str) -> Option<String> {
        let response = self.get(url).await?;
        if !response.status().is_success() || response.content_length().is_some_and(|n| n as usize > FILE_MAX_BYTES) {
            return None;
        }
        let bytes = response.bytes().await.ok()?;
        if bytes.len() > FILE_MAX_BYTES {
            return None;
        }
        String::from_utf8(bytes.to_vec()).ok()
    }
}

#[cfg(test)]
mod tests {
    use serde_json::json;

    use super::*;

    #[test]
    fn links_to_code_are_taken_apart() {
        let gh = parse("https://github.com/rust-lang/rust/issues/42").unwrap();
        assert_eq!(
            (gh.forge, gh.repo.as_str(), &gh.target),
            (Forge::GitHub, "rust-lang/rust", &Target::Issue(42))
        );
        assert_eq!(
            parse("https://github.com/o/r/pull/7/files").unwrap().target,
            Target::Pull(7)
        );
        assert_eq!(
            parse("https://github.com/o/r/commit/abc1234def").unwrap().target,
            Target::Commit("abc1234def".into())
        );
        assert_eq!(
            parse("https://github.com/o/r/blob/main/src/lib.rs#L10-L12")
                .unwrap()
                .target,
            Target::Lines {
                git_ref: "main".into(),
                path: "src/lib.rs".into(),
                start: 10,
                end: 12
            }
        );
        // A file without lines, a forge's own pages, other hosts: no card.
        assert!(parse("https://github.com/o/r/blob/main/README.md").is_none());
        assert!(parse("https://github.com/settings/profile").is_none());
        assert!(parse("https://github.com/o").is_none());
        assert!(parse("https://gitlab.com/explore/projects").is_none());
        assert!(parse("https://example.org/o/r/issues/1").is_none());
        assert!(parse("http://github.com/o/r/issues/1").is_none());

        let gl = parse("https://gitlab.com/group/sub/project/-/merge_requests/5").unwrap();
        assert_eq!(
            (gl.forge, gl.repo.as_str(), &gl.target),
            (Forge::GitLab, "group/sub/project", &Target::Pull(5))
        );
        assert_eq!(
            parse("https://gitlab.com/g/p/-/blob/v1.0/a/b.py#L3-9").unwrap().target,
            Target::Lines {
                git_ref: "v1.0".into(),
                path: "a/b.py".into(),
                start: 3,
                end: 9
            }
        );

        let cb = parse("https://codeberg.org/forgejo/forgejo/pulls/9").unwrap();
        assert_eq!(
            (cb.forge, cb.forge.name(&cb.host).as_str()),
            (Forge::Forgejo, "Codeberg")
        );
        assert_eq!(
            parse("https://codeberg.org/o/r/src/branch/main/x.rs#L4")
                .unwrap()
                .target,
            Target::Lines {
                git_ref: "main".into(),
                path: "x.rs".into(),
                start: 4,
                end: 4
            }
        );
        // Long ranges are cut short.
        let Target::Lines { start, end, .. } = parse("https://github.com/o/r/blob/m/f#L1-L500").unwrap().target else {
            panic!()
        };
        assert_eq!((start, end), (1, SNIPPET_MAX_LINES));
    }

    #[test]
    fn github_issues_and_pulls_become_cards() {
        let link = parse("https://github.com/o/r/pull/7").unwrap();
        let issue = json!({
            "title": "Make it faster", "state": "closed", "user": {"login": "ash"}, "comments": 3,
            "created_at": "2026-11-30T09:00:00Z", "pull_request": {"merged_at": "2026-12-01T10:00:00Z"},
            "labels": [{"name": "perf", "color": "FBCA04"}, {"name": "core"}],
        });
        let card = issue_card("u", &link, &issue, None).unwrap();
        assert_eq!(card.kind, CardKind::PullRequest);
        assert_eq!(card.state, Some(CardState::Merged));
        assert_eq!(card.author.as_deref(), Some("ash"));
        assert_eq!(
            card.labels[0],
            Label {
                name: "perf".into(),
                color: Some("#fbca04".into())
            }
        );
        assert_eq!(card.comments, Some(3));
        assert_eq!(card.number, Some(7));

        let link = parse("https://github.com/o/r/issues/1").unwrap();
        let issue = json!({"title": "Nope", "state": "closed", "state_reason": "not_planned"});
        assert_eq!(
            issue_card("u", &link, &issue, None).unwrap().state,
            Some(CardState::NotPlanned)
        );
        let draft = json!({"title": "WIP", "state": "open"});
        let link = parse("https://github.com/o/r/pull/2").unwrap();
        assert_eq!(
            issue_card("u", &link, &draft, Some(&json!({"draft": true})))
                .unwrap()
                .state,
            Some(CardState::Draft)
        );
    }

    #[test]
    fn commits_and_lines_become_cards() {
        let link = parse("https://github.com/o/r/commit/abcdef1234").unwrap();
        let commit = json!({
            "sha": "abcdef1234567", "author": {"login": "ash"},
            "commit": {"message": "Fix the thing\n\nLonger story", "author": {"name": "Ash", "date": "2026-11-30T09:00:00Z"}},
            "stats": {"additions": 10, "deletions": 2},
        });
        let card = commit_card("u", &link, &commit).unwrap();
        assert_eq!(
            (
                card.title.as_str(),
                card.short_sha.as_deref(),
                card.additions,
                card.deletions
            ),
            ("Fix the thing", Some("abcdef1"), Some(10), Some(2))
        );

        let link = parse("https://gitlab.com/g/p/-/commit/abcdef1234").unwrap();
        let commit = json!({"id": "abcdef1234", "message": "GitLab's", "author_name": "Bo", "stats": {"additions": 1}});
        assert_eq!(commit_card("u", &link, &commit).unwrap().author.as_deref(), Some("Bo"));

        let link = parse("https://github.com/o/r/blob/main/f.rs#L2-L3").unwrap();
        let card = lines_card("u", &link, "one\ntwo\nthree\nfour").unwrap();
        assert_eq!(
            (card.first_line, card.lines.as_slice()),
            (Some(2), ["two".to_owned(), "three".to_owned()].as_slice())
        );
        let past_the_end = parse("https://github.com/o/r/blob/main/f.rs#L9").unwrap();
        assert!(lines_card("u", &past_the_end, "one").is_none());
    }

    #[test]
    fn repositories_and_releases_are_taken_apart() {
        let repo = parse("https://github.com/SuperFes/Miscord").unwrap();
        assert_eq!((repo.repo.as_str(), &repo.target), ("SuperFes/Miscord", &Target::Repo));
        assert_eq!(parse("https://github.com/o/r.git/").unwrap().repo, "o/r");
        assert_eq!(
            parse("https://github.com/o/r/releases/tag/v0.34.0").unwrap().target,
            Target::Release(Some("v0.34.0".into()))
        );
        assert_eq!(
            parse("https://github.com/o/r/releases/latest").unwrap().target,
            Target::Release(None)
        );
        assert!(parse("https://github.com/o/r/releases").is_none());
        assert_eq!(
            parse("https://codeberg.org/forgejo/forgejo").unwrap().target,
            Target::Repo
        );
        let gl = parse("https://gitlab.com/g/sub/p").unwrap();
        assert_eq!((gl.repo.as_str(), &gl.target), ("g/sub/p", &Target::Repo));
        assert_eq!(
            parse("https://gitlab.com/g/p/-/releases/v1.2").unwrap().target,
            Target::Release(Some("v1.2".into()))
        );
        assert_eq!(
            parse("https://gitlab.com/g/p/-/releases/permalink/latest").unwrap().target,
            Target::Release(None)
        );
    }

    #[test]
    fn repositories_and_releases_become_cards() {
        let link = parse("https://github.com/SuperFes/Miscord").unwrap();
        let repo = json!({
            "id": 1, "full_name": "SuperFes/Miscord", "description": "A Discord-like Matrix client.",
            "stargazers_count": 12, "forks_count": 3, "language": "Dart", "archived": false,
        });
        let card = repo_card("u", &link, &repo).unwrap();
        assert_eq!(
            (card.kind, card.title.as_str(), card.description.as_deref(), card.stars, card.forks, card.language.as_deref()),
            (CardKind::Repository, "SuperFes/Miscord", Some("A Discord-like Matrix client."), Some(12), Some(3), Some("Dart"))
        );
        // GitLab's group, or an error: no card.
        assert!(repo_card("u", &link, &json!({"message": "404 Project Not Found"})).is_none());
        let gitlab = json!({"id": 2, "path_with_namespace": "g/p", "star_count": 4, "archived": true});
        let card = repo_card("u", &parse("https://gitlab.com/g/p").unwrap(), &gitlab).unwrap();
        assert_eq!((card.stars, card.archived), (Some(4), true));

        let link = parse("https://github.com/o/r/releases/tag/v0.34.0").unwrap();
        let release = json!({
            "tag_name": "v0.34.0", "name": "Miscord 0.34.0", "prerelease": false,
            "published_at": "2026-12-16T02:30:44Z", "author": {"login": "github-actions[bot]"},
            "body": "## What's new\r\n\r\nCalls that **hold**\r\ntogether.\r\n\r\n### Calls\r\n- more",
        });
        let card = release_card("u", &link, &release).unwrap();
        assert_eq!(
            (card.kind, card.title.as_str(), card.tag.as_deref(), card.description.as_deref(), card.author),
            (CardKind::Release, "Miscord 0.34.0", Some("v0.34.0"), Some("Calls that hold together."), None)
        );
        let gitlab = json!({"tag_name": "v1", "description": "Fixes", "upcoming_release": true, "author": {"username": "bo"}});
        let card = release_card("u", &link, &gitlab).unwrap();
        assert_eq!(
            (card.title.as_str(), card.description.as_deref(), card.prerelease, card.author.as_deref()),
            ("v1", Some("Fixes"), true, Some("bo"))
        );
    }

    #[test]
    fn gitlab_states() {
        let link = parse("https://gitlab.com/g/p/-/merge_requests/3").unwrap();
        let mr = json!({"title": "T", "state": "merged", "author": {"username": "bo"}, "labels": ["bug"]});
        let card = gitlab_card("u", &link, &mr).unwrap();
        assert_eq!(
            (card.state, card.author.as_deref()),
            (Some(CardState::Merged), Some("bo"))
        );
        assert_eq!(
            card.labels,
            [Label {
                name: "bug".into(),
                color: None
            }]
        );
    }
}

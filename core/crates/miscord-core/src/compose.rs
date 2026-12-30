//! Turns what the composer sends into message content, in one pass over
//! the Markdown as it was typed.
//!
//! Besides Markdown:
//! - Mentions the composer picked arrive as what was typed (`@Mira`,
//!   `#general`) with where each goes. They become `matrix.to` links in the
//!   HTML body, which other clients show as pills, plain names in the plain
//!   body, and mentioned people go into `m.mentions` so their clients
//!   notify them. A `matrix.to` link written out by hand counts the same.
//! - `@room` as a word notifies everyone (where the sender may).
//! - A role picked in the composer (`@Moderators`, its link [`ROLE`] and
//!   the role's ID) notifies its members, who go into `m.mentions`; the
//!   HTML body has it in the role's colour, as a `data-miscord-role` span.
//! - `:shortcode:`s of the custom emoji passed in become inline images.
//! - As on Discord, `||text||` is a spoiler, and `__text__` is underlined
//!   rather than bold. A spoiler's text stays out of the plain body, which
//!   notifications show.
//! - A message (not a caption) may start with a command, as on Discord
//!   and IRC: `/me waves` is an emote ("* Sam waves"); `/shrug`,
//!   `/tableflip` and `/unflip` add their faces; `/spoiler text` hides
//!   it all. `//` sends a leading `/` as it is. `/confetti` and the
//!   other [effects](crate::effects) send the message with its effect.
//!   `/tts text` sends the text marked to be read aloud ([`TTS`]).
//!
//! - `@silent` at the start, as on Discord, sends it without notifying
//!   anyone (see [`SILENT`]); so does [`Draft::silent`].
//!
//! None of it happens in code.

use std::borrow::Cow;
use std::collections::BTreeMap;
use std::ops::Range;

use matrix_sdk::ruma::events::Mentions;
use matrix_sdk::ruma::events::room::message::{
    EmoteMessageEventContent, FormattedBody, MessageType, TextMessageEventContent,
};
use matrix_sdk::ruma::{OwnedUserId, UserId};
use pulldown_cmark::{CowStr, Event, Options, Parser, Tag, TagEnd};

use crate::effects::Effect;
use crate::emotes::Emotes;

const MATRIX_TO: &str = "https://matrix.to/#/";

/// A field in a message's content: `true` asks Miscord not to notify of
/// it. Mentions still count, as Discord's `@silent`; other apps notify
/// as usual.
pub const SILENT: &str = "com.miscord.silent";

/// A field in a message's content: `true` asks Miscord to read it aloud
/// to those who have the channel open and let such messages be read, as
/// Discord's `/tts`. Other apps show the text as usual.
pub const TTS: &str = "com.miscord.tts";

/// What starts a message sent silently.
const SILENT_PREFIX: &str = "@silent";

/// What a spoiler is in the plain body (the spec's fallback, without the
/// link to its text).
const SPOILER_FALLBACK: &str = "[Spoiler]";

/// The link a picked role mention has in place of a `matrix.to` one,
/// before its ID.
pub const ROLE: &str = "miscord-role:";

/// Mentions picked in the composer: what was typed for each (`@Mira`,
/// `#general`) → its `matrix.to` link, or [`ROLE`] and a role's ID.
pub type Picked = BTreeMap<String, String>;

/// A role that may be mentioned: its colour and who has it.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct RoleMention {
    pub color: Option<String>,
    pub members: Vec<OwnedUserId>,
}

/// What the composer sends: Markdown as it was typed, the mentions picked
/// in it, the custom emoji it may use, and the roles its mentions may name
/// (ID → role).
#[derive(Debug, Clone, Default)]
pub struct Draft {
    pub text: String,
    pub mentions: Picked,
    pub emotes: Emotes,
    pub roles: BTreeMap<String, RoleMention>,
    /// Sent without notifying anyone.
    pub silent: bool,
}

impl From<&str> for Draft {
    fn from(text: &str) -> Self {
        Self { text: text.to_owned(), ..Self::default() }
    }
}

impl Draft {
    /// Message content for the draft, plus who it mentions.
    pub fn content(&self) -> (TextMessageEventContent, Mentions) {
        compose(&self.text, &self.mentions, &self.emotes, &self.roles)
    }

    /// The draft as a message: its command carried out, so `/me` makes an
    /// emote; plus who it mentions.
    pub fn message(&self) -> (MessageType, Mentions) {
        let (_, text) = silent_prefix(&self.text);
        let (kind, text) = command(text);
        let (content, mentions) = compose(&text, &self.mentions, &self.emotes, &self.roles);
        let message = match kind {
            Kind::Emote => {
                let mut emote = EmoteMessageEventContent::plain(content.body);
                emote.formatted = content.formatted;
                MessageType::Emote(emote)
            }
            Kind::Effect(effect) => effect_message(effect, content),
            Kind::Text => MessageType::Text(content),
        };
        (message, mentions)
    }

    /// Nothing but blanks.
    pub fn is_blank(&self) -> bool {
        self.text.trim().is_empty()
    }

    /// Sent with `/tts`, to be read aloud ([`TTS`]).
    pub fn is_tts(&self) -> bool {
        let (_, text) = silent_prefix(&self.text);
        text.strip_prefix("/tts").is_some_and(|rest| rest.starts_with(char::is_whitespace) && !rest.trim().is_empty())
    }

    /// To be sent without notifying anyone: asked for, or `@silent` first.
    pub fn is_silent(&self) -> bool {
        self.silent || silent_prefix(&self.text).0
    }
}

/// Whether `text` starts with `@silent` (then a space or nothing), and
/// what's after it.
fn silent_prefix(text: &str) -> (bool, &str) {
    match text.strip_prefix(SILENT_PREFIX) {
        Some(rest) if rest.is_empty() || rest.starts_with(char::is_whitespace) => (true, rest.trim_start()),
        _ => (false, text),
    }
}

/// What a message is sent as.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
enum Kind {
    Text,
    Emote,
    /// Element's message type for the effect.
    Effect(Effect),
}

/// Whether `/name` is one of Miscord's own commands, which win over a
/// bot's of the same name.
pub fn is_ours(name: &str) -> bool {
    Effect::of_command(name).is_some() || matches!(name, "me" | "shrug" | "tableflip" | "unflip" | "spoiler" | "tts")
}

/// Carries out a command at the start of `text`: what it's sent as, and
/// the text to send. Anything else starting with `/` goes as it is.
fn command(text: &str) -> (Kind, Cow<'_, str>) {
    let Some(rest) = text.strip_prefix('/') else { return (Kind::Text, text.into()) };
    if rest.starts_with('/') {
        return (Kind::Text, rest.into());
    }
    let (name, arg) = rest.split_once(char::is_whitespace).unwrap_or((rest, ""));
    let with = |face: &str| {
        (Kind::Text, Cow::Owned(if arg.trim().is_empty() { face.to_owned() } else { format!("{arg} {face}") }))
    };
    if let Some(effect) = Effect::of_command(name) {
        // As Element sends it: alone, an emote whose emoji sets it off.
        return match arg.trim() {
            "" => (Kind::Emote, effect.fallback().into()),
            _ => (Kind::Effect(effect), arg.trim_start().into()),
        };
    }
    match name {
        "me" if !arg.trim().is_empty() => (Kind::Emote, arg.into()),
        // Escaped, as Markdown would eat its arm otherwise.
        "shrug" => with(r"¯\\\_(ツ)\_/¯"),
        "tableflip" => with("(╯°□°)╯︵ ┻━┻"),
        "unflip" => with("┬─┬ノ( º _ ºノ)"),
        "spoiler" if !arg.trim().is_empty() => (Kind::Text, format!("||{}||", arg.trim()).into()),
        "tts" if !arg.trim().is_empty() => (Kind::Text, arg.trim_start().into()),
        _ => (Kind::Text, text.into()),
    }
}

/// `content` as `effect`'s message type, its formatting and all.
fn effect_message(effect: Effect, content: TextMessageEventContent) -> MessageType {
    let body = content.body.clone();
    let mut data = match serde_json::to_value(&content) {
        Ok(serde_json::Value::Object(o)) => o,
        _ => serde_json::Map::new(),
    };
    data.remove("body");
    data.remove("msgtype");
    MessageType::new(effect.msgtype(), body, data).unwrap_or(MessageType::Text(content))
}

fn compose(
    text: &str,
    picked: &Picked,
    emotes: &Emotes,
    roles: &BTreeMap<String, RoleMention>,
) -> (TextMessageEventContent, Mentions) {
    let parsed = parse(text);
    let found = find(text, &parsed, picked, emotes, roles);
    let mut content = TextMessageEventContent::plain(found.body(text));
    content.formatted = html(text, &found.apply(text, parsed)).map(FormattedBody::html);
    let mut mentions = Mentions::with_user_ids(found.users);
    mentions.room = found.room;
    (content, mentions)
}

/// A formula as Element sends it, in a `span` or (on a line of its own) a
/// `div`.
fn maths(tag: &str, tex: &str) -> String {
    // Quotes too, for the attribute.
    let escaped = tex
        .trim()
        .replace('&', "&amp;")
        .replace('<', "&lt;")
        .replace('>', "&gt;")
        .replace('"', "&quot;");
    format!(r#"<{tag} data-mx-maths="{escaped}"><code>{escaped}</code></{tag}>"#)
}

/// The Markdown's events, each with where it is in `text`. Line breaks are
/// kept, as ruma's `TextMessageEventContent::markdown` keeps them, and
/// strong text written with underscores is underlined.
fn parse(text: &str) -> Vec<(Event<'_>, Range<usize>)> {
    const OPTIONS: Options =
        Options::ENABLE_TABLES.union(Options::ENABLE_STRIKETHROUGH).union(Options::ENABLE_MATH);

    let mut underlined = Vec::new();
    let mut parsed = Vec::new();
    for (event, range) in Parser::new_ext(text, OPTIONS).into_offset_iter() {
        let event = match event {
            Event::SoftBreak => Event::HardBreak,
            Event::Start(Tag::Strong) => {
                underlined.push(text[range.clone()].starts_with("__"));
                match underlined.last() {
                    Some(true) => Event::InlineHtml("<u>".into()),
                    _ => Event::Start(Tag::Strong),
                }
            }
            Event::End(TagEnd::Strong) => match underlined.pop() {
                Some(true) => Event::InlineHtml("</u>".into()),
                _ => Event::End(TagEnd::Strong),
            },
            // Prices aren't formulas: "$5/$6" is text.
            Event::InlineMath(_) if text[range.end..].starts_with(|c: char| c.is_ascii_digit()) => {
                Event::Text(text[range.clone()].to_owned().into())
            }
            // As Element sends formulas: the TeX in an attribute, and as code
            // for apps that don't draw it.
            Event::InlineMath(tex) => Event::InlineHtml(maths("span", &tex).into()),
            Event::DisplayMath(tex) => Event::InlineHtml(maths("div", &tex).into()),
            event => event,
        };
        parsed.push((event, range));
    }
    parsed
}

/// Something found in the text: the HTML to put in place of `range`.
struct Cut {
    range: Range<usize>,
    html: String,
}

/// What [find] found.
#[derive(Default)]
struct Found {
    /// In order, not overlapping.
    cuts: Vec<Cut>,
    /// Ranges of the text that the plain body says otherwise, and what it
    /// says instead.
    plain: Vec<(Range<usize>, String)>,
    users: Vec<OwnedUserId>,
    room: bool,
}

/// Finds mentions, emoji, spoilers and `@room` in the text that's written as
/// it is (not escaped, nor in code), a block (paragraph, heading, table
/// cell…) at a time, and `matrix.to` links written out by hand.
fn find(
    text: &str,
    events: &[(Event, Range<usize>)],
    picked: &Picked,
    emotes: &Emotes,
    roles: &BTreeMap<String, RoleMention>,
) -> Found {
    let mut found = Found::default();
    let mut blocks: Vec<Vec<Range<usize>>> = vec![Vec::new()];
    let mut in_code = false;
    let mut link: Option<(Range<usize>, String)> = None;
    for (event, range) in events {
        match event {
            Event::Start(Tag::CodeBlock(_)) => in_code = true,
            Event::End(TagEnd::CodeBlock) => in_code = false,
            Event::Start(Tag::Link { dest_url, .. }) if dest_url.starts_with(MATRIX_TO) => {
                found.add_user(dest_url);
                link = Some((range.clone(), String::new()));
            }
            Event::End(TagEnd::Link) => found.plain.extend(link.take()),
            Event::Text(s) | Event::Code(s) if link.is_some() => {
                link.as_mut().expect("in a link").1.push_str(s);
            }
            _ => {}
        }
        match event {
            Event::Text(s) if !in_code && text.get(range.clone()) == Some(s.as_ref()) => {
                blocks.last_mut().expect("a block").push(range.clone());
            }
            Event::Start(tag) if is_block(tag) => blocks.push(Vec::new()),
            Event::End(tag) if ends_block(*tag) => blocks.push(Vec::new()),
            _ => {}
        }
    }

    // Longest first, so "@Sam Smith" wins over "@Sam".
    let mut picked: Vec<_> = picked.iter().collect();
    picked.sort_by_key(|(typed, _)| std::cmp::Reverse(typed.len()));
    let word_edge = |i: usize, before: bool| {
        let c = if before { text[..i].chars().next_back() } else { text[i..].chars().next() };
        !c.is_some_and(|c| c.is_alphanumeric() || c == '_')
    };

    for literal in blocks.iter().filter(|b| !b.is_empty()) {
        let is_literal = |r: Range<usize>| r.clone().all(|i| literal.iter().any(|l| l.contains(&i)));
        let mut markers = Vec::new();
        let (mut i, end) = (literal[0].start, literal[literal.len() - 1].end);
        while i < end {
            let rest = &text[i..end];
            if rest.starts_with("||") && is_literal(i..i + 2) {
                markers.push(i);
                i += 2;
                continue;
            }
            if let Some((typed, href)) = picked.iter().find(|(typed, _)| {
                rest.starts_with(typed.as_str())
                    && is_literal(i..i + typed.len())
                    && word_edge(i, true)
                    && word_edge(i + typed.len(), false)
            }) {
                let range = i..i + typed.len();
                if let Some(id) = href.strip_prefix(ROLE) {
                    // A role keeps its `@`, in its colour; its members are
                    // the ones mentioned.
                    if let Some(role) = roles.get(id) {
                        found.cuts.push(Cut { range, html: role_html(id, role, typed) });
                        for member in &role.members {
                            if !found.users.contains(member) {
                                found.users.push(member.clone());
                            }
                        }
                    }
                    i += typed.len();
                    continue;
                }
                // A person by their plain name, as other clients expect; a
                // channel keeps its `#`.
                let label = typed.strip_prefix('@').unwrap_or(typed);
                found.cuts.push(Cut { range: range.clone(), html: link_html(href, label) });
                found.plain.push((range, label.to_owned()));
                found.add_user(href);
                i += typed.len();
                continue;
            }
            if rest.starts_with(':')
                && let Some(len) = rest[1..].find(':')
                && let Some(url) = emotes.get(&rest[1..1 + len])
                && is_literal(i..i + len + 2)
            {
                found.cuts.push(Cut { range: i..i + len + 2, html: emote_html(&rest[..len + 2], url) });
                i += len + 2;
                continue;
            }
            if rest.starts_with("@room")
                && is_literal(i..i + 5)
                && word_edge(i, true)
                && !rest[5..].starts_with(|c: char| c.is_alphanumeric() || c == '_' || c == ':')
            {
                found.room = true;
            }
            i += rest.chars().next().map_or(1, char::len_utf8);
        }
        for [open, close] in markers.as_chunks::<2>().0 {
            if *close > open + 2 {
                found.cuts.push(Cut { range: *open..open + 2, html: "<span data-mx-spoiler>".into() });
                found.cuts.push(Cut { range: *close..close + 2, html: "</span>".into() });
                found.plain.push((*open..close + 2, SPOILER_FALLBACK.into()));
            }
        }
    }
    found.cuts.sort_by_key(|c| c.range.start);
    found.plain.sort_by_key(|(r, _)| r.start);
    found
}

impl Found {
    fn add_user(&mut self, href: &str) {
        let target = href.strip_prefix(MATRIX_TO).unwrap_or_default();
        let target = percent_decode(target.split('?').next().unwrap_or_default());
        if let Ok(user) = UserId::parse(target.as_str())
            && !self.users.contains(&user)
        {
            self.users.push(user);
        }
    }

    /// The plain body: the text as typed, but with names for mentions and
    /// links, and spoilers hidden. What's in a spoiler stays hidden.
    fn body(&self, text: &str) -> String {
        let mut out = String::with_capacity(text.len());
        let mut from = 0;
        for (range, instead) in &self.plain {
            if range.start < from {
                continue;
            }
            out.push_str(&text[from..range.start]);
            out.push_str(instead);
            from = range.end;
        }
        out.push_str(&text[from..]);
        out
    }

    /// `events` with the cuts made: the text each covers gives way to its
    /// HTML. A cut can run over several text events.
    fn apply<'a>(&self, text: &str, events: Vec<(Event<'a>, Range<usize>)>) -> Vec<Event<'a>> {
        if self.cuts.is_empty() {
            return events.into_iter().map(|(e, _)| e).collect();
        }
        let mut out = Vec::with_capacity(events.len() + self.cuts.len());
        for (event, range) in events {
            let literal = matches!(&event, Event::Text(s) if text.get(range.clone()) == Some(s.as_ref()));
            let cuts: Vec<_> = self
                .cuts
                .iter()
                .filter(|c| c.range.start < range.end && c.range.end > range.start)
                .collect();
            if !literal || cuts.is_empty() {
                out.push(event);
                continue;
            }
            let mut from = range.start;
            for cut in cuts {
                if cut.range.start >= from {
                    if cut.range.start > from {
                        out.push(Event::Text(CowStr::from(text[from..cut.range.start].to_owned())));
                    }
                    out.push(Event::InlineHtml(cut.html.clone().into()));
                }
                from = cut.range.end.min(range.end).max(from);
            }
            if from < range.end {
                out.push(Event::Text(CowStr::from(text[from..range.end].to_owned())));
            }
        }
        out
    }
}

/// The HTML body for `events`, when there's more to it than the text itself.
/// As ruma's `TextMessageEventContent::markdown`: text that's all on its own
/// isn't wrapped in a paragraph.
fn html(text: &str, events: &[Event]) -> Option<String> {
    let inline = matches!(events.first(), Some(Event::Start(Tag::Paragraph)))
        && matches!(events.last(), Some(Event::End(TagEnd::Paragraph)))
        && !events[1..events.len() - 1].iter().any(|e| matches!(e, Event::Start(tag) if is_block(tag)));
    if inline && !has_markdown(text, &events[1..]) {
        return None;
    }
    let events = if inline { &events[1..events.len() - 1] } else { events };
    let mut html = String::new();
    pulldown_cmark::html::push_html(&mut html, events.iter().cloned());
    Some(html)
}

/// Whether a paragraph's `events` say more than `text` does: anything but
/// its own characters and line breaks.
fn has_markdown(text: &str, events: &[Event]) -> bool {
    let mut pos = 0;
    for event in events {
        match event {
            Event::Text(s) if text[pos..].starts_with(s.as_ref()) => pos += s.len(),
            Event::HardBreak if text[pos..].starts_with("\r\n") => pos += 2,
            Event::HardBreak if text[pos..].starts_with(['\r', '\n']) => pos += 1,
            Event::End(TagEnd::Paragraph) => {}
            _ => return true,
        }
    }
    pos != text.len()
}

fn is_block(tag: &Tag) -> bool {
    !matches!(
        tag,
        Tag::Emphasis
            | Tag::Strong
            | Tag::Strikethrough
            | Tag::Superscript
            | Tag::Subscript
            | Tag::Link { .. }
            | Tag::Image { .. }
    )
}

fn ends_block(tag: TagEnd) -> bool {
    !matches!(
        tag,
        TagEnd::Emphasis
            | TagEnd::Strong
            | TagEnd::Strikethrough
            | TagEnd::Superscript
            | TagEnd::Subscript
            | TagEnd::Link
            | TagEnd::Image
    )
}

fn escape_html(s: &str) -> String {
    s.replace('&', "&amp;").replace('<', "&lt;").replace('>', "&gt;").replace('"', "&quot;")
}

fn link_html(href: &str, label: &str) -> String {
    format!("<a href=\"{}\">{}</a>", escape_html(href), escape_html(label))
}

/// A role mention: `@Name` in the role's colour, which other clients show,
/// marked with the role's ID for Miscord.
fn role_html(id: &str, role: &RoleMention, typed: &str) -> String {
    let color = match &role.color {
        Some(c) if crate::servers::valid_color(c) => format!(" data-mx-color=\"{c}\""),
        _ => String::new(),
    };
    format!("<span data-miscord-role=\"{}\"{color}>{}</span>", escape_html(id), escape_html(typed))
}

/// A custom emoji, `:shortcode:` as its `alt`.
fn emote_html(alt: &str, url: &str) -> String {
    let alt = escape_html(alt);
    format!("<img data-mx-emoticon height=\"32\" src=\"{}\" alt=\"{alt}\" title=\"{alt}\" />", escape_html(url))
}

pub(crate) fn percent_decode(s: &str) -> String {
    let bytes = s.as_bytes();
    let mut out = Vec::with_capacity(bytes.len());
    let mut i = 0;
    while i < bytes.len() {
        if bytes[i] == b'%'
            && let Some(byte) = s.get(i + 1..i + 3).and_then(|h| u8::from_str_radix(h, 16).ok())
        {
            out.push(byte);
            i += 3;
            continue;
        }
        out.push(bytes[i]);
        i += 1;
    }
    String::from_utf8_lossy(&out).into_owned()
}

#[cfg(test)]
mod tests {
    use super::*;

    fn plain(text: &str) -> (TextMessageEventContent, Mentions) {
        compose(text, &Picked::new(), &Emotes::new(), &BTreeMap::new())
    }

    fn user(id: &str) -> OwnedUserId {
        OwnedUserId::try_from(id).unwrap()
    }

    fn html_of(content: TextMessageEventContent) -> String {
        content.formatted.expect("html").body
    }

    #[test]
    fn formulas_go_as_element_sends_them_and_prices_stay_text() {
        let (content, _) = plain("so $e^{i\\pi} + 1 = 0$, see");
        assert_eq!(content.body, "so $e^{i\\pi} + 1 = 0$, see");
        assert_eq!(
            html_of(content),
            r#"so <span data-mx-maths="e^{i\pi} + 1 = 0"><code>e^{i\pi} + 1 = 0</code></span>, see"#
        );
        let (content, _) = plain("$$\\frac{a<b}{2}$$");
        assert_eq!(
            html_of(content),
            r#"<div data-mx-maths="\frac{a&lt;b}{2}"><code>\frac{a&lt;b}{2}</code></div>"#
        );
        for prices in ["it's $5 or $6", "$5/$6 each", "a $ sign"] {
            assert!(plain(prices).0.formatted.is_none(), "{prices}");
        }
    }

    #[test]
    fn picked_mentions_become_links_names_and_m_mentions() {
        let picked = Picked::from([
            ("@Mira".to_owned(), "https://matrix.to/#/@mira:example.org".to_owned()),
            ("@Sam".to_owned(), "https://matrix.to/#/@sam:example.org".to_owned()),
            ("@Sam Smith".to_owned(), "https://matrix.to/#/@smith:example.org".to_owned()),
            ("#general".to_owned(), "https://matrix.to/#/!abc:x?via=x".to_owned()),
        ]);
        let (content, mentions) = compose("hey @Mira and @Sam Smith, see #general", &picked, &Emotes::new(), &BTreeMap::new());
        assert_eq!(content.body, "hey Mira and Sam Smith, see #general");
        assert_eq!(
            html_of(content),
            "hey <a href=\"https://matrix.to/#/@mira:example.org\">Mira</a> and \
             <a href=\"https://matrix.to/#/@smith:example.org\">Sam Smith</a>, see \
             <a href=\"https://matrix.to/#/!abc:x?via=x\">#general</a>"
        );
        assert_eq!(
            mentions.user_ids.iter().map(|u| u.as_str()).collect::<Vec<_>>(),
            ["@mira:example.org", "@smith:example.org"]
        );
    }

    #[test]
    fn picked_mentions_in_code_or_words_stay_as_typed() {
        let picked = Picked::from([("@Mira".to_owned(), "https://matrix.to/#/@mira:example.org".to_owned())]);
        let (content, mentions) = compose("`@Mira` and x@Mirage", &picked, &Emotes::new(), &BTreeMap::new());
        assert_eq!(content.body, "`@Mira` and x@Mirage");
        assert!(!html_of(content).contains("<a "));
        assert!(mentions.user_ids.is_empty());
        // Names with Markdown in them are found all the same.
        let picked = Picked::from([("@[Bot] Kai".to_owned(), "https://matrix.to/#/@kai:x".to_owned())]);
        let (content, _) = compose("ask @[Bot] Kai", &picked, &Emotes::new(), &BTreeMap::new());
        assert_eq!(content.body, "ask [Bot] Kai");
        assert_eq!(html_of(content), "ask <a href=\"https://matrix.to/#/@kai:x\">[Bot] Kai</a>");
    }

    #[test]
    fn links_written_out_count_as_mentions() {
        let (content, mentions) = plain(
            r"hey [Sam \[away\]](https://matrix.to/#/%40sam%3Ax), [Sam](https://matrix.to/#/@sam:x) and [docs](https://example.org)",
        );
        assert_eq!(content.body, "hey Sam [away], Sam and [docs](https://example.org)");
        assert_eq!(mentions.user_ids.len(), 1, "a person mentioned twice is listed once");
    }

    #[test]
    fn at_room_notifies_the_room() {
        let room = |text: &str| plain(text).1.room;
        assert!(room("@room standup in five"));
        assert!(room("ok (@room)"));
        assert!(!room("`@room` is how you ping everyone"));
        assert!(!room("mail me@roomservice.example"));
        assert!(!room("@roomba is vacuuming"));
        assert!(!room("#@room:example.org"));
    }

    #[test]
    fn plain_text_stays_plain() {
        let (content, mentions) = plain("a [b] c and [x](https://matrix.to/#/");
        assert_eq!(content.body, "a [b] c and [x](https://matrix.to/#/");
        assert!(mentions.user_ids.is_empty());
        assert!(plain("just text").0.formatted.is_none());
    }

    #[test]
    fn custom_emoji_go_into_the_html_body() {
        let emotes = Emotes::from([("blobcat".to_owned(), "mxc://x/cat".to_owned())]);
        let (content, _) = compose("hi :blobcat: <3 `:blobcat:` :nope: 10:30:00", &Picked::new(), &emotes, &BTreeMap::new());
        assert_eq!(content.body, "hi :blobcat: <3 `:blobcat:` :nope: 10:30:00");
        assert_eq!(
            html_of(content),
            "hi <img data-mx-emoticon height=\"32\" src=\"mxc://x/cat\" alt=\":blobcat:\" title=\":blobcat:\" /> \
             &lt;3 <code>:blobcat:</code> :nope: 10:30:00"
        );
        let (content, _) = compose("no emoji here", &Picked::new(), &emotes, &BTreeMap::new());
        assert!(content.formatted.is_none(), "unused emotes leave plain messages plain");
    }

    #[test]
    fn spoilers_are_hidden_in_the_body() {
        let picked = Picked::from([("@Mira".to_owned(), "https://matrix.to/#/@mira:x".to_owned())]);
        let (content, _) = compose("Alice ||lived happily|| in the movie, ||**the end** for @Mira||", &picked, &Emotes::new(), &BTreeMap::new());
        assert_eq!(content.body, "Alice [Spoiler] in the movie, [Spoiler]");
        assert_eq!(
            html_of(content),
            "Alice <span data-mx-spoiler>lived happily</span> in the movie, \
             <span data-mx-spoiler><strong>the end</strong> for <a href=\"https://matrix.to/#/@mira:x\">Mira</a></span>"
        );
    }

    #[test]
    fn pipes_that_are_not_spoilers_stay() {
        for text in ["a || b", "`||code||`", r"\|\|escaped\|\|", "||||", "||one\n\ntwo||"] {
            let (content, _) = plain(text);
            assert!(!content.body.contains(SPOILER_FALLBACK), "{text}: {}", content.body);
            let html = content.formatted.map(|f| f.body).unwrap_or_default();
            assert!(!html.contains("data-mx-spoiler"), "{text}: {html}");
        }
        assert!(html_of(plain("```\n||x||\n```").0).contains("||x||"));
    }

    #[test]
    fn double_underscores_underline() {
        assert_eq!(
            html_of(plain("__under__ and **bold** and _it_").0),
            "<u>under</u> and <strong>bold</strong> and <em>it</em>"
        );
    }

    #[test]
    fn markdown_as_ruma_makes_it() {
        for text in ["plain", "two\nlines", "# Head\n\ntext", "a *b* `c`", "| a | b |\n|---|---|\n| 1 | 2 |"] {
            let ours = plain(text).0.formatted.map(|f| f.body);
            let ruma = TextMessageEventContent::markdown(text).formatted.map(|f| f.body);
            assert_eq!(ours, ruma, "{text}");
        }
    }

    #[test]
    fn roles_mention_their_members() {
        let mods = RoleMention {
            color: Some("#3ba55d".into()),
            members: vec![user("@kai:x"), user("@mira:x")],
        };
        let draft = Draft {
            text: "hey @Moderators, and @Kai".into(),
            mentions: [
                ("@Moderators".to_owned(), format!("{ROLE}mods")),
                ("@Kai".to_owned(), format!("{MATRIX_TO}@kai:x")),
            ]
            .into(),
            roles: [("mods".to_owned(), mods)].into(),
            ..Draft::default()
        };
        let (content, mentions) = draft.content();
        assert_eq!(content.body, "hey @Moderators, and Kai");
        assert_eq!(
            content.formatted.unwrap().body,
            "hey <span data-miscord-role=\"mods\" data-mx-color=\"#3ba55d\">@Moderators</span>, and \
             <a href=\"https://matrix.to/#/@kai:x\">Kai</a>"
        );
        assert_eq!(mentions.user_ids.into_iter().collect::<Vec<_>>(), [user("@kai:x"), user("@mira:x")]);

        // A role we know nothing of stays as it was typed.
        let unknown = Draft { roles: Default::default(), ..draft };
        let (content, mentions) = unknown.content();
        assert!(content.body.starts_with("hey @Moderators,"));
        assert_eq!(mentions.user_ids.len(), 1);
    }

    #[test]
    fn commands() {
        let send = |text: &str| Draft::from(text).message().0;
        match send("/me waves *hello*") {
            MessageType::Emote(e) => {
                assert_eq!(e.body, "waves *hello*");
                assert_eq!(e.formatted.unwrap().body, "waves <em>hello</em>");
            }
            other => panic!("not an emote: {other:?}"),
        }
        let body = |text: &str| match send(text) {
            MessageType::Text(t) => (t.body, t.formatted.map(|f| f.body)),
            other => panic!("not text: {other:?}"),
        };
        assert_eq!(body("/shrug").0, r"¯\\\_(ツ)\_/¯");
        assert_eq!(body("/shrug").1.as_deref(), Some(r"¯\_(ツ)_/¯"), "shown with its arm");
        assert_eq!(body("/shrug oh well").1.as_deref(), Some(r"oh well ¯\_(ツ)_/¯"));
        assert_eq!(body("/tableflip").0, "(╯°□°)╯︵ ┻━┻");
        assert_eq!(body("/unflip calm").0, "calm ┬─┬ノ( º _ ºノ)");
        assert_eq!(body("/spoiler the end").0, SPOILER_FALLBACK);
        assert_eq!(body("//me is literal").0, "/me is literal");
        assert_eq!(body("/me").0, "/me", "nothing to do");
        assert_eq!(body("/unknown thing").0, "/unknown thing");
        assert_eq!(body("a /me b").0, "a /me b");
        // Captions take no commands.
        assert_eq!(Draft::from("/me waves").content().0.body, "/me waves");
    }

    #[test]
    fn effects_go_as_elements_message_types() {
        let send = |text: &str| Draft::from(text).message().0;
        let m = send("/confetti happy *birthday*");
        assert_eq!(m.msgtype(), "nic.custom.confetti");
        assert_eq!(m.body(), "happy *birthday*");
        assert_eq!(m.data()["formatted_body"], "happy <em>birthday</em>");
        // Alone, Element's emote, whose emoji sets it off.
        match send("/snowfall") {
            MessageType::Emote(e) => assert_eq!(e.body, "sends snowfall ❄"),
            other => panic!("not an emote: {other:?}"),
        }
    }

    #[test]
    fn silent_first_is_taken_off() {
        let draft = Draft::from("@silent /shrug ok");
        assert!(draft.is_silent());
        let (MessageType::Text(t), _) = draft.message() else { panic!("text") };
        assert!(t.body.starts_with("ok ¯"), "{}", t.body);
        assert!(!Draft::from("@silently here").is_silent());
        assert!(!Draft::from("hi @silent").is_silent());
        assert!(Draft { silent: true, ..Draft::from("hi") }.is_silent());
    }

    #[test]
    fn tts_sends_the_text_marked() {
        assert!(Draft::from("/tts hello *there*").is_tts());
        assert!(Draft::from("@silent /tts hello").is_tts());
        assert!(!Draft::from("/tts").is_tts());
        assert!(!Draft::from("/tts   ").is_tts());
        assert!(!Draft::from("/ttsx hello").is_tts());
        assert!(!Draft::from("say /tts hello").is_tts());
        assert!(is_ours("tts"));
        let m = Draft::from("/tts hello *there*").message().0;
        assert_eq!(m.msgtype(), "m.text");
        assert_eq!(m.body(), "hello *there*");
    }
}

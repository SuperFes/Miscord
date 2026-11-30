//! Turns what the composer sends into message content.
//!
//! The composer writes Markdown, with mentions as `matrix.to` links:
//! `[Mira](https://matrix.to/#/@mira:example.org)` for a person and
//! `[#general](https://matrix.to/#/!room:example.org)` for a channel. The
//! HTML body keeps them as links, which other clients show as pills; the
//! plain body gets just the link text, and mentioned people go into
//! `m.mentions` so their clients notify them.
//!
//! On top of Markdown, as on Discord: `||text||` is a spoiler, and
//! `__text__` is underlined rather than bold. A spoiler's text stays out of
//! the plain body, which notifications show.

use matrix_sdk::ruma::events::Mentions;
use matrix_sdk::ruma::events::room::message::{FormattedBody, TextMessageEventContent};
use matrix_sdk::ruma::{OwnedUserId, UserId};
use pulldown_cmark::{CowStr, Event, Options, Parser, Tag, TagEnd};

use crate::emotes::{Emotes, emotes_to_html};

const MATRIX_TO: &str = "https://matrix.to/#/";

/// Message content for `markdown`, plus who it mentions. `:shortcode:`s
/// found in `emotes` become custom emoji in the HTML body.
pub fn compose(markdown: &str, emotes: &Emotes) -> (TextMessageEventContent, Mentions) {
    let (html, spoilers) = markdown_html(markdown);
    let (body, users) = strip_links(&hide_spoilers(markdown, &spoilers));
    let mut content = TextMessageEventContent::plain(body);
    content.formatted = html.map(FormattedBody::html);
    if !emotes.is_empty() {
        let html = match &content.formatted {
            Some(f) => f.body.clone(),
            None => escape_html(markdown).replace('\n', "<br />"),
        };
        let with_emotes = emotes_to_html(&html, emotes);
        if with_emotes != html {
            content.formatted = Some(FormattedBody::html(with_emotes));
        }
    }
    let mut mentions = Mentions::with_user_ids(users);
    mentions.room = mentions_room(markdown);
    (content, mentions)
}

/// Whether `@room` is in the text as a word, outside code: it notifies
/// everyone in the room (where the sender's power level allows).
fn mentions_room(markdown: &str) -> bool {
    markdown.split('`').step_by(2).any(|outside| {
        outside.match_indices("@room").any(|(i, _)| {
            let before = outside[..i].chars().next_back();
            let after = outside[i + 5..].chars().next();
            !before.is_some_and(|c| c.is_alphanumeric() || c == '_')
                && !after.is_some_and(|c| c.is_alphanumeric() || c == '_' || c == ':')
        })
    })
}

/// What a spoiler is in the plain body (the spec's fallback, without the
/// link to its text).
const SPOILER_FALLBACK: &str = "[Spoiler]";

/// The HTML body for `text`, when it has any formatting, and where its
/// spoilers are in `text` (each from its opening `||` to past its closing
/// one). Otherwise as ruma's own `TextMessageEventContent::markdown`: line
/// breaks are kept, and text that's all on its own isn't wrapped in a
/// paragraph.
fn markdown_html(text: &str) -> (Option<String>, Vec<std::ops::Range<usize>>) {
    const OPTIONS: Options = Options::ENABLE_TABLES.union(Options::ENABLE_STRIKETHROUGH);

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
            event => event,
        };
        parsed.push((event, range));
    }
    let (events, spoilers) = spoil(text, parsed);

    let inline = matches!(events.first(), Some(Event::Start(Tag::Paragraph)))
        && matches!(events.last(), Some(Event::End(TagEnd::Paragraph)))
        && !events[1..events.len() - 1].iter().any(|e| matches!(e, Event::Start(tag) if is_block(tag)));
    if inline && !has_markdown(text, &events[1..]) {
        return (None, spoilers);
    }
    let events = if inline { &events[1..events.len() - 1] } else { &events[..] };
    let mut html = String::new();
    pulldown_cmark::html::push_html(&mut html, events.iter().cloned());
    (Some(html), spoilers)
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

/// Turns `||text||` in `events` into spoilers. Pairs of `||` are matched
/// within a paragraph (or heading, or table cell), only in text written as
/// it is (not escaped, nor in code). Returns the events and where each
/// spoiler is in `text`.
fn spoil<'a>(
    text: &str,
    events: Vec<(Event<'a>, std::ops::Range<usize>)>,
) -> (Vec<Event<'a>>, Vec<std::ops::Range<usize>>) {
    // Where literal text is, a block at a time.
    let mut blocks: Vec<Vec<std::ops::Range<usize>>> = vec![Vec::new()];
    let mut in_code = false;
    for (event, range) in &events {
        match event {
            Event::Start(Tag::CodeBlock(_)) => in_code = true,
            Event::End(TagEnd::CodeBlock) => in_code = false,
            Event::Text(s) if !in_code && text.get(range.clone()) == Some(s.as_ref()) => {
                blocks.last_mut().expect("a block").push(range.clone());
            }
            Event::Start(tag) if is_block(tag) => blocks.push(Vec::new()),
            Event::End(tag) if ends_block(*tag) => blocks.push(Vec::new()),
            _ => {}
        }
    }
    let mut spoilers = Vec::new();
    for literal in blocks {
        let is_literal = |i: usize| literal.iter().any(|r| r.contains(&i));
        let mut markers = Vec::new();
        let mut i = literal.first().map_or(0, |r| r.start);
        let end = literal.last().map_or(0, |r| r.end);
        while i + 1 < end {
            if text.as_bytes()[i] == b'|' && text.as_bytes()[i + 1] == b'|' && is_literal(i) && is_literal(i + 1) {
                markers.push(i);
                i += 2;
            } else {
                i += 1;
            }
        }
        for [open, close] in markers.as_chunks::<2>().0 {
            if *close > open + 2 {
                spoilers.push(*open..close + 2);
            }
        }
    }
    if spoilers.is_empty() {
        return (events.into_iter().map(|(e, _)| e).collect(), spoilers);
    }

    let mut out = Vec::with_capacity(events.len() + spoilers.len() * 2);
    for (event, range) in events {
        let Event::Text(s) = &event else {
            out.push(event);
            continue;
        };
        let cuts: Vec<_> = spoilers
            .iter()
            .flat_map(|r| [(r.start, true), (r.end - 2, false)])
            .filter(|&(at, _)| range.contains(&at) || range.contains(&(at + 1)))
            .collect();
        if cuts.is_empty() || text.get(range.clone()) != Some(s.as_ref()) {
            out.push(event);
            continue;
        }
        let mut from = range.start;
        for (at, open) in cuts {
            if at >= from {
                if at > from {
                    out.push(Event::Text(CowStr::from(text[from..at].to_owned())));
                }
                let tag = if open { "<span data-mx-spoiler>" } else { "</span>" };
                out.push(Event::InlineHtml(tag.into()));
            }
            from = (at + 2).min(range.end).max(from);
        }
        if from < range.end {
            out.push(Event::Text(CowStr::from(text[from..range.end].to_owned())));
        }
    }
    (out, spoilers)
}

/// `text` with each of `spoilers` (ranges in it) replaced by the fallback.
fn hide_spoilers(text: &str, spoilers: &[std::ops::Range<usize>]) -> String {
    let mut out = String::with_capacity(text.len());
    let mut from = 0;
    for spoiler in spoilers {
        out.push_str(&text[from..spoiler.start]);
        out.push_str(SPOILER_FALLBACK);
        from = spoiler.end;
    }
    out.push_str(&text[from..]);
    out
}

fn escape_html(s: &str) -> String {
    s.replace('&', "&amp;").replace('<', "&lt;").replace('>', "&gt;")
}

/// The plain body, with `matrix.to` links replaced by their text, and the
/// users those links point at.
fn strip_links(markdown: &str) -> (String, Vec<OwnedUserId>) {
    let mut body = String::with_capacity(markdown.len());
    let mut users = Vec::new();
    let mut rest = markdown;
    while let Some(start) = rest.find('[') {
        body.push_str(&rest[..start]);
        match parse_link(&rest[start..]) {
            Some((text, target, len)) => {
                body.push_str(&text);
                if let Ok(user) = UserId::parse(target.as_str())
                    && !users.contains(&user)
                {
                    users.push(user);
                }
                rest = &rest[start + len..];
            }
            None => {
                body.push('[');
                rest = &rest[start + 1..];
            }
        }
    }
    body.push_str(rest);
    (body, users)
}

/// Parses `[text](https://matrix.to/#/target)` at the start of `s`: the
/// unescaped text, the decoded target without its query, and the length.
fn parse_link(s: &str) -> Option<(String, String, usize)> {
    let mut text = String::new();
    let mut chars = s.char_indices().skip(1);
    let close = loop {
        let (i, c) = chars.next()?;
        match c {
            '\\' => text.push(chars.next()?.1),
            ']' => break i,
            '\n' => return None,
            c => text.push(c),
        }
    };
    let after = s[close + 1..].strip_prefix('(')?.strip_prefix(MATRIX_TO)?;
    let end = after.find(')')?;
    let target = after[..end].split('?').next().unwrap_or_default();
    let len = close + 2 + MATRIX_TO.len() + end + 1;
    Some((text, percent_decode(target), len))
}

fn percent_decode(s: &str) -> String {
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

    #[test]
    fn mentions_become_names_and_m_mentions() {
        let (content, mentions) = compose(
            "hey [Mira](https://matrix.to/#/@mira:example.org), see [#general](https://matrix.to/#/!abc:x?via=x)",
            &Emotes::new(),
        );
        assert_eq!(content.body, "hey Mira, see #general");
        let html = content.formatted.expect("html").body;
        assert!(
            html.contains(r#"<a href="https://matrix.to/#/@mira:example.org">Mira</a>"#),
            "{html}"
        );
        assert_eq!(
            mentions.user_ids.iter().map(|u| u.as_str()).collect::<Vec<_>>(),
            ["@mira:example.org"]
        );
    }

    #[test]
    fn at_room_notifies_the_room() {
        let room = |text: &str| compose(text, &Emotes::new()).1.room;
        assert!(room("@room standup in five"));
        assert!(room("ok (@room)"));
        assert!(!room("`@room` is how you ping everyone"));
        assert!(!room("mail me@roomservice.example"));
        assert!(!room("@roomba is vacuuming"));
        assert!(!room("#@room:example.org"));
    }

    #[test]
    fn escaped_and_encoded_links() {
        let (body, users) = strip_links(
            r"[Sam \[away\]](https://matrix.to/#/%40sam%3Ax) and [Sam \[away\]](https://matrix.to/#/@sam:x)",
        );
        assert_eq!(body, "Sam [away] and Sam [away]");
        assert_eq!(users.len(), 1, "a person mentioned twice is listed once");
    }

    #[test]
    fn plain_text_and_other_links_are_left_alone() {
        let (content, mentions) = compose("a [b] c [docs](https://example.org) and [x](https://matrix.to/#/", &Emotes::new());
        assert_eq!(
            content.body,
            "a [b] c [docs](https://example.org) and [x](https://matrix.to/#/"
        );
        assert!(mentions.user_ids.is_empty());
        let (content, _) = compose("just text", &Emotes::new());
        assert!(content.formatted.is_none());
    }

    #[test]
    fn spoilers_are_hidden_in_the_body() {
        let (content, _) = compose("Alice ||lived happily|| in the movie, ||**the end**||", &Emotes::new());
        assert_eq!(content.body, "Alice [Spoiler] in the movie, [Spoiler]");
        assert_eq!(
            content.formatted.expect("html").body,
            "Alice <span data-mx-spoiler>lived happily</span> in the movie, \
             <span data-mx-spoiler><strong>the end</strong></span>"
        );
    }

    #[test]
    fn pipes_that_are_not_spoilers_stay() {
        for text in ["a || b", "`||code||`", r"\|\|escaped\|\|", "||||", "||one\n\ntwo||"] {
            let (content, _) = compose(text, &Emotes::new());
            assert!(!content.body.contains(SPOILER_FALLBACK), "{text}: {}", content.body);
            let html = content.formatted.map(|f| f.body).unwrap_or_default();
            assert!(!html.contains("data-mx-spoiler"), "{text}: {html}");
        }
        let (content, _) = compose("```\n||x||\n```", &Emotes::new());
        assert!(content.formatted.expect("html").body.contains("||x||"));
    }

    #[test]
    fn double_underscores_underline() {
        let (content, _) = compose("__under__ and **bold** and _it_", &Emotes::new());
        assert_eq!(
            content.formatted.expect("html").body,
            "<u>under</u> and <strong>bold</strong> and <em>it</em>"
        );
    }

    #[test]
    fn markdown_as_ruma_makes_it() {
        for text in ["plain", "two\nlines", "# Head\n\ntext", "a *b* `c`", "| a | b |\n|---|---|\n| 1 | 2 |"] {
            let ours = compose(text, &Emotes::new()).0.formatted.map(|f| f.body);
            let ruma = TextMessageEventContent::markdown(text).formatted.map(|f| f.body);
            assert_eq!(ours, ruma, "{text}");
        }
    }

    #[test]
    fn custom_emoji_go_into_the_html_body() {
        let emotes = Emotes::from([("blobcat".to_owned(), "mxc://x/cat".to_owned())]);
        let (content, _) = compose("hi :blobcat: <3", &emotes);
        assert_eq!(content.body, "hi :blobcat: <3");
        let html = content.formatted.expect("html").body;
        assert!(html.starts_with("hi <img data-mx-emoticon"), "{html}");
        assert!(html.ends_with(" &lt;3"), "{html}");
        let (content, _) = compose("no emoji here", &emotes);
        assert!(content.formatted.is_none(), "unused emotes leave plain messages plain");
    }
}

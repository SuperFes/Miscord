//! Turns what the composer sends into message content.
//!
//! The composer writes Markdown, with mentions as `matrix.to` links:
//! `[Mira](https://matrix.to/#/@mira:example.org)` for a person and
//! `[#general](https://matrix.to/#/!room:example.org)` for a channel. The
//! HTML body keeps them as links, which other clients show as pills; the
//! plain body gets just the link text, and mentioned people go into
//! `m.mentions` so their clients notify them.

use matrix_sdk::ruma::events::Mentions;
use matrix_sdk::ruma::events::room::message::{FormattedBody, TextMessageEventContent};
use matrix_sdk::ruma::{OwnedUserId, UserId};

use crate::emotes::{Emotes, emotes_to_html};

const MATRIX_TO: &str = "https://matrix.to/#/";

/// Message content for `markdown`, plus who it mentions. `:shortcode:`s
/// found in `emotes` become custom emoji in the HTML body.
pub fn compose(markdown: &str, emotes: &Emotes) -> (TextMessageEventContent, Mentions) {
    let (body, users) = strip_links(markdown);
    let mut content = TextMessageEventContent::markdown(markdown);
    content.body = body;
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

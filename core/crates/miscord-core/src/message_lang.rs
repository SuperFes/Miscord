//! The language a message is in, worked out on our device as it's sent and
//! carried in its content as `com.miscord.lang` (a BCP 47 tag, `en`, `pt`,
//! `zh`), inside the encryption in encrypted rooms. Readers then know
//! whether it's in theirs without guessing at it themselves, so Translate
//! is offered only when it isn't. Left off when the text is too short or
//! mixed to say: "lol", a link, an emoji. The spec has no field for this
//! yet; other apps ignore it.

use serde_json::Value;

/// The field in a message's content.
pub const FIELD: &str = "com.miscord.lang";

/// Fewer letters than this and the guess is a coin toss.
const LETTERS_MIN: usize = 12;
/// The longest tag believed: `zh-Hant-TW` and the like, with room to spare.
const TAG_MAX: usize = 35;

/// The language `text` (a message as typed, Markdown and all) is in, if it
/// can be told with confidence. Short chat lines often can't (a Russian one
/// may read as Ukrainian): they go without, rather than with a wrong tag.
pub fn detect(text: &str) -> Option<&'static str> {
    let words = prose(text);
    if words.chars().filter(|c| c.is_alphabetic()).count() < LETTERS_MIN {
        return None;
    }
    let info = whatlang::detect(&words)?;
    info.is_reliable().then(|| tag(info.lang()))
}

/// The tag `content` (a message's) carries, if it's a believable one.
pub fn of(content: &Value) -> Option<String> {
    let tag = content.get(FIELD)?.as_str()?.trim();
    let well_formed = !tag.is_empty()
        && tag.len() <= TAG_MAX
        && tag
            .split('-')
            .all(|part| (1..=8).contains(&part.len()) && part.chars().all(|c| c.is_ascii_alphanumeric()))
        && tag
            .split('-')
            .next()
            .is_some_and(|lang| lang.chars().all(|c| c.is_ascii_alphabetic()));
    well_formed.then(|| tag.to_owned())
}

/// The words of `text`, without what isn't in any language: code, links,
/// mentions, `:shortcodes:` and Markdown's marks.
fn prose(text: &str) -> String {
    let mut out = String::with_capacity(text.len());
    let mut in_block = false;
    for line in text.lines() {
        if line.trim_start().starts_with("```") {
            in_block = !in_block;
            continue;
        }
        if in_block {
            continue;
        }
        // Inline code: every other piece between backticks.
        for (i, piece) in line.split('`').enumerate() {
            if i % 2 == 1 {
                continue;
            }
            for word in piece.split_whitespace() {
                let link = word.contains("://") || word.starts_with("www.");
                let mention = word.starts_with('@') || word.starts_with('#') || word.starts_with("<@");
                let shortcode = word.len() > 2 && word.starts_with(':') && word.ends_with(':');
                if link || mention || shortcode {
                    continue;
                }
                let word = word.trim_matches(|c: char| matches!(c, '*' | '_' | '~' | '|' | '>' | '[' | ']'));
                if !word.is_empty() {
                    out.push_str(word);
                    out.push(' ');
                }
            }
        }
        out.push('\n');
    }
    out
}

/// BCP 47's tag for a language: its two-letter code where it has one.
fn tag(lang: whatlang::Lang) -> &'static str {
    use whatlang::Lang::*;
    match lang {
        Epo => "eo",
        Eng => "en",
        Rus => "ru",
        Cmn => "zh",
        Spa => "es",
        Por => "pt",
        Ita => "it",
        Ben => "bn",
        Fra => "fr",
        Deu => "de",
        Ukr => "uk",
        Kat => "ka",
        Ara => "ar",
        Hin => "hi",
        Jpn => "ja",
        Heb => "he",
        Yid => "yi",
        Pol => "pl",
        Amh => "am",
        Jav => "jv",
        Kor => "ko",
        Nob => "nb",
        Dan => "da",
        Swe => "sv",
        Fin => "fi",
        Tur => "tr",
        Nld => "nl",
        Hun => "hu",
        Ces => "cs",
        Ell => "el",
        Bul => "bg",
        Bel => "be",
        Mar => "mr",
        Kan => "kn",
        Ron => "ro",
        Slv => "sl",
        Hrv => "hr",
        Srp => "sr",
        Mkd => "mk",
        Lit => "lt",
        Lav => "lv",
        Est => "et",
        Tam => "ta",
        Vie => "vi",
        Urd => "ur",
        Tha => "th",
        Guj => "gu",
        Uzb => "uz",
        Pan => "pa",
        Aze => "az",
        Ind => "id",
        Tel => "te",
        Pes => "fa",
        Mal => "ml",
        Ori => "or",
        Mya => "my",
        Nep => "ne",
        Sin => "si",
        Khm => "km",
        Tuk => "tk",
        Aka => "ak",
        Zul => "zu",
        Sna => "sn",
        Afr => "af",
        Lat => "la",
        Slk => "sk",
        Cat => "ca",
        Tgl => "tl",
        Hye => "hy",
        Cym => "cy",
    }
}

#[cfg(test)]
mod tests {
    use serde_json::json;

    use super::*;

    #[test]
    fn a_sentence_says_what_it_is() {
        assert_eq!(detect("I'll be home late tonight, don't wait up for me"), Some("en"));
        assert_eq!(
            detect("¿Alguien sabe a qué hora empieza la reunión de mañana?"),
            Some("es")
        );
        assert_eq!(
            detect("Ich weiß nicht, ob ich morgen Zeit habe, aber ich versuche es"),
            Some("de")
        );
        assert_eq!(
            detect("Мы сегодня вечером идём в кино, ты пойдёшь с нами или останешься дома?"),
            Some("ru")
        );
        assert_eq!(
            detect("明日の会議は何時から始まりますか？誰か知っていますか"),
            Some("ja")
        );
    }

    #[test]
    fn too_little_to_say_goes_without() {
        assert_eq!(detect("lol"), None);
        assert_eq!(detect("ok 👍"), None);
        assert_eq!(detect("https://example.org/some/long/path/to/a/page"), None);
        assert_eq!(detect(":party_parrot: :party_parrot: :party_parrot:"), None);
        assert_eq!(detect("```\nfn main() { println!(\"hello there\"); }\n```"), None);
    }

    #[test]
    fn code_and_links_dont_sway_it() {
        let text = "Pouvez-vous regarder `fn handle_request(&self)` et https://example.org/the/english/docs \
                    avant la réunion de demain matin ?";
        assert_eq!(detect(text), Some("fr"));
    }

    #[test]
    fn what_a_message_carries_is_read_carefully() {
        assert_eq!(of(&json!({ FIELD: "en" })), Some("en".into()));
        assert_eq!(of(&json!({ FIELD: "zh-Hant-TW" })), Some("zh-Hant-TW".into()));
        assert_eq!(of(&json!({ FIELD: "" })), None);
        assert_eq!(of(&json!({ FIELD: 5 })), None);
        assert_eq!(of(&json!({ FIELD: "en us" })), None);
        assert_eq!(of(&json!({ FIELD: "x".repeat(50) })), None);
        assert_eq!(of(&json!({ FIELD: "123" })), None);
        assert_eq!(of(&json!({ "body": "hi" })), None);
    }
}

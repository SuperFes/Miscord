//! Buttons, menus and forms in bots' messages, as Discord's components:
//! [MSC4139]'s prompts (`org.matrix.msc4139.prompts`, read as `m.prompts`
//! too), a button for each `preset` and a text box for each `input`,
//! with what Discord has besides under `com.miscord.*` on the same
//! prompts: a button's style or link, a menu to pick from, a form. Picking
//! one answers as MSC4139 says, a reply in the message's thread naming the
//! prompt, its text the label or what was typed, so a bot that reads
//! commands follows it too. See docs/matrix-fields.md.
//!
//! [MSC4139]: https://github.com/matrix-org/matrix-spec-proposals/pull/4139

use matrix_sdk::Room;
use matrix_sdk::ruma::EventId;
use serde_json::{Value, json};

use crate::session::{Error, Result};

pub const PROMPTS: &str = "org.matrix.msc4139.prompts";
const PROMPTS_STABLE: &str = "m.prompts";
pub const USED: &str = "org.matrix.msc4139.used_prompt";
const USED_STABLE: &str = "m.used_prompt";

/// Miscord's additions, on a prompt.
const STYLE: &str = "com.miscord.style";
const URL: &str = "com.miscord.url";
const SELECT: &str = "com.miscord.select";
const FORM: &str = "com.miscord.form";
const PLACEHOLDER: &str = "com.miscord.placeholder";
/// What's picked from a menu, or filled in a form, in an answer's `used_prompt`.
const VALUES: &str = "com.miscord.values";
const FIELDS: &str = "com.miscord.fields";

/// A message's prompts.
#[derive(Debug, Clone, PartialEq, Eq, serde::Serialize)]
pub struct Prompts {
    /// What to show in the message's place, where prompts are understood:
    /// the `intro`'s text, plain and as HTML.
    pub intro: Option<String>,
    pub intro_html: Option<String>,
    /// Who may answer; everyone who sees it when `None`, nobody when empty.
    pub scope: Option<Vec<String>>,
    /// Whether we're in the scope, to answer; set by [Prompts::for_user].
    pub can_answer: bool,
    pub prompts: Vec<Prompt>,
}

impl Prompts {
    /// These, as `me` sees them: whether we may answer.
    pub fn for_user(mut self, me: &str) -> Self {
        self.can_answer = self.scope.as_ref().is_none_or(|scope| scope.iter().any(|u| u == me));
        self
    }
}

#[derive(Debug, Clone, PartialEq, Eq, serde::Serialize)]
pub struct Prompt {
    /// The bot's own name for it, sent back when it's picked.
    pub id: String,
    pub label: String,
    pub kind: PromptKind,
}

#[derive(Debug, Clone, PartialEq, Eq, serde::Serialize)]
pub enum PromptKind {
    /// MSC4139's `preset`. With a link it opens that instead of answering.
    Button { style: ButtonStyle, url: Option<String> },
    /// MSC4139's `input`: a line of text, checked by `validator` (a regex
    /// the whole of it has to match) before it's sent.
    Input {
        validator: Option<String>,
        placeholder: Option<String>,
    },
    /// A menu to pick from: between `min` and `max` of its options.
    Select {
        options: Vec<SelectOption>,
        min: u32,
        max: u32,
        placeholder: Option<String>,
    },
    /// A button that opens a form, as Discord's modals.
    Form { title: String, fields: Vec<FormField> },
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, serde::Serialize)]
pub enum ButtonStyle {
    Primary,
    Secondary,
    Success,
    Danger,
}

#[derive(Debug, Clone, PartialEq, Eq, serde::Serialize)]
pub struct SelectOption {
    pub id: String,
    pub label: String,
    pub description: Option<String>,
}

#[derive(Debug, Clone, PartialEq, Eq, serde::Serialize)]
pub struct FormField {
    pub id: String,
    pub label: String,
    /// Several lines, rather than one.
    pub paragraph: bool,
    pub required: bool,
    pub placeholder: Option<String>,
    pub validator: Option<String>,
}

/// What was picked or written, to answer a prompt with.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Answer {
    /// A button.
    Pressed,
    /// An input's text.
    Typed(String),
    /// A menu's options, by id.
    Picked(Vec<String>),
    /// A form's fields, by id, in its order.
    Filled(Vec<(String, String)>),
}

/// The plain text of an extensible event's `m.text`, and its HTML if it
/// has any; a string is taken as the text too.
fn text_of(value: &Value) -> (Option<String>, Option<String>) {
    if let Some(s) = value.as_str() {
        return (Some(s.to_owned()), None);
    }
    let Some(texts) = value["m.text"].as_array() else {
        return (value["body"].as_str().map(str::to_owned), None);
    };
    let mime = |t: &Value| t["mimetype"].as_str().unwrap_or("text/plain").to_owned();
    let plain = texts.iter().find(|t| mime(t) == "text/plain").or(texts.first());
    let html = texts.iter().find(|t| mime(t) == "text/html");
    (
        plain.and_then(|t| t["body"].as_str()).map(str::to_owned),
        html.and_then(|t| t["body"].as_str()).map(str::to_owned),
    )
}

fn string(value: &Value) -> Option<String> {
    value.as_str().filter(|s| !s.is_empty()).map(str::to_owned)
}

fn prompt_of(p: &Value) -> Option<Prompt> {
    let id = string(&p["id"])?;
    let label = text_of(&p["label"]).0.unwrap_or_else(|| id.clone());
    let kind = match p["type"].as_str()? {
        "preset" => PromptKind::Button {
            style: match p[STYLE].as_str() {
                Some("primary") => ButtonStyle::Primary,
                Some("success") => ButtonStyle::Success,
                Some("danger") => ButtonStyle::Danger,
                _ => ButtonStyle::Secondary,
            },
            // Only web links: nothing to run, nothing local.
            url: string(&p[URL]).filter(|u| u.starts_with("https://") || u.starts_with("http://")),
        },
        "input" => PromptKind::Input {
            validator: string(&p["validator"]),
            placeholder: string(&p[PLACEHOLDER]),
        },
        SELECT => {
            let options: Vec<SelectOption> = p["options"]
                .as_array()?
                .iter()
                .filter_map(|o| {
                    let id = string(&o["id"])?;
                    Some(SelectOption {
                        label: text_of(&o["label"]).0.unwrap_or_else(|| id.clone()),
                        id,
                        description: string(&o["description"]),
                    })
                })
                .take(25)
                .collect();
            if options.is_empty() {
                return None;
            }
            let count = options.len() as u32;
            let min = p["min"].as_u64().map_or(1, |m| m as u32).min(count);
            let max = p["max"].as_u64().map_or(1, |m| m as u32).clamp(min.max(1), count);
            PromptKind::Select {
                options,
                min,
                max,
                placeholder: string(&p[PLACEHOLDER]),
            }
        }
        FORM => {
            let fields: Vec<FormField> = p["fields"]
                .as_array()?
                .iter()
                .filter_map(|f| {
                    let id = string(&f["id"])?;
                    Some(FormField {
                        label: text_of(&f["label"]).0.unwrap_or_else(|| id.clone()),
                        id,
                        paragraph: f["style"].as_str() == Some("paragraph"),
                        required: f["required"].as_bool().unwrap_or(true),
                        placeholder: string(&f["placeholder"]),
                        validator: string(&f["validator"]),
                    })
                })
                .take(5)
                .collect();
            if fields.is_empty() {
                return None;
            }
            PromptKind::Form {
                title: text_of(&p["title"]).0.unwrap_or_else(|| label.clone()),
                fields,
            }
        }
        _ => return None,
    };
    Some(Prompt { id, label, kind })
}

/// A message's prompts, from its content; none without any it can show.
pub fn of(content: &Value) -> Option<Prompts> {
    let block = [&content[PROMPTS], &content[PROMPTS_STABLE]]
        .into_iter()
        .find(|b| b.is_object())?;
    let prompts: Vec<Prompt> = block["prompts"]
        .as_array()?
        .iter()
        .filter_map(prompt_of)
        .take(25)
        .collect();
    if prompts.is_empty() {
        return None;
    }
    let (intro, intro_html) = text_of(&block["intro"]["content"]);
    let scope = block["scope"]
        .as_array()
        .map(|users| users.iter().filter_map(|u| u.as_str().map(str::to_owned)).collect());
    Some(Prompts {
        intro,
        intro_html,
        scope,
        can_answer: true,
        prompts,
    })
}

/// Whether `content` answers a prompt, and which: the `used_prompt`'s id.
pub fn answered(content: &Value) -> Option<String> {
    [&content[USED], &content[USED_STABLE]]
        .into_iter()
        .find_map(|u| string(&u["id"]))
}

/// The answer's content: a reply in the prompt's thread (its own, or the
/// one it's in), naming the prompt, its text the fallback a person or a
/// command-reading bot can follow.
pub fn answer_content(prompt_event: &str, thread_root: &str, prompt: &Prompt, answer: &Answer) -> Value {
    let mut used = json!({ "id": prompt.id });
    let body = match (answer, &prompt.kind) {
        (Answer::Typed(text), _) => text.clone(),
        (Answer::Picked(ids), PromptKind::Select { options, .. }) => {
            used[VALUES] = json!(ids);
            let labels: Vec<&str> = ids
                .iter()
                .filter_map(|id| options.iter().find(|o| &o.id == id))
                .map(|o| o.label.as_str())
                .collect();
            format!("{}: {}", prompt.label, labels.join(", "))
        }
        (Answer::Filled(fields), PromptKind::Form { fields: asked, .. }) => {
            used[FIELDS] = Value::Object(fields.iter().map(|(k, v)| (k.clone(), json!(v))).collect());
            let lines: Vec<String> = fields
                .iter()
                .map(|(id, value)| {
                    let label = asked
                        .iter()
                        .find(|f| &f.id == id)
                        .map_or(id.as_str(), |f| f.label.as_str());
                    format!("{label}: {value}")
                })
                .collect();
            format!("{}\n{}", prompt.label, lines.join("\n"))
        }
        _ => prompt.label.clone(),
    };
    json!({
        "msgtype": "m.text",
        "body": body,
        "m.text": [{ "body": body }],
        USED: used,
        "m.relates_to": {
            "rel_type": "m.thread",
            "event_id": thread_root,
            "is_falling_back": prompt_event == thread_root,
            "m.in_reply_to": { "event_id": prompt_event },
        },
    })
}

/// Whether `answer` fits `prompt`: an option it has, a form's required
/// fields filled, text its validator takes.
pub fn check(prompt: &Prompt, answer: &Answer) -> Result<()> {
    let matches = |validator: &Option<String>, text: &str| -> Result<()> {
        let Some(pattern) = validator else { return Ok(()) };
        // The whole of it, as an HTML pattern attribute checks.
        match regex::Regex::new(&format!("^(?:{pattern})$")) {
            Ok(re) if re.is_match(text) => Ok(()),
            Ok(_) => Err(Error::Invalid("That isn't what the bot asked for.".into())),
            // The bot's mistake: let the bot decide.
            Err(_) => Ok(()),
        }
    };
    match (&prompt.kind, answer) {
        (PromptKind::Button { url: None, .. }, Answer::Pressed) => Ok(()),
        (PromptKind::Input { validator, .. }, Answer::Typed(text)) => matches(validator, text),
        (PromptKind::Select { options, min, max, .. }, Answer::Picked(ids)) => {
            let known = ids.iter().all(|id| options.iter().any(|o| &o.id == id));
            let count = ids.len() as u32;
            if known && count >= *min && count <= *max {
                Ok(())
            } else {
                Err(Error::Invalid("Pick from the menu's options.".into()))
            }
        }
        (PromptKind::Form { fields, .. }, Answer::Filled(filled)) => {
            for field in fields {
                let value = filled
                    .iter()
                    .find(|(id, _)| id == &field.id)
                    .map_or("", |(_, v)| v.as_str());
                if field.required && value.trim().is_empty() {
                    return Err(Error::Invalid(format!("{} is needed.", field.label)));
                }
                if !value.is_empty() {
                    matches(&field.validator, value)?;
                }
            }
            Ok(())
        }
        _ => Err(Error::Invalid("That isn't how this prompt is answered.".into())),
    }
}

/// Answers `prompt_id` of the message `event_id` in `room` with `answer`.
pub async fn answer(room: &Room, event_id: &EventId, prompt_id: &str, answer: Answer) -> Result<()> {
    let event = room.load_or_fetch_event(event_id, None).await?;
    let json: Value = event.raw().deserialize_as()?;
    let content = match &json["content"]["m.new_content"] {
        new if new.is_object() => new,
        _ => &json["content"],
    };
    let prompts = of(content).ok_or_else(|| Error::Invalid("That message has nothing to answer.".into()))?;
    let me = room.client().user_id().map(|u| u.to_string()).unwrap_or_default();
    if prompts.scope.as_ref().is_some_and(|scope| !scope.contains(&me)) {
        return Err(Error::Invalid("That's for someone else to answer.".into()));
    }
    let prompt = prompts
        .prompts
        .iter()
        .find(|p| p.id == prompt_id)
        .ok_or_else(|| Error::Invalid("That isn't one of its prompts any more.".into()))?;
    check(prompt, &answer)?;
    let relates = &json["content"]["m.relates_to"];
    let root = match relates["rel_type"].as_str() {
        Some("m.thread") => relates["event_id"].as_str().unwrap_or(event_id.as_str()),
        _ => event_id.as_str(),
    };
    room.send_raw(
        "m.room.message",
        answer_content(event_id.as_str(), root, prompt, &answer),
    )
    .await?;
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    fn dice() -> Value {
        json!({
            "msgtype": "m.text",
            "body": "Say !roll 2d6",
            PROMPTS: {
                "intro": { "type": "m.message", "content": { "m.text": [
                    { "body": "<b>What</b> shall we roll?", "mimetype": "text/html" },
                    { "body": "What shall we roll?" }
                ]}},
                "scope": ["@alice:x"],
                "prompts": [
                    { "type": "preset", "id": "1d6", "label": { "m.text": [{ "body": "One die" }] }, STYLE: "primary" },
                    { "type": "preset", "id": "docs", "label": "Help", URL: "https://example.org/help" },
                    { "type": "preset", "id": "bad", "label": "Run", URL: "file:///etc/passwd" },
                    { "type": "input", "id": "custom", "validator": "[0-9]+d[0-9]+", "label": { "m.text": [{ "body": "Other" }] } },
                    { "type": SELECT, "id": "colour", "label": "Colour", "max": 2, "options": [
                        { "id": "red", "label": "Red" }, { "id": "blue", "label": "Blue", "description": "Calm" }
                    ]},
                    { "type": FORM, "id": "apply", "label": "Apply", "title": "Your application", "fields": [
                        { "id": "name", "label": "Name" },
                        { "id": "why", "label": "Why", "style": "paragraph", "required": false }
                    ]},
                    { "type": "something-new", "id": "x", "label": "?" }
                ]
            }
        })
    }

    #[test]
    fn a_bots_prompts_are_read_with_what_miscord_adds() {
        let p = of(&dice()).unwrap();
        assert_eq!(p.intro.as_deref(), Some("What shall we roll?"));
        assert_eq!(p.intro_html.as_deref(), Some("<b>What</b> shall we roll?"));
        assert_eq!(p.scope, Some(vec!["@alice:x".to_owned()]));
        assert!(p.clone().for_user("@alice:x").can_answer);
        assert!(!p.clone().for_user("@bob:x").can_answer, "someone else's to answer");
        let ids: Vec<&str> = p.prompts.iter().map(|p| p.id.as_str()).collect();
        assert_eq!(
            ids,
            ["1d6", "docs", "bad", "custom", "colour", "apply"],
            "an unknown kind is left out"
        );
        assert_eq!(
            p.prompts[0].kind,
            PromptKind::Button {
                style: ButtonStyle::Primary,
                url: None
            }
        );
        assert_eq!(
            p.prompts[1].kind,
            PromptKind::Button {
                style: ButtonStyle::Secondary,
                url: Some("https://example.org/help".into())
            }
        );
        assert_eq!(
            p.prompts[2].kind,
            PromptKind::Button {
                style: ButtonStyle::Secondary,
                url: None
            },
            "no local links"
        );
        assert!(matches!(&p.prompts[4].kind, PromptKind::Select { min: 1, max: 2, options, .. } if options.len() == 2));
        assert!(
            matches!(&p.prompts[5].kind, PromptKind::Form { title, fields } if title == "Your application" && fields[1].paragraph && !fields[1].required)
        );
        // The stable name too, and nothing without prompts.
        let stable = json!({ "m.prompts": { "prompts": [{ "type": "preset", "id": "a", "label": "A" }] } });
        assert_eq!(of(&stable).unwrap().prompts[0].label, "A");
        assert!(of(&json!({ "body": "hi" })).is_none());
    }

    #[test]
    fn answers_are_checked_before_they_go() {
        let p = of(&dice()).unwrap().prompts;
        assert!(check(&p[0], &Answer::Pressed).is_ok());
        assert!(
            check(&p[1], &Answer::Pressed).is_err(),
            "a link opens, it doesn't answer"
        );
        assert!(check(&p[3], &Answer::Typed("2d20".into())).is_ok());
        assert!(
            check(&p[3], &Answer::Typed("2d20 please".into())).is_err(),
            "the whole of it"
        );
        assert!(check(&p[4], &Answer::Picked(vec!["red".into(), "blue".into()])).is_ok());
        assert!(check(&p[4], &Answer::Picked(vec![])).is_err(), "at least one");
        assert!(check(&p[4], &Answer::Picked(vec!["green".into()])).is_err());
        assert!(check(&p[5], &Answer::Filled(vec![("name".into(), "Sam".into())])).is_ok());
        assert!(
            check(&p[5], &Answer::Filled(vec![("why".into(), "fun".into())])).is_err(),
            "name's needed"
        );
    }

    #[test]
    fn an_answer_is_a_reply_in_the_prompts_thread_a_bot_can_read() {
        let p = of(&dice()).unwrap().prompts;
        let pressed = answer_content("$ask", "$ask", &p[0], &Answer::Pressed);
        assert_eq!(pressed["body"], "One die");
        assert_eq!(pressed[USED]["id"], "1d6");
        assert_eq!(pressed["m.relates_to"]["rel_type"], "m.thread");
        assert_eq!(pressed["m.relates_to"]["event_id"], "$ask");
        assert_eq!(pressed["m.relates_to"]["m.in_reply_to"]["event_id"], "$ask");
        assert_eq!(answered(&pressed).as_deref(), Some("1d6"));

        // Asked inside a thread already: the answer goes in that thread.
        let typed = answer_content("$ask", "$root", &p[3], &Answer::Typed("2d20".into()));
        assert_eq!(typed["body"], "2d20");
        assert_eq!(typed["m.relates_to"]["event_id"], "$root");
        assert_eq!(typed["m.relates_to"]["is_falling_back"], false);

        let picked = answer_content("$ask", "$ask", &p[4], &Answer::Picked(vec!["blue".into()]));
        assert_eq!(picked["body"], "Colour: Blue");
        assert_eq!(picked[USED][VALUES], json!(["blue"]));

        let filled = answer_content(
            "$ask",
            "$ask",
            &p[5],
            &Answer::Filled(vec![("name".into(), "Sam".into())]),
        );
        assert_eq!(filled["body"], "Apply\nName: Sam");
        assert_eq!(filled[USED][FIELDS], json!({ "name": "Sam" }));
    }
}

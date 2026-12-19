//! Buttons, menus and forms in bots' messages, as Discord's components:
//! [MSC4139]'s prompts (`org.matrix.msc4139.prompts`, read as `m.prompts`
//! too), a button for each `preset` and a text box for each `input`,
//! with what Discord has besides under `com.miscord.*` on the same
//! prompts: a button's style or link, a menu to pick from, a form. Picking
//! one answers as MSC4139 says, a reply in the message's thread naming the
//! prompt, its text the label or what was typed, so a bot that reads
//! commands follows it too. See docs/matrix-fields.md.
//!
//! Bots may use [MSC4604]'s buttons instead (`com.beeper.msc4604.buttons`,
//! read as `m.buttons` too), drawn the same way: a link, text to copy, or a
//! command (MSC4391's) to send the bot, its arguments asked for first.
//! Pressing one doesn't reply: it sends the command, as a message saying
//! what was pressed or, where the bot asks, as a hidden
//! `org.matrix.msc4391.command_invocation`. These can be pressed again.
//!
//! [MSC4139]: https://github.com/matrix-org/matrix-spec-proposals/pull/4139
//! [MSC4604]: https://github.com/matrix-org/matrix-spec-proposals/pull/4604

use matrix_sdk::Room;
use matrix_sdk::ruma::EventId;
use serde_json::{Value, json};

use crate::session::{Error, Result};

pub const PROMPTS: &str = "org.matrix.msc4139.prompts";
const PROMPTS_STABLE: &str = "m.prompts";
pub const USED: &str = "org.matrix.msc4139.used_prompt";
const USED_STABLE: &str = "m.used_prompt";

/// MSC4604's buttons, and what's sent when one is pressed.
pub const BUTTONS: &str = "com.beeper.msc4604.buttons";
const BUTTONS_STABLE: &str = "m.buttons";
pub const PRESS: &str = "com.beeper.msc4604.button_press";
/// MSC4391's command block, and the hidden event a command can be sent as.
pub const COMMAND: &str = "org.matrix.msc4391.command";
pub const INVOCATION: &str = "org.matrix.msc4391.command_invocation";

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
    /// MSC4604's buttons rather than MSC4139's prompts: pressing one sends
    /// a command, and they can be pressed again.
    pub buttons: bool,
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
    /// MSC4139's `preset`, or one of MSC4604's buttons. With a link it opens
    /// that instead of answering; with `copy` it copies that.
    Button {
        style: ButtonStyle,
        url: Option<String>,
        /// Shown before the label (MSC4604's `icon.emoji`).
        emoji: Option<String>,
        /// Which row it goes on, from 1, where the bot says.
        row: Option<u32>,
        copy: Option<String>,
        command: Option<ButtonCommand>,
        /// Shown, but not to be pressed (no `action`).
        disabled: bool,
    },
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
    Warning,
    Danger,
}

/// The command an MSC4604 button sends.
#[derive(Debug, Clone, PartialEq, Eq, serde::Serialize)]
pub struct ButtonCommand {
    pub command: String,
    /// Asked for before it's sent, each in its own box.
    pub arguments: Vec<crate::bot_commands::Argument>,
    /// Sent as a hidden event rather than a message.
    pub hidden: bool,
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

/// Only web links: nothing to run, nothing local.
fn web_link(value: &Value) -> Option<String> {
    string(value).filter(|u| u.starts_with("https://") || u.starts_with("http://"))
}

fn style_of(value: &Value) -> ButtonStyle {
    match value.as_str() {
        Some("primary") => ButtonStyle::Primary,
        Some("success") => ButtonStyle::Success,
        Some("warning") => ButtonStyle::Warning,
        Some("danger") => ButtonStyle::Danger,
        _ => ButtonStyle::Secondary,
    }
}

/// One of MSC4604's buttons; one it can't draw or press is left out.
fn button_of(b: &Value) -> Option<Prompt> {
    let id = string(&b["id"])?;
    let emoji = string(&b["icon"]["emoji"]).map(|e| e.chars().take(8).collect::<String>());
    let label: String = string(&b["label"]).map(|l| l.chars().take(80).collect()).unwrap_or_default();
    if label.is_empty() && emoji.is_none() {
        return None;
    }
    let action = &b["action"];
    let (mut url, mut copy, mut command) = (None, None, None);
    match action["type"].as_str() {
        _ if action.is_null() => {}
        Some("link") => url = Some(web_link(&action["url"])?),
        Some("copy") => copy = Some(action["text"].as_str()?.to_owned()),
        Some("command") => {
            command = Some(ButtonCommand {
                command: string(&action["command"])?,
                arguments: crate::bot_commands::msc4391_arguments(&action["parameters"])?,
                hidden: action["hide_invocation"].as_bool().unwrap_or(false),
            })
        }
        _ => return None,
    }
    Some(Prompt {
        id,
        label,
        kind: PromptKind::Button {
            style: style_of(&b["style"]),
            disabled: url.is_none() && copy.is_none() && command.is_none(),
            url,
            emoji,
            row: b["row"].as_u64().map(|r| r as u32),
            copy,
            command,
        },
    })
}

fn prompt_of(p: &Value) -> Option<Prompt> {
    let id = string(&p["id"])?;
    let label = text_of(&p["label"]).0.unwrap_or_else(|| id.clone());
    let kind = match p["type"].as_str()? {
        "preset" => PromptKind::Button {
            style: style_of(&p[STYLE]),
            url: web_link(&p[URL]),
            emoji: None,
            row: None,
            copy: None,
            command: None,
            disabled: false,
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
    let Some(block) = [&content[PROMPTS], &content[PROMPTS_STABLE]].into_iter().find(|b| b.is_object()) else {
        return buttons_of(content);
    };
    let prompts: Vec<Prompt> = block["prompts"].as_array()?.iter().filter_map(prompt_of).take(25).collect();
    if prompts.is_empty() {
        return None;
    }
    let (intro, intro_html) = text_of(&block["intro"]["content"]);
    let scope =
        block["scope"].as_array().map(|users| users.iter().filter_map(|u| u.as_str().map(str::to_owned)).collect());
    Some(Prompts { intro, intro_html, scope, can_answer: true, buttons: false, prompts })
}

/// A message's MSC4604 buttons, as prompts.
fn buttons_of(content: &Value) -> Option<Prompts> {
    let list = [&content[BUTTONS], &content[BUTTONS_STABLE]].into_iter().find_map(Value::as_array)?;
    let prompts: Vec<Prompt> = list.iter().filter_map(button_of).take(25).collect();
    if prompts.is_empty() {
        return None;
    }
    let scope = content["target_users"].as_array().or_else(|| {
        // Where the MSC has it: on the buttons, the same on each.
        list.iter().find_map(|b| b["target_users"].as_array())
    });
    Some(Prompts {
        intro: None,
        intro_html: None,
        scope: scope.map(|users| users.iter().filter_map(|u| u.as_str().map(str::to_owned)).collect()),
        can_answer: true,
        buttons: true,
        prompts,
    })
}

/// What pressing `button` (of the message `event_id` from `bot`, in
/// `thread_root`'s thread if it's in one) sends: its event type and
/// content, the command's arguments typed out from `written`.
pub fn press_content(
    event_id: &str,
    bot: &str,
    thread_root: Option<&str>,
    button: &Prompt,
    written: &[(String, String)],
) -> Result<(&'static str, Value)> {
    let PromptKind::Button { command: Some(command), .. } = &button.kind else {
        return Err(Error::Invalid("That isn't how this prompt is answered.".into()));
    };
    let arguments = crate::bot_commands::typed(&command.arguments, written)?;
    let mut content = json!({
        "m.mentions": { "user_ids": [bot] },
        PRESS: { "event_id": event_id, "button_id": button.id },
        COMMAND: { "command": command.command, "arguments": arguments },
    });
    if let Some(root) = thread_root {
        content["m.relates_to"] = json!({
            "rel_type": "m.thread",
            "event_id": root,
            "is_falling_back": true,
            "m.in_reply_to": { "event_id": event_id },
        });
    }
    if command.hidden {
        return Ok((INVOCATION, content));
    }
    let label = if button.label.is_empty() { &command.command } else { &button.label };
    let mut body = format!("Clicked \"{label}\"");
    let with: Vec<String> = command
        .arguments
        .iter()
        .filter_map(|a| {
            let (_, v) = written.iter().find(|(name, v)| name == &a.name && !v.trim().is_empty())?;
            Some(format!("{}={}", a.name, v.trim()))
        })
        .collect();
    if !with.is_empty() {
        body.push_str(" with ");
        body.push_str(&with.join(", "));
    }
    content["msgtype"] = json!("m.text");
    content["body"] = json!(body);
    Ok(("m.room.message", content))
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

/// Answers `prompt_id` of the message `event_id` in `room` with `answer`:
/// MSC4139's as a reply in its thread, MSC4604's by sending its command.
/// `latest` is the message's content as last edited, where known: only
/// its prompts count.
pub async fn answer(
    room: &Room,
    event_id: &EventId,
    latest: Option<Value>,
    prompt_id: &str,
    answer: Answer,
) -> Result<()> {
    let event = room.load_or_fetch_event(event_id, None).await?;
    let json: Value = event.raw().deserialize_as()?;
    let content = match &latest {
        Some(latest) => latest,
        None => match &json["content"]["m.new_content"] {
            new if new.is_object() => new,
            _ => &json["content"],
        },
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
    let relates = &json["content"]["m.relates_to"];
    let thread = match relates["rel_type"].as_str() {
        Some("m.thread") => relates["event_id"].as_str(),
        _ => None,
    };
    if prompts.buttons {
        let written = match answer {
            Answer::Pressed => Vec::new(),
            Answer::Filled(written) => written,
            _ => return Err(Error::Invalid("That isn't how this prompt is answered.".into())),
        };
        let bot = json["sender"].as_str().unwrap_or_default();
        let (kind, content) = press_content(event_id.as_str(), bot, thread, prompt, &written)?;
        room.send_raw(kind, content).await?;
        return Ok(());
    }
    check(prompt, &answer)?;
    let root = thread.unwrap_or(event_id.as_str());
    room.send_raw("m.room.message", answer_content(event_id.as_str(), root, prompt, &answer)).await?;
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
        assert_eq!(ids, ["1d6", "docs", "bad", "custom", "colour", "apply"], "an unknown kind is left out");
        assert_eq!(
            p.prompts[0].kind,
            PromptKind::Button {
                style: ButtonStyle::Primary,
                url: None,
                emoji: None,
                row: None,
                copy: None,
                command: None,
                disabled: false,
            }
        );
        assert_eq!(
            p.prompts[1].kind,
            PromptKind::Button {
                style: ButtonStyle::Secondary,
                url: Some("https://example.org/help".into()),
                emoji: None,
                row: None,
                copy: None,
                command: None,
                disabled: false,
            }
        );
        assert_eq!(
            p.prompts[2].kind,
            PromptKind::Button {
                style: ButtonStyle::Secondary,
                url: None,
                emoji: None,
                row: None,
                copy: None,
                command: None,
                disabled: false,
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

    fn buttons() -> Value {
        json!({
            "msgtype": "m.text",
            "body": "Your dice",
            BUTTONS: [
                { "id": "again", "label": "Roll again", "style": "success", "row": 1,
                  "action": { "type": "command", "command": "roll" } },
                { "id": "more", "label": "More dice", "icon": { "emoji": "🎲" }, "row": 1,
                  "action": { "type": "command", "command": "roll", "hide_invocation": true, "parameters": [
                      { "key": "count", "schema": { "schema_type": "primitive", "type": "integer" },
                        "description": { "m.text": [{ "body": "How many" }] }, "static_default_value": 2 },
                      { "key": "colour", "optional": true, "schema": { "schema_type": "union", "variants": [
                          { "schema_type": "literal", "literal_type": "string", "value": "red" },
                          { "schema_type": "literal", "literal_type": "string", "value": "blue" }
                      ]}},
                      { "key": "who", "optional": true, "schema": { "schema_type": "array",
                          "items": { "schema_type": "primitive", "type": "user_id" } } }
                  ]}},
                { "id": "code", "label": "Copy code", "style": "warning", "row": 2,
                  "action": { "type": "copy", "text": "123456" } },
                { "id": "site", "label": "Site", "row": 2, "action": { "type": "link", "url": "https://example.org" } },
                { "id": "local", "label": "Local", "action": { "type": "link", "url": "file:///etc/passwd" } },
                { "id": "off", "label": "Sold out" },
                { "id": "nothing" },
                { "id": "twice", "label": "Twice", "action": { "type": "command", "command": "x", "parameters": [
                    { "key": "a", "schema": "string" }, { "key": "a", "schema": "integer" }
                ]}}
            ]
        })
    }

    #[test]
    fn msc4604s_buttons_are_read_as_prompts() {
        let p = of(&buttons()).unwrap();
        assert!(p.buttons);
        assert_eq!(p.scope, None, "anyone may press them");
        let ids: Vec<&str> = p.prompts.iter().map(|p| p.id.as_str()).collect();
        assert_eq!(
            ids,
            ["again", "more", "code", "site", "off"],
            "left out: a local link, one with nothing to show, one with two arguments of one name"
        );
        let PromptKind::Button { style, row, command: Some(c), .. } = &p.prompts[0].kind else { panic!() };
        assert_eq!((*style, *row, c.command.as_str(), c.hidden), (ButtonStyle::Success, Some(1), "roll", false));
        let PromptKind::Button { emoji, command: Some(c), .. } = &p.prompts[1].kind else { panic!() };
        assert_eq!(emoji.as_deref(), Some("🎲"));
        assert!(c.hidden);
        let names: Vec<&str> = c.arguments.iter().map(|a| a.name.as_str()).collect();
        assert_eq!(names, ["count", "colour", "who"]);
        assert_eq!(c.arguments[0].kind, crate::bot_commands::Kind::Integer);
        assert_eq!(c.arguments[0].description, "How many");
        assert_eq!(c.arguments[0].default.as_deref(), Some("2"));
        assert_eq!(c.arguments[1].choices, ["red", "blue"]);
        assert!(c.arguments[1].optional);
        assert!(c.arguments[2].variadic);
        assert!(
            matches!(&p.prompts[2].kind, PromptKind::Button { style: ButtonStyle::Warning, copy: Some(t), .. } if t == "123456")
        );
        assert!(matches!(&p.prompts[3].kind, PromptKind::Button { url: Some(_), .. }));
        assert!(matches!(&p.prompts[4].kind, PromptKind::Button { disabled: true, .. }));

        // Only for some.
        let mut only = buttons();
        only[BUTTONS][0]["target_users"] = json!(["@alice:x"]);
        let p = of(&only).unwrap();
        assert!(!p.clone().for_user("@bob:x").can_answer);
        assert!(p.for_user("@alice:x").can_answer);
    }

    #[test]
    fn pressing_a_button_sends_its_command_to_the_bot() {
        let p = of(&buttons()).unwrap().prompts;
        let (kind, sent) = press_content("$msg", "@dice:x", None, &p[0], &[]).unwrap();
        assert_eq!(kind, "m.room.message");
        assert_eq!(sent["body"], "Clicked \"Roll again\"");
        assert_eq!(sent["m.mentions"]["user_ids"], json!(["@dice:x"]));
        assert_eq!(sent[PRESS], json!({ "event_id": "$msg", "button_id": "again" }));
        assert_eq!(sent[COMMAND], json!({ "command": "roll", "arguments": {} }));
        assert!(sent.get("m.relates_to").is_none());

        // Hidden, with arguments, in a thread.
        let written = [("count".to_owned(), "3".to_owned()), ("who".to_owned(), "@a:x @b:x".to_owned())];
        let (kind, sent) = press_content("$msg", "@dice:x", Some("$root"), &p[1], &written).unwrap();
        assert_eq!(kind, INVOCATION);
        assert!(sent.get("body").is_none());
        assert_eq!(sent[COMMAND]["arguments"], json!({ "count": 3, "who": ["@a:x", "@b:x"] }));
        assert_eq!(sent["m.relates_to"]["rel_type"], "m.thread");
        assert_eq!(sent["m.relates_to"]["event_id"], "$root");

        assert!(press_content("$msg", "@dice:x", None, &p[1], &[("count".into(), "lots".into())]).is_err());
        assert!(press_content("$msg", "@dice:x", None, &p[1], &[]).is_err(), "count is needed");
        assert!(press_content("$msg", "@dice:x", None, &p[2], &[]).is_err(), "a copy button sends nothing");
    }
}

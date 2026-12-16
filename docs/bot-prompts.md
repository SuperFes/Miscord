# Buttons, menus and forms for bots

Miscord shows buttons, menus and forms under a bot's message, as Discord's
message components. Pressing one sends the bot an answer it can read. This
is [MSC4139] ("Bot buttons & conversations"), with a few additions under
`com.miscord.*` for the parts of Discord's components that MSC4139 doesn't
have. The additions are written so they could be folded into MSC4139.

Everything here goes in an ordinary `m.room.message`, so a client that knows
none of it shows the message's `body`. Write that body as you would for a
bot without buttons: the commands to type, say.

## Asking

Put `org.matrix.msc4139.prompts` in the message's content:

```json
{
  "msgtype": "m.notice",
  "body": "Say !roll 1d6, !roll 2d6 or !roll <dice>",
  "org.matrix.msc4139.prompts": {
    "intro": {
      "type": "m.message",
      "content": { "m.text": [{ "body": "What shall we roll?" }] }
    },
    "scope": ["@alice:example.org"],
    "prompts": [
      { "type": "preset", "id": "1d6", "label": { "m.text": [{ "body": "One die" }] },
        "com.miscord.style": "primary" },
      { "type": "preset", "id": "2d6", "label": { "m.text": [{ "body": "Two dice" }] } },
      { "type": "input", "id": "custom", "validator": "[0-9]+d[0-9]+",
        "label": { "m.text": [{ "body": "Other" }] },
        "com.miscord.placeholder": "3d8" },
      { "type": "preset", "id": "rules", "label": { "m.text": [{ "body": "Rules" }] },
        "com.miscord.url": "https://example.org/dice" }
    ]
  }
}
```

- **`intro`** (optional) is shown in place of the message by clients that
  understand prompts. Give it an HTML `m.text` entry (with
  `"mimetype": "text/html"`) as well as a plain one, if you like.
- **`scope`** (optional) lists who may answer. Without it, anyone who can
  see the message may; with an empty list, nobody may. Miscord shows the
  prompts to everyone, but only those in scope can use them.
- **`prompts`** are shown in order, at most 25 of them. Miscord skips
  any kind it doesn't know. A label can also be a plain string.

### Kinds

| `type` | Shown as | Fields |
|---|---|---|
| `preset` | A button | `com.miscord.style`: `primary`, `secondary` (the default), `success` or `danger`. `com.miscord.url`: an `https://` or `http://` link the button opens instead of answering |
| `input` | A text box with a send button | `validator`: a regular expression that all of the text has to match before it's sent. `com.miscord.placeholder`: shown while the box is empty |
| `com.miscord.select` | A menu | `options`: up to 25 `{ "id", "label", "description" }` (`description` optional). `min` and `max`: how many to pick, 1 and 1 by default. `com.miscord.placeholder`: the menu's text before anything's picked |
| `com.miscord.form` | A button that opens a form | `title`: the form's title, the label if not given. `fields`: up to 5 `{ "id", "label", "style", "required", "placeholder", "validator" }`, where `style` is `short` (the default) or `paragraph`, and `required` is true unless it's `false` |

To change the prompts, edit the message: Miscord shows the latest edit's.
Send an edit without them to take them away.

## Answers

An answer is an `m.room.message` from the person who answered. It's a reply
in the prompt message's thread, or in the thread the prompt message is in,
as MSC4139 says:

```json
{
  "msgtype": "m.text",
  "body": "Two dice",
  "org.matrix.msc4139.used_prompt": { "id": "2d6" },
  "m.relates_to": {
    "rel_type": "m.thread",
    "event_id": "$the_prompt_message",
    "is_falling_back": true,
    "m.in_reply_to": { "event_id": "$the_prompt_message" }
  }
}
```

The `body` is something a person, or a bot that reads commands, can follow:

| Answering | `body` | `used_prompt` also has |
|---|---|---|
| A button | Its label | |
| A text box | What was typed | |
| A menu | `Colour: Red, Blue`, the menu's label and the options' labels | `com.miscord.values`: the picked options' ids, `["red", "blue"]` |
| A form | Its label, then a line for each filled field, `Name: Sam` | `com.miscord.fields`: what was filled, by field id, `{"name": "Sam"}` |

Miscord checks an answer before sending it. It must be one of the message's
prompts, from someone in scope, with a picked option the menu has, every
required field filled, and text its `validator` matches. Your bot should
still check: other clients may not.

Once someone answers here, Miscord greys the prompts out for them, as
MSC4139 asks, and shows what they picked. It remembers this on the device.
What to do with a second answer, or one from someone out of scope, is up
to the bot, as MSC4139 leaves it.

[MSC4139]: https://github.com/matrix-org/matrix-spec-proposals/pull/4139

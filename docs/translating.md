# Translating Miscord

Miscord's words are in `app/lib/l10n/app_en.arb`. That file is the English, and
the one every translation is made from. Each language has a file of its own
beside it, such as `app_de.arb` for German or `app_pt_BR.arb` for Portuguese as
written in Brazil. Words a language doesn't have yet show in English.

## On Weblate

The easiest way to help is on Weblate, at
<https://hosted.weblate.org/projects/miscord/>. Sign in, pick your language (or
start a new one), and translate a line at a time. Weblate sends what's done to
this repository, and it comes out with the next release.

Every line has a note under it saying where it's shown. Some say more:

- **`{name}` and the like** are filled in by Miscord: a person's name, a number,
  a server. Keep them, spelt the same, and move them wherever your language
  puts them.
- **Counts** are written as plurals:
  `{count, plural, =1{1 reply} other{{count} replies}}`. Weblate shows a box for
  each form your language has (one, few, many, other...). Keep `{count}` in
  them.
- **Pieces of a sentence.** A few lines sit beside a name shown in bold, such as
  "Replying to " before a name. Their notes say so. Keep the spaces at their ends.
- **Commands and addresses** (`/miscord`, `reddit.com/prefs/apps`) stay as they
  are.

## By hand

To work without Weblate, copy `app_en.arb` to `app_<language code>.arb`, delete
the lines beginning with `@` (the notes), and translate the rest. Then open a
pull request.

To try it:

```sh
cd app
flutter gen-l10n
```

Miscord follows the system's language. To see yours without changing the system,
pick it in Settings → Language.

## What isn't translated yet

- How a repeating event is described ("Monthly on the third Saturday") is built
  from English grammar, and stays English for now.
- Theme names, emoji names and the credits for emoji fonts are names, and stay
  as they are.

## Setting Weblate up (for maintainers)

Hosted Weblate is free for libre projects. Its component settings:

- **Repository:** this one, on `main`, pushing back through a pull request
- **File mask:** `app/lib/l10n/app_*.arb`
- **Monolingual base language file:** `app/lib/l10n/app_en.arb`
- **File format:** ARB file
- **Template for new translations:** `app/lib/l10n/app_en.arb`
- **License:** MIT, as the project is

Turn on the "Same plurals" and "Placeholders" checks, with placeholders as
`{...}`.

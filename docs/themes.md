# Themes

Settings → Appearance lists Miscord's themes, dark and light. With **Sync
with desktop** on, Miscord goes dark or light with your desktop and you pick
a theme for each. The accent colour can be the theme's, your desktop's
(Plasma, GNOME and other desktops through the XDG portal, and Android 12's
wallpaper colours), or one of your own.

## Your own themes

A theme is a JSON file in the themes folder:

| System | Folder |
|---|---|
| Linux | `$XDG_CONFIG_HOME/app.miscord.miscord/themes` (usually `~/.config/app.miscord.miscord/themes`) |
| Windows | `%APPDATA%\app.miscord.miscord\themes` |
| macOS | `~/Library/Application Support/app.miscord.miscord/themes` |
| Android | added with **Add theme file** |

**Add theme file** copies one there for you. The folder button opens it, and
the reload button picks up any changes you make.

```json
{
  "name": "Midnight Marigold",
  "colors": {
    "background": "#101820",
    "foreground": "#f2ead3",
    "accent": "#f2aa4c"
  }
}
```

Only `background`, `foreground` and `accent` are needed. Whether the theme
is dark or light goes by the background. Colours are `#rrggbb`.

### Gradients

Add `gradient`, two to four colours, for a gradient theme like Aurora or
Cotton Candy. The colours run from the top-left corner to the bottom-right,
behind the server rail, the channel list and the conversation, which veil it
a little as a flat theme's surfaces would. `background` can then be left
out; it's the gradient's average, used for menus, dialogs and settings.

```json
{
  "name": "Lagoon",
  "gradient": ["#06283d", "#0b4a52", "#123a5c"],
  "colors": {
    "foreground": "#eaf6f8",
    "accent": "#3fc1e8"
  }
}
```

Pick gradient colours the text reads well on at every point, not only on
average.

### Palette colours

These are the same colours as the NED editor's palettes. Miscord works out
its surfaces from them.

| Key | Used for | If left out |
|---|---|---|
| `background` | the conversation; the sidebar and rail are shades of it | required |
| `foreground` | text | required |
| `accent` | buttons, selection, links to act on | required |
| `subtleForeground` | faint text: timestamps, hints | halfway to the background |
| `red` | mentions and errors | Miscord's |
| `yellow` | warnings and highlighted messages | Miscord's |
| `green` | online | Miscord's |
| `blue` | links | Miscord's |
| `border` | lines between areas | from the foreground |

`orange`, `cyan`, `purple`, `magenta`, `chromeBackground`,
`chromeBackgroundEmphasis`, `chromeForeground` and `selectionBackground` are
accepted too, so a NED palette can be copied across whole.

### Miscord's own colours

To set a surface exactly instead of letting Miscord work it out, give any of
these as well: `rail`, `sidebar`, `chat`, `panel`, `elevated`, `divider`,
`hover`, `selected`, `text`, `textMuted`, `textFaint`, `onAccent`,
`mention`, `online`, `warning` and `link`.

## Servers' colours

A server's accent colour tints its channel list, in a shade pulled a little
towards your theme so it fits. The list fades from the server's colour at
the top into yours at the bottom, where your user panel sits, and the panel's
edge runs from one colour into the other. Yours is your profile's accent
colour, or the theme's accent if your profile has none.

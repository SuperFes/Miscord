# Miscord's copy of desktop_drop 0.8.4

Apache-2.0 (LICENSE), from pub.dev, without its example and tests. Used
through `dependency_overrides` in ../../pubspec.yaml.

## Why

On Linux the plugin asked for a dropped file through the XDG FileTransfer
portal first. Dolphin offers that key along with the file's path, and
outside a Flatpak resolving it fails ("Invalid transfer"), so dropping a
file from Dolphin did nothing. The change (linux/desktop_drop_plugin.cc,
marked "Miscord:") takes the file's path first outside a Flatpak and the
portal first inside one.

The first version of that change (0.44) added the portal with
`gtk_target_list_add_table`, which prepends, so the portal still came
first and Dolphin's drops still did nothing. The targets are now added
with `gtk_target_list_add`, which appends, in the order meant.

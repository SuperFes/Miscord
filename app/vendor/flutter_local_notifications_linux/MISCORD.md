# Miscord's copy of flutter_local_notifications_linux 9.0.0

BSD-3-Clause (LICENSE), from pub.dev, without its tests. Used through
`dependency_overrides` in ../../pubspec.yaml.

## Why

Plasma sends what's typed into a notification's reply field as the
`NotificationReplied` signal, and only to the D-Bus connection that showed
the notification (`QDBusMessage::createTargetedSignal`, in
plasma-workspace's `libnotificationmanager/server_p.cpp`). That's this
plugin's connection, and the plugin doesn't listen for it, so a listener of
Miscord's own never heard a reply.

## What's changed

`lib/src/notifications_manager.dart`, marked `Miscord:`: it listens for
`NotificationReplied` and answers it as a response to the `inline-reply`
action, with what was typed as `input`, as Android's and Windows' replies
come.

## Updating

Copy the new version's `lib`, `pubspec.yaml`, `LICENSE`, `README.md` and
`CHANGELOG.md` over these, and put the `Miscord:` parts back. Once the
plugin hears replies itself, drop this folder and the override.

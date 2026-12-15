/// Whether Miscord runs as a Flatpak (linux/flatpak): the sandbox's rules
/// apply, and Miscord doesn't put updates in place itself.
library;

import 'dart:io';

/// Flatpak sets FLATPAK_ID for everything in the sandbox.
bool isFlatpak(Map<String, String> environment) => environment.containsKey('FLATPAK_ID');

/// This process's.
final bool inFlatpak = Platform.isLinux && isFlatpak(Platform.environment);

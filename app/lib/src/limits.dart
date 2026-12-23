import 'package:flutter/foundation.dart';

import 'rust/api/client.dart' show MiscordClient;
import 'rust/api/types.dart' show ServerLimits;

/// The signed-in homeserver's limits, once asked: how big an upload, how
/// long a message and how sharp a stream it allows. Shown as the server's,
/// never as something to pay for.
final serverLimits = ValueNotifier<ServerLimits?>(null);

/// Asks the homeserver for its limits; they stay as they were if it can't say.
Future<void> learnServerLimits(MiscordClient client) async {
  try {
    serverLimits.value = await client.serverLimits();
  } catch (e) {
    debugPrint('server limits: $e');
  }
}

/// [bytes] as people say file sizes: "100 MB", "512 KB", "2 GB".
String sizeText(int bytes) {
  String trim(double n) => n >= 10 || n == n.roundToDouble() ? n.round().toString() : n.toStringAsFixed(1);
  if (bytes >= 1 << 30) return '${trim(bytes / (1 << 30))} GB';
  if (bytes >= 1 << 20) return '${trim(bytes / (1 << 20))} MB';
  return '${trim(bytes / (1 << 10))} KB';
}

/// Whether a stream [height] lines high (0: the source's own) at [fps]
/// is within [limits]; with none known, everything is.
bool streamAllowed(int height, int fps, ServerLimits? limits) {
  final (maxHeight, maxFps) = (limits?.streamHeight, limits?.streamFps);
  if (maxHeight == null || maxFps == null) return true;
  return height != 0 && height <= maxHeight && fps <= maxFps;
}

/// A stream [height] lines high (0: the source's own) at [fps], brought
/// within [limits].
(int, int) streamWithin(int height, int fps, ServerLimits? limits) {
  final (maxHeight, maxFps) = (limits?.streamHeight, limits?.streamFps);
  if (maxHeight == null || maxFps == null || streamAllowed(height, fps, limits)) return (height, fps);
  return (height == 0 || height > maxHeight ? maxHeight : height, fps > maxFps ? maxFps : fps);
}

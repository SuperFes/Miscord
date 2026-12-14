import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'theme.dart';

/// Whether [userId] said they're 18 or over, for channels marked for
/// adults. Kept on this device, per account.
abstract final class AdultsOnly {
  static String _key(String userId) => 'nsfw.agreed.$userId';

  static Future<bool> agreed(String userId) async {
    try {
      return (await SharedPreferences.getInstance()).getBool(_key(userId)) ?? false;
    } catch (e) {
      debugPrint('adults only: $e');
      return false;
    }
  }

  static Future<void> agree(String userId) async => (await SharedPreferences.getInstance()).setBool(_key(userId), true);
}

/// Pictures in DMs from people you share no server with stay blurred till
/// tapped, as Discord's sensitive media filter. Kept on this device.
final blurStrangerPictures = ValueNotifier(false);

const _strangersKey = 'privacy.blurStrangerPictures';

Future<void> loadBlurStrangerPictures() async {
  try {
    blurStrangerPictures.value = (await SharedPreferences.getInstance()).getBool(_strangersKey) ?? false;
  } catch (e) {
    debugPrint('blur strangers: $e');
  }
}

Future<void> setBlurStrangerPictures(bool on) async {
  blurStrangerPictures.value = on;
  await (await SharedPreferences.getInstance()).setBool(_strangersKey, on);
}

/// Pictures shown once tapped, by message, for as long as the app runs.
final _revealed = <String>{};

/// [child] blurred, with a "tap to show" on it, till tapped.
class SensitiveMedia extends StatefulWidget {
  const SensitiveMedia({super.key, required this.id, required this.child});

  /// The message, so a picture shown stays shown as the list scrolls.
  final String id;
  final Widget child;

  @override
  State<SensitiveMedia> createState() => _SensitiveMediaState();
}

class _SensitiveMediaState extends State<SensitiveMedia> {
  bool get _shown => _revealed.contains(widget.id);

  @override
  Widget build(BuildContext context) {
    if (_shown) return widget.child;
    return ClipRect(
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Nothing of it can be tapped, read out or played till shown.
          ExcludeSemantics(
            child: IgnorePointer(
              child: ImageFiltered(
                imageFilter: ImageFilter.blur(sigmaX: 28, sigmaY: 28, tileMode: TileMode.decal),
                child: widget.child,
              ),
            ),
          ),
          Positioned.fill(
            child: Material(
              color: Colors.black.withValues(alpha: 0.35),
              child: InkWell(
                key: ValueKey('sensitive-${widget.id}'),
                onTap: () => setState(() => _revealed.add(widget.id)),
                // Small pictures get a smaller label.
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(16)),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.visibility_off_rounded, size: 16, color: Colors.white),
                          const SizedBox(width: 6),
                          const Text('Sensitive · tap to show', style: TextStyle(color: Colors.white, fontSize: 12)),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Forgets which were shown, as a new run of the app does.
@visibleForTesting
void forgetRevealed() => _revealed.clear();

/// Before an age-restricted channel opens the first time: are you 18 or
/// over?
class AdultsOnlyGate extends StatelessWidget {
  const AdultsOnlyGate({super.key, required this.name, required this.onAgree, this.onBack});

  final String name;
  final VoidCallback onAgree;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.eighteen_up_rating_outlined, size: 56, color: c.warning),
              const SizedBox(height: 16),
              Text(
                '$name is age-restricted',
                textAlign: TextAlign.center,
                style: TextStyle(color: c.text, fontSize: 20, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Text(
                'The server\'s admins marked it for adults: it may have content that isn\'t for everyone. Its '
                'pictures and videos stay blurred till you tap them.',
                textAlign: TextAlign.center,
                style: TextStyle(color: c.textMuted, height: 1.4),
              ),
              const SizedBox(height: 20),
              FilledButton(
                key: const ValueKey('adults-agree'),
                onPressed: onAgree,
                child: const Text('I\'m 18 or over, open it'),
              ),
              if (onBack != null) ...[
                const SizedBox(height: 8),
                TextButton(onPressed: onBack, child: const Text('Not for me')),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

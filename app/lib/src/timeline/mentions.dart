import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:flutter/gestures.dart' show TapGestureRecognizer;
import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// Draws `mention` elements as Discord's tinted `@name` / `#channel` pills,
/// naming people and channels as we know them now; tapping one opens it.
class MentionBuilder extends MarkdownElementBuilder {
  MentionBuilder({required this.colors, this.userName, this.roomName, this.onTap});

  final MiscordColors colors;
  final String? Function(String userId)? userName;
  final String? Function(String roomId)? roomName;

  /// Gets the user ID, room ID or alias a pill is for.
  final ValueChanged<String>? onTap;

  /// What a mention of [target] shows, given the link [text].
  String label(String target, String text) {
    if (target.startsWith('@')) {
      return '@${userName?.call(target) ?? (text.startsWith('@') ? text.substring(1) : text)}';
    }
    final name = roomName?.call(target);
    return '#${name ?? (text.startsWith('#') ? text.substring(1) : text)}';
  }

  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    final target = element.attributes['target'] ?? '';
    final onTap = this.onTap;
    // A span, not a widget around one, so the pill stays in its line.
    return Text.rich(
      TextSpan(
        text: label(target, element.textContent),
        recognizer: onTap == null || target.isEmpty || target == '@room'
            ? null
            : (TapGestureRecognizer()..onTap = () => onTap(target)),
        style: (parentStyle ?? const TextStyle()).copyWith(
          color: Color.lerp(colors.accent, colors.text, 0.55),
          backgroundColor: colors.accent.withValues(alpha: 0.28),
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

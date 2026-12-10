import 'package:material_ui/material_ui.dart';

/// One choice in [FitSegments].
typedef Segment<T> = ({T value, String label, IconData? icon});

/// A segmented button whose labels always fit, whatever the width and text
/// size: when the segments are too narrow for icon and label, the icons go;
/// and a label is never wrapped in the middle of a word ("Somewh / ere"),
/// it shrinks a little instead, as a last resort.
class FitSegments<T> extends StatelessWidget {
  const FitSegments({super.key, required this.segments, required this.selected, required this.onChanged});

  final List<Segment<T>> segments;
  final T selected;
  final ValueChanged<T> onChanged;

  /// The room a segment's own padding and border take.
  static const _chrome = 2 * 12.0 + 2;
  static const _iconRoom = 18.0 + 8;

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final style = Theme.of(context).textTheme.labelLarge;
    double width(String label) {
      final painter = TextPainter(
        text: TextSpan(text: label, style: style),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      final w = painter.width;
      painter.dispose();
      return w;
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final each = constraints.maxWidth / segments.length;
        final withIcons =
            !constraints.hasBoundedWidth ||
            segments.every((s) => s.icon == null || width(s.label) + _chrome + _iconRoom <= each);
        return SegmentedButton<T>(
          showSelectedIcon: false,
          segments: [
            for (final s in segments)
              ButtonSegment(
                value: s.value,
                icon: withIcons && s.icon != null ? Icon(s.icon, size: 18) : null,
                label: FittedBox(fit: BoxFit.scaleDown, child: Text(s.label, maxLines: 1, softWrap: false)),
              ),
          ],
          selected: {selected},
          onSelectionChanged: (s) => onChanged(s.single),
        );
      },
    );
  }
}

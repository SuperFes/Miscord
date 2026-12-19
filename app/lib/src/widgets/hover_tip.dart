import 'package:material_ui/material_ui.dart';

/// For a tooltip on what's in a message (a picture, a video, a link): shown
/// on hover only. On a phone a tooltip otherwise opens on a long press and
/// takes it, so holding the picture wouldn't open the message's menu.
TooltipTriggerMode? hoverOnly(BuildContext context) => switch (Theme.of(context).platform) {
  TargetPlatform.android || TargetPlatform.iOS => TooltipTriggerMode.manual,
  _ => null,
};

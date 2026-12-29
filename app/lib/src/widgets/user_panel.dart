import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../clock.dart';
import '../media.dart' show HoverPlay;
import '../rust/api/types.dart';
import '../presence.dart';
import '../profiles.dart';
import '../theme.dart';
import 'playing_now.dart' show playingLine;
import 'pressable.dart';
import '../timeline/send_later.dart' show formatSendAt, pickDayAndTime;
import '../background_accounts.dart' show Waiting;
import 'account_switcher.dart' show WaitingBadge;
import 'avatar.dart';
import 'decorations.dart';
import 'profile_card.dart';
import 'voice_widgets.dart';
import '../voice.dart';
import '../l10n.dart';
import '../streamer_mode.dart';

/// The card at the bottom left: who you're signed in as, and account actions.
class UserPanel extends StatelessWidget {
  const UserPanel({
    super.key,
    required this.userId,
    required this.profile,
    required this.verified,
    required this.onVerify,
    required this.onLogout,
    this.onSettings,
    this.status,
    this.playing,
    this.onShowProfile,
    this.onEditProfile,
    this.onSetStatus,
    this.presence = PresenceStatus.online,
    this.onPresence,
    this.presenceUnshared = false,
    this.pausedUntil,
    this.onPause,
    this.serverFlair,
    this.flair,
    this.above,
    this.onSwitchAccount,
    this.othersWaiting = Waiting.none,
  });

  final String userId;
  final Profile? profile;

  /// Whether this session can read encrypted history.
  final bool verified;
  final VoidCallback onVerify;
  final VoidCallback onLogout;
  final VoidCallback? onSettings;

  /// Our custom status, shown instead of "Online".
  final UserStatus? status;

  /// What we're playing, shown instead of the status, as chosen; see
  /// [ActivityChoices.underNameOf].
  final PlayingNow? playing;

  /// Opens our own profile card, from the avatar and name; given the
  /// panel's context, which is under the app's pictures and presence.
  final void Function(BuildContext context, Offset at)? onShowProfile;
  final VoidCallback? onEditProfile;

  /// Opens the custom status box, from the menu and the status under our
  /// name; given the panel's context.
  final void Function(BuildContext context)? onSetStatus;

  /// Our status as chosen, and choosing another.
  final PresenceStatus presence;
  final ValueChanged<PresenceStatus>? onPresence;

  /// The account's server doesn't share status, so others see us offline
  /// whatever's chosen; said at the top of the status menu.
  final bool presenceUnshared;

  /// When paused notifications come back, and pausing them (or resuming,
  /// with null).
  final DateTime? pausedUntil;
  final ValueChanged<DateTime?>? onPause;

  /// The open server's colour, which runs into ours ([flair]) along the
  /// panel's edge.
  final Color? serverFlair;
  final Color? flair;

  /// Shown in the same card, over a divider: the voice panel while in a call.
  final Widget? above;

  /// Brings up the accounts signed in here: swiping the panel up,
  /// long-pressing the avatar and name, or from the menu.
  final VoidCallback? onSwitchAccount;

  /// What's waiting in the other accounts signed in here, on the avatar.
  final Waiting othersWaiting;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final name = displayName(userId, profile?.displayName);
    final card = ProfileScope.maybeOf(context)?.of(userId);
    Widget item(IconData icon, String label, VoidCallback onTap, {Color? color}) => MenuItemButton(
      onPressed: onTap,
      leadingIcon: Icon(icon, size: 18, color: color ?? c.textMuted),
      style: MenuItemButton.styleFrom(minimumSize: const Size(200, 36)),
      child: Text(
        label,
        style: TextStyle(color: color ?? c.text, fontWeight: FontWeight.w500),
      ),
    );

    const shadows = [BoxShadow(color: Color(0x40000000), blurRadius: 16, offset: Offset(0, 4))];
    // 56 with the card's border, which the flair frame replaces.
    final profileRow = Container(
      // Taller with larger text.
      constraints: BoxConstraints(minHeight: serverFlair == null ? 54 : 56),
      padding: const EdgeInsets.only(left: 8, right: 4),
      child: Row(
        children: [
          Expanded(
            child: Pressable(
              onTap: null,
              onTapAt: onShowProfile == null ? null : (at) => onShowProfile!(context, at),
              onLongPress: onSwitchAccount,
              child: Row(
                children: [
                  _WithBadge(
                    badge: othersWaiting == Waiting.none ? null : WaitingBadge(waiting: othersWaiting),
                    child: HoverPlay(
                      child: DecoratedAvatar(
                        decoration: card?.avatarDecoration,
                        size: 36,
                        colors: decorationColors(
                          theme: card?.themeColors ?? const [],
                          accent: card?.accentColor,
                          fallback: c.accent,
                        ),
                        dot: PresenceDot(
                          size: 36,
                          color: statusColor(c, presence),
                          hollow: presence == PresenceStatus.invisible,
                          paused: pausedUntil != null,
                        ),
                        child: Avatar(
                          userId: userId,
                          name: name,
                          mxc: profile?.avatarUrl,
                          size: 36,
                          presence: statusColor(c, presence),
                          presenceHollow: presence == PresenceStatus.invisible,
                          presencePaused: pausedUntil != null,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: c.text, fontWeight: FontWeight.w600, fontSize: 14),
                        ),
                        _StatusLine(
                          onTap: verified ? onSetStatus : null,
                          child: switch (playing) {
                            final p? when verified => _PlayingLine(playing: p),
                            _ => Text(
                              !verified
                                  ? context.l.sessionNotVerified
                                  : pausedUntil != null && status == null
                                  ? context.l.pausedUntil(formatSendAt(context, pausedUntil!))
                                  : status == null
                                  ? statusLabel(presence)
                                  : statusLine(status!),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: verified ? c.textMuted : c.warning, fontSize: 12),
                            ),
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (StreamerScope.isOn(context))
            IconButton(
              key: const ValueKey('streamer-mark'),
              tooltip: context.l.streamerModeIsOn,
              onPressed: () => StreamerMode.instance.set(false),
              icon: Icon(Icons.live_tv_rounded, size: 20, color: c.accent),
            ),
          if (VoiceScope.maybeOf(context) case final voice?) VoiceButtons(voice: voice),
          MenuAnchor(
            alignmentOffset: const Offset(-160, 8),
            menuChildren: [
              if (!verified) item(Icons.verified_user_rounded, context.l.verifyThisSession, onVerify, color: c.warning),
              if (onPresence case final onPresence?)
                SubmenuButton(
                  leadingIcon: _StatusDot(
                    color: statusColor(c, presence),
                    hollow: presence == PresenceStatus.invisible,
                  ),
                  style: SubmenuButton.styleFrom(minimumSize: const Size(200, 36)),
                  menuChildren: [
                    if (presenceUnshared)
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 260),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(Icons.info_outline_rounded, size: 16, color: c.textMuted),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  context.l.serverDoesntShareStatus,
                                  style: TextStyle(color: c.textMuted, fontSize: 12),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    for (final s in PresenceStatus.values)
                      MenuItemButton(
                        onPressed: () => onPresence(s),
                        leadingIcon: _StatusDot(color: statusColor(c, s), hollow: s == PresenceStatus.invisible),
                        trailingIcon: s == presence ? Icon(Icons.check_rounded, size: 18, color: c.text) : null,
                        style: MenuItemButton.styleFrom(minimumSize: const Size(220, 44)),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              statusLabel(s),
                              style: TextStyle(color: c.text, fontWeight: FontWeight.w500),
                            ),
                            if (_statusHint(s) case final hint?)
                              Text(hint, style: TextStyle(color: c.textMuted, fontSize: 12)),
                          ],
                        ),
                      ),
                  ],
                  child: Text(
                    statusLabel(presence),
                    style: TextStyle(color: c.text, fontWeight: FontWeight.w500),
                  ),
                ),
              if (onSetStatus case final onSet?)
                item(
                  Icons.emoji_emotions_outlined,
                  status == null ? context.l.setACustomStatus : context.l.editCustomStatus,
                  () => onSet(context),
                ),
              if (onPause case final onPause?) _PauseMenu(pausedUntil: pausedUntil, onPause: onPause, host: context),
              if (onEditProfile case final onEdit?) item(Icons.badge_outlined, context.l.editProfile, onEdit),
              if (onSwitchAccount case final onSwitch?)
                item(Icons.switch_account_rounded, context.l.switchAccounts, onSwitch),
              if (onSettings case final onSettings?) item(Icons.tune_rounded, 'Settings', onSettings),
              MenuItemButton(
                key: const ValueKey('streamer-toggle'),
                onPressed: () => StreamerMode.instance.set(!StreamerMode.instance.on),
                leadingIcon: Icon(Icons.live_tv_rounded, size: 18, color: c.textMuted),
                trailingIcon: StreamerScope.isOn(context) ? Icon(Icons.check_rounded, size: 18, color: c.text) : null,
                style: MenuItemButton.styleFrom(minimumSize: const Size(200, 36)),
                child: Text(
                  context.l.streamerMode,
                  style: TextStyle(color: c.text, fontWeight: FontWeight.w500),
                ),
              ),
              item(
                Icons.alternate_email_rounded,
                context.l.copyUserId2,
                () => Clipboard.setData(ClipboardData(text: userId)),
              ),
              item(Icons.logout_rounded, context.l.signOut, onLogout, color: c.mention),
            ],
            builder: (context, controller, _) => IconButton(
              tooltip: context.l.userSettings,
              onPressed: () => controller.isOpen ? controller.close() : controller.open(),
              icon: Icon(Icons.settings_rounded, size: 20, color: c.textMuted),
            ),
          ),
        ],
      ),
    );
    final top = above;
    final row = switch (onSwitchAccount) {
      final onSwitch? => _SwipeUp(onSwipe: onSwitch, child: profileRow),
      null => profileRow,
    };
    final panel = Container(
      decoration: ShapeDecoration(
        color: c.panel,
        shape: serverFlair == null
            ? context.shapes.surface(12).copyWith(side: BorderSide(color: c.border))
            : context.shapes.surface(10.5),
        shadows: serverFlair == null ? shadows : null,
      ),
      child: top == null
          ? row
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                top,
                Divider(height: 1, thickness: 1, color: c.border),
                row,
              ],
            ),
    );
    final server = serverFlair;
    if (server == null) return panel;
    return Container(
      padding: const EdgeInsets.all(1.5),
      decoration: ShapeDecoration(
        gradient: LinearGradient(colors: [server, flair ?? c.accent]),
        shape: context.shapes.surface(12),
        shadows: shadows,
      ),
      child: panel,
    );
  }
}

/// The line under our name, which opens the status box when tapped (rather
/// than our card, as the rest of the row does).
class _StatusLine extends StatelessWidget {
  const _StatusLine({required this.onTap, required this.child});

  final void Function(BuildContext context)? onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final onTap = this.onTap;
    if (onTap == null) return child;
    return Pressable(
      onTap: () => onTap(context),
      child: Tooltip(message: context.l.setACustomStatus, child: child),
    );
  }
}

/// What we're playing, in the line under our name: what kind as an icon,
/// then "Playing HOG".
class _PlayingLine extends StatelessWidget {
  const _PlayingLine({required this.playing});

  final PlayingNow playing;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Row(
      children: [
        Icon(
          playing.live
              ? Icons.sensors_rounded
              : playing.game
              ? Icons.sports_esports_rounded
              : Icons.music_note_rounded,
          size: 13,
          color: playing.live ? c.mention : c.textMuted,
        ),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            playingLine(playing),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: c.textMuted, fontSize: 12),
          ),
        ),
      ],
    );
  }
}

/// [child] with [badge] over its top right corner, as Discord marks the
/// other accounts' messages on your avatar.
class _WithBadge extends StatelessWidget {
  const _WithBadge({required this.badge, required this.child});

  final Widget? badge;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final badge = this.badge;
    if (badge == null) return child;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        child,
        Positioned(
          right: -4,
          top: -4,
          child: DecoratedBox(
            decoration: ShapeDecoration(
              shape: StadiumBorder(side: BorderSide(color: context.colors.panel, width: 2)),
            ),
            child: badge,
          ),
        ),
      ],
    );
  }
}

/// Calls [onSwipe] once [child] is swiped up far or fast enough.
class _SwipeUp extends StatefulWidget {
  const _SwipeUp({required this.onSwipe, required this.child});

  final VoidCallback onSwipe;
  final Widget child;

  @override
  State<_SwipeUp> createState() => _SwipeUpState();
}

class _SwipeUpState extends State<_SwipeUp> {
  static const _far = 24.0;
  static const _fast = 300.0;
  double _moved = 0;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onVerticalDragStart: (_) => _moved = 0,
    onVerticalDragUpdate: (d) => _moved -= d.primaryDelta ?? 0,
    onVerticalDragEnd: (d) {
      if (_moved >= _far || (d.primaryVelocity ?? 0) < -_fast) widget.onSwipe();
    },
    child: widget.child,
  );
}

/// Pausing notifications for a while, or resuming them while they're
/// paused.
class _PauseMenu extends StatelessWidget {
  const _PauseMenu({required this.pausedUntil, required this.onPause, required this.host});

  final DateTime? pausedUntil;
  final ValueChanged<DateTime?> onPause;

  /// The panel's context, for the picker: the menu's own goes away as it
  /// closes on the tap, and a picker opened from it never showed.
  final BuildContext host;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final until = pausedUntil;
    Widget choice(String label, VoidCallback onPressed, {String? detail, IconData? icon}) => MenuItemButton(
      onPressed: onPressed,
      leadingIcon: icon == null ? const SizedBox(width: 18) : Icon(icon, size: 18, color: c.textMuted),
      style: MenuItemButton.styleFrom(minimumSize: Size(220, detail == null ? 36 : 44)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: TextStyle(color: c.text, fontWeight: FontWeight.w500),
          ),
          if (detail != null) Text(detail, style: TextStyle(color: c.textMuted, fontSize: 12)),
        ],
      ),
    );
    return SubmenuButton(
      leadingIcon: Icon(
        until == null ? Icons.notifications_paused_outlined : Icons.notifications_paused_rounded,
        size: 18,
        color: until == null ? c.textMuted : c.warning,
      ),
      style: SubmenuButton.styleFrom(minimumSize: const Size(200, 36)),
      menuChildren: [
        if (until != null)
          choice(
            context.l.resumeNow,
            () => onPause(null),
            detail: context.l.pausedUntil(formatSendAt(context, until)),
            icon: Icons.notifications_active_outlined,
          ),
        for (final (:label, :at) in pauseChoices(clock()))
          choice(label, () => onPause(at), detail: label.startsWith('Until') ? formatSendAt(context, at) : null),
        choice(context.l.pickATime, () async {
          if (!host.mounted) return;
          final at = await pickDayAndTime(host, initial: until);
          if (at != null) onPause(at);
        }, icon: Icons.calendar_month_rounded),
      ],
      child: Text(
        until == null ? context.l.pauseNotifications : context.l.notificationsPaused,
        style: TextStyle(color: c.text, fontWeight: FontWeight.w500),
      ),
    );
  }
}

String? _statusHint(PresenceStatus status) => switch (status) {
  PresenceStatus.online => null,
  PresenceStatus.idle => words.shownAsAway,
  PresenceStatus.busy => words.youWontGetNotificationsOnAny,
  PresenceStatus.invisible => words.youWontAppearOnlineButCan,
};

/// The status dot on its own, for the status menu.
class _StatusDot extends StatelessWidget {
  const _StatusDot({required this.color, this.hollow = false});

  final Color color;
  final bool hollow;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 18,
    child: Center(
      child: Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(
          color: hollow ? null : color,
          shape: BoxShape.circle,
          border: hollow ? Border.all(color: color, width: 2.5) : null,
        ),
      ),
    ),
  );
}

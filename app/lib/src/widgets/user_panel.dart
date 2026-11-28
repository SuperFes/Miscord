import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../rust/api/types.dart';
import '../theme.dart';
import 'avatar.dart';
import 'profile_card.dart';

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
    this.onShowProfile,
    this.onEditProfile,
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

  /// Opens our own profile card, from the avatar and name.
  final ValueChanged<Offset>? onShowProfile;
  final VoidCallback? onEditProfile;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final name = displayName(userId, profile?.displayName);
    Widget item(IconData icon, String label, VoidCallback onTap, {Color? color}) => MenuItemButton(
      onPressed: onTap,
      leadingIcon: Icon(icon, size: 18, color: color ?? c.textMuted),
      style: MenuItemButton.styleFrom(
        minimumSize: const Size(200, 36),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      ),
      child: Text(
        label,
        style: TextStyle(color: color ?? c.text, fontWeight: FontWeight.w500),
      ),
    );

    return Container(
      height: 56,
      padding: const EdgeInsets.only(left: 8, right: 4),
      decoration: BoxDecoration(
        color: c.panel,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.border),
        boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 16, offset: Offset(0, 4))],
      ),
      child: Row(
        children: [
          Expanded(
            child: MouseRegion(
              cursor: onShowProfile == null ? MouseCursor.defer : SystemMouseCursors.click,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: onShowProfile == null ? null : (d) => onShowProfile!(d.globalPosition),
                child: Row(
                  children: [
                    Avatar(userId: userId, name: name, mxc: profile?.avatarUrl, size: 36, presence: c.online),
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
                          Text(
                            !verified
                                ? 'Session not verified'
                                : status == null
                                ? 'Online'
                                : statusLine(status!),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: verified ? c.textMuted : c.warning, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          MenuAnchor(
            alignmentOffset: const Offset(-160, 8),
            menuChildren: [
              if (!verified) item(Icons.verified_user_rounded, 'Verify this session', onVerify, color: c.warning),
              if (onEditProfile case final onEdit?) item(Icons.badge_outlined, 'Edit profile', onEdit),
              if (onSettings case final onSettings?) item(Icons.tune_rounded, 'Settings', onSettings),
              item(Icons.alternate_email_rounded, 'Copy user ID', () => Clipboard.setData(ClipboardData(text: userId))),
              item(Icons.logout_rounded, 'Log out', onLogout, color: c.mention),
            ],
            builder: (context, controller, _) => IconButton(
              tooltip: 'User settings',
              onPressed: () => controller.isOpen ? controller.close() : controller.open(),
              icon: Icon(Icons.settings_rounded, size: 20, color: c.textMuted),
            ),
          ),
        ],
      ),
    );
  }
}

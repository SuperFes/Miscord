import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of L
/// returned by `L.of(context)`.
///
/// Applications need to include `L.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: L.localizationsDelegates,
///   supportedLocales: L.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the L.supportedLocales
/// property.
abstract class L {
  L(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static L? of(BuildContext context) {
    return Localizations.of<L>(context, L);
  }

  static const LocalizationsDelegate<L> delegate = _LDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[Locale('en')];

  /// Settings → Language: following the language the system is set to.
  ///
  /// In en, this message translates to:
  /// **'The system\'s'**
  String get languageSystem;

  /// Settings: the page for the language Miscord is shown in.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get language;

  /// Settings: under Language.
  ///
  /// In en, this message translates to:
  /// **'The system\'s, or one you pick'**
  String get languageSubtitle;

  /// Settings → Language: under the list of languages.
  ///
  /// In en, this message translates to:
  /// **'Miscord\'s words are translated by the people who use it. Missing words show in English.'**
  String get languageHelp;

  /// Settings → Language: a button opening the translation site.
  ///
  /// In en, this message translates to:
  /// **'Help translate Miscord'**
  String get languageTranslate;

  /// In lib/src/screens/account_data.dart.
  ///
  /// In en, this message translates to:
  /// **'One file with your profile, your settings, the servers, rooms and direct messages you\'re in, the keys to your encrypted messages, and the messages themselves if you like. Bring it into another account, on any Matrix server, to pick up where you left off.'**
  String get oneFileWithYourProfileYour;

  /// In lib/src/screens/account_data.dart.
  ///
  /// In en, this message translates to:
  /// **'Include message keys'**
  String get includeMessageKeys;

  /// In lib/src/screens/account_data.dart.
  ///
  /// In en, this message translates to:
  /// **'So the other account can read your encrypted history'**
  String get soTheOtherAccountCanRead;

  /// In lib/src/screens/account_data.dart.
  ///
  /// In en, this message translates to:
  /// **'Keep your direct messages'**
  String get keepYourDirectMessages;

  /// In lib/src/screens/account_data.dart.
  ///
  /// In en, this message translates to:
  /// **'Keep channels\' messages too'**
  String get keepChannelsMessagesToo;

  /// In lib/src/screens/account_data.dart.
  ///
  /// In en, this message translates to:
  /// **'Passphrase to lock it with'**
  String get passphraseToLockItWith;

  /// In lib/src/screens/account_data.dart.
  ///
  /// In en, this message translates to:
  /// **'The passphrase again'**
  String get thePassphraseAgain;

  /// In lib/src/screens/account_data.dart.
  ///
  /// In en, this message translates to:
  /// **'Your export is ready.'**
  String get yourExportIsReady;

  /// In lib/src/screens/account_data.dart.
  ///
  /// In en, this message translates to:
  /// **'Save it'**
  String get saveIt;

  /// In lib/src/screens/account_data.dart.
  ///
  /// In en, this message translates to:
  /// **'From a file downloaded from another account. Your profile and settings come over, Miscord joins the servers and rooms it can by itself, and tells you who to ask about the rest.'**
  String get fromAFileDownloadedFromAnother;

  /// In lib/src/screens/account_data.dart.
  ///
  /// In en, this message translates to:
  /// **'Choose a file…'**
  String get chooseAFile;

  /// In lib/src/screens/account_data.dart.
  ///
  /// In en, this message translates to:
  /// **'Channels to keep'**
  String get channelsToKeep;

  /// In lib/src/screens/account_data.dart.
  ///
  /// In en, this message translates to:
  /// **'Their messages are saved as far back as the server has them. A busy channel can take a while.'**
  String get theirMessagesAreSavedAsFar;

  /// In lib/src/screens/account_data.dart.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// In lib/src/screens/account_data.dart.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get done;

  /// In lib/src/screens/account_data.dart.
  ///
  /// In en, this message translates to:
  /// **'Unlock your data'**
  String get unlockYourData;

  /// In lib/src/screens/account_data.dart.
  ///
  /// In en, this message translates to:
  /// **'The passphrase it was locked with'**
  String get thePassphraseItWasLockedWith;

  /// In lib/src/screens/account_data.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t: {errorText}'**
  String couldnt(Object errorText);

  /// In lib/src/screens/account_data.dart.
  ///
  /// In en, this message translates to:
  /// **'Ask back in'**
  String get askBackIn;

  /// In lib/src/screens/account_data.dart.
  ///
  /// In en, this message translates to:
  /// **'Message them'**
  String get messageThem;

  /// In lib/src/screens/account_data.dart.
  ///
  /// In en, this message translates to:
  /// **'Stop bringing it in?'**
  String get stopBringingItIn;

  /// In lib/src/screens/account_data.dart.
  ///
  /// In en, this message translates to:
  /// **'What\'s been brought in so far stays. The rest of the rooms you picked won\'t be, unless you open the export again.'**
  String get whatsBeenBroughtInSoFar;

  /// In lib/src/screens/account_data.dart.
  ///
  /// In en, this message translates to:
  /// **'Bring in your data'**
  String get bringInYourData;

  /// In lib/src/screens/account_data.dart.
  ///
  /// In en, this message translates to:
  /// **'Bring it in'**
  String get bringItIn;

  /// In lib/src/screens/account_data.dart.
  ///
  /// In en, this message translates to:
  /// **'From {who}, saved {when}.'**
  String fromSaved(Object who, Object when);

  /// In lib/src/screens/account_data.dart.
  ///
  /// In en, this message translates to:
  /// **'Rooms: {finished} of {total}'**
  String roomsOf(Object finished, Object total);

  /// In lib/src/screens/account_data.dart.
  ///
  /// In en, this message translates to:
  /// **'To read here, or keep as a web page. They stay the old account\'s: they can\'t be posted again from this one.'**
  String get toReadHereOrKeepAs;

  /// In lib/src/screens/account_data.dart.
  ///
  /// In en, this message translates to:
  /// **'Save as a web page'**
  String get saveAsAWebPage;

  /// In lib/src/screens/account_data.dart.
  ///
  /// In en, this message translates to:
  /// **'Private rooms and direct messages take an invite: the old account is a different person to them. Ask someone in each to invite you, or message the people you talked with from here.'**
  String get privateRoomsAndDirectMessagesTake;

  /// In lib/src/screens/archive_reader.dart.
  ///
  /// In en, this message translates to:
  /// **'Search these messages'**
  String get searchTheseMessages;

  /// In lib/src/screens/archive_reader.dart.
  ///
  /// In en, this message translates to:
  /// **'Only the later messages: the earlier ones weren\'t saved.'**
  String get onlyTheLaterMessagesTheEarlier;

  /// Part of a sentence, with the rest in bold beside it: After a message's text, small: it was changed after sending.
  ///
  /// In en, this message translates to:
  /// **' (edited)'**
  String get edited;

  /// In lib/src/screens/audit_log.dart.
  ///
  /// In en, this message translates to:
  /// **'Audit log'**
  String get auditLog;

  /// In lib/src/screens/audit_log.dart.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get refresh;

  /// In lib/src/screens/audit_log.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load the audit log: {error}'**
  String couldntLoadTheAuditLog(Object error);

  /// In lib/src/screens/audit_log.dart.
  ///
  /// In en, this message translates to:
  /// **'Nothing here yet.'**
  String get nothingHereYet;

  /// In lib/src/screens/audit_log.dart.
  ///
  /// In en, this message translates to:
  /// **'From the recent history of the server and the channels you\'re in.'**
  String get fromTheRecentHistoryOfThe;

  /// In lib/src/screens/channel_permissions.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save the permissions: {errorText}'**
  String couldntSaveThePermissions(Object errorText);

  /// In lib/src/screens/channel_permissions.dart.
  ///
  /// In en, this message translates to:
  /// **'Change what a role can do in this channel, over what it can do across the server. Matrix gives each person one power level here, so allowing something for a role allows it for the roles above it, and denying it denies the roles below.'**
  String get changeWhatARoleCanDo;

  /// In lib/src/screens/channel_permissions.dart.
  ///
  /// In en, this message translates to:
  /// **'You don\'t have permission to change this.'**
  String get youDontHavePermissionToChange;

  /// In lib/src/screens/channel_permissions.dart.
  ///
  /// In en, this message translates to:
  /// **'{roleName} can still {toLowerCase} here, because a role below it can.'**
  String canStillHereBecauseARole(Object roleName, Object toLowerCase);

  /// In lib/src/screens/channel_permissions.dart.
  ///
  /// In en, this message translates to:
  /// **'Permissions — {channelName}'**
  String permissions(Object channelName);

  /// In lib/src/screens/discover_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Discover'**
  String get discover;

  /// In lib/src/screens/discover_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Find your community on Matrix'**
  String get findYourCommunityOnMatrix;

  /// In lib/src/screens/discover_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'From gaming to music to learning, there\'s a place for you.'**
  String get fromGamingToMusicToLearning;

  /// In lib/src/screens/discover_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Explore communities'**
  String get exploreCommunities;

  /// In lib/src/screens/discover_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Browsing {own}'**
  String browsing(Object own);

  /// In lib/src/screens/discover_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Browse another homeserver\'s directory'**
  String get browseAnotherHomeserversDirectory;

  /// In lib/src/screens/discover_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load {own}\'s directory: {errorText}'**
  String couldntLoadSDirectory(Object own, Object errorText);

  /// In lib/src/screens/discover_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get tryAgain;

  /// In lib/src/screens/discover_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Servers show up when their admins list them in {own}\'s directory. Try another homeserver, like matrix.org.'**
  String serversShowUpWhenTheirAdmins(Object own);

  /// In lib/src/screens/discover_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Browse a homeserver'**
  String get browseAHomeserver;

  /// In lib/src/screens/discover_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Browse'**
  String get browse;

  /// In lib/src/screens/emoji_manager.dart.
  ///
  /// In en, this message translates to:
  /// **'{which} {kinds}, which Miscord shows but some other Matrix apps don\'t. A WebP copy shows everywhere; one that moves keeps only its first frame.'**
  String whichMiscordShowsButSomeOther(Object which, Object kinds);

  /// In lib/src/screens/emoji_manager.dart.
  ///
  /// In en, this message translates to:
  /// **'Keep as it is'**
  String get keepAsItIs;

  /// In lib/src/screens/emoji_manager.dart.
  ///
  /// In en, this message translates to:
  /// **'Add \"{packName}\"?'**
  String add(Object packName);

  /// In lib/src/screens/emoji_manager.dart.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get add2;

  /// In lib/src/screens/emoji_manager.dart.
  ///
  /// In en, this message translates to:
  /// **'Rename :{shortcode}:'**
  String rename(Object shortcode);

  /// In lib/src/screens/emoji_manager.dart.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get name;

  /// In lib/src/screens/emoji_manager.dart.
  ///
  /// In en, this message translates to:
  /// **'Rename the pack'**
  String get renameThePack;

  /// In lib/src/screens/emoji_manager.dart.
  ///
  /// In en, this message translates to:
  /// **'Remove :{shortcode}:?'**
  String remove(Object shortcode);

  /// In lib/src/screens/emoji_manager.dart.
  ///
  /// In en, this message translates to:
  /// **'Messages that already use it keep showing it.'**
  String get messagesThatAlreadyUseItKeep;

  /// In lib/src/screens/emoji_manager.dart.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get remove2;

  /// In lib/src/screens/emoji_manager.dart.
  ///
  /// In en, this message translates to:
  /// **'Only people with permission to manage the server can change these.'**
  String get onlyPeopleWithPermissionToManage;

  /// In lib/src/screens/emoji_manager.dart.
  ///
  /// In en, this message translates to:
  /// **'No emoji yet'**
  String get noEmojiYet;

  /// In lib/src/screens/emoji_manager.dart.
  ///
  /// In en, this message translates to:
  /// **'Upload a picture to make the first one.'**
  String get uploadAPictureToMakeThe;

  /// In lib/src/screens/emoji_manager.dart.
  ///
  /// In en, this message translates to:
  /// **'Find packs'**
  String get findPacks;

  /// In lib/src/screens/emoji_manager.dart.
  ///
  /// In en, this message translates to:
  /// **'Upload'**
  String get upload;

  /// In lib/src/screens/emoji_manager.dart.
  ///
  /// In en, this message translates to:
  /// **'Pack options'**
  String get packOptions;

  /// In lib/src/screens/emoji_manager.dart.
  ///
  /// In en, this message translates to:
  /// **'Rename pack'**
  String get renamePack;

  /// In lib/src/screens/emoji_manager.dart.
  ///
  /// In en, this message translates to:
  /// **'Change icon'**
  String get changeIcon;

  /// In lib/src/screens/emoji_manager.dart.
  ///
  /// In en, this message translates to:
  /// **'Remove icon'**
  String get removeIcon;

  /// In lib/src/screens/emoji_manager.dart.
  ///
  /// In en, this message translates to:
  /// **'Use in all your rooms'**
  String get useInAllYourRooms;

  /// In lib/src/screens/emoji_manager.dart.
  ///
  /// In en, this message translates to:
  /// **'Only for you: these show in your picker everywhere, not just in this server.'**
  String get onlyForYouTheseShowIn;

  /// In lib/src/screens/emoji_manager.dart.
  ///
  /// In en, this message translates to:
  /// **'Remove :{shortcode}:'**
  String remove3(Object shortcode);

  /// In lib/src/screens/emoji_manager.dart.
  ///
  /// In en, this message translates to:
  /// **'Add emoji'**
  String get addEmoji;

  /// In lib/src/screens/emoji_manager.dart.
  ///
  /// In en, this message translates to:
  /// **'Crop or turn'**
  String get cropOrTurn;

  /// In lib/src/screens/emoji_manager.dart.
  ///
  /// In en, this message translates to:
  /// **'Emoji'**
  String get emoji;

  /// In lib/src/screens/emoji_manager.dart.
  ///
  /// In en, this message translates to:
  /// **'Add {filesLength} emoji'**
  String addEmoji2(Object filesLength);

  /// In lib/src/screens/emoji_manager.dart.
  ///
  /// In en, this message translates to:
  /// **'A new pack'**
  String get aNewPack;

  /// In lib/src/screens/emoji_manager.dart.
  ///
  /// In en, this message translates to:
  /// **'Pack name'**
  String get packName;

  /// In lib/src/screens/emoji_manager.dart.
  ///
  /// In en, this message translates to:
  /// **'Add {filesLength}'**
  String add3(Object filesLength);

  /// In lib/src/screens/emoji_manager.dart.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// In lib/src/screens/handover.dart.
  ///
  /// In en, this message translates to:
  /// **'With this account still signed in: it asks your new account into each server, channel and direct message it\'s in, and can give it your roles. The people there see the invite.'**
  String get withThisAccountStillSignedIn;

  /// In lib/src/screens/handover.dart.
  ///
  /// In en, this message translates to:
  /// **'Your new account'**
  String get yourNewAccount;

  /// In lib/src/screens/handover.dart.
  ///
  /// In en, this message translates to:
  /// **'Choose what to move…'**
  String get chooseWhatToMove;

  /// In lib/src/screens/handover.dart.
  ///
  /// In en, this message translates to:
  /// **'Stop moving?'**
  String get stopMoving;

  /// In lib/src/screens/handover.dart.
  ///
  /// In en, this message translates to:
  /// **'Rooms already handed on stay so. The rest stay with this account; you can move them later.'**
  String get roomsAlreadyHandedOnStaySo;

  /// In lib/src/screens/handover.dart.
  ///
  /// In en, this message translates to:
  /// **'Move to another account'**
  String get moveToAnotherAccount;

  /// In lib/src/screens/handover.dart.
  ///
  /// In en, this message translates to:
  /// **'Move'**
  String get move;

  /// In lib/src/screens/handover.dart.
  ///
  /// In en, this message translates to:
  /// **'From {ownUserId} to {to}. Each place gets an invite saying you\'re moving, which the people there can see. Nothing is left: this account stays where it is until you leave.'**
  String fromToEachPlaceGetsAn(Object ownUserId, Object to);

  /// In lib/src/screens/handover.dart.
  ///
  /// In en, this message translates to:
  /// **'Give it your roles and power'**
  String get giveItYourRolesAndPower;

  /// In lib/src/screens/handover.dart.
  ///
  /// In en, this message translates to:
  /// **'Where you can: the level you have in each place, and your roles in each server. Once it\'s level with you, this account can\'t take that back.'**
  String get whereYouCanTheLevelYou;

  /// In lib/src/screens/handover.dart.
  ///
  /// In en, this message translates to:
  /// **'This account isn\'t in anything yet.'**
  String get thisAccountIsntInAnythingYet;

  /// In lib/src/screens/handover.dart.
  ///
  /// In en, this message translates to:
  /// **'Now open {to} (switch to it, or sign in to it) and accept the invites. In Settings → Your data there, they can all be accepted at once.'**
  String nowOpenSwitchToItOr(Object to);

  /// In lib/src/screens/home_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Leave {name}'**
  String leave(Object name);

  /// In lib/src/screens/home_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Asking to join…'**
  String get askingToJoin;

  /// In lib/src/screens/home_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t open {room}'**
  String couldntOpen(Object room);

  /// In lib/src/screens/home_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t find a call in {asked}'**
  String couldntFindACallIn(Object asked);

  /// In lib/src/screens/home_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t join from your Discord link: {errorText}'**
  String couldntJoinFromYourDiscordLink(Object errorText);

  /// In lib/src/screens/home_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Delete channel'**
  String get deleteChannel;

  /// In lib/src/screens/home_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to delete {name}? Everyone you outrank is taken out of it and it closes for good, so it\'s gone for them too.'**
  String areYouSureYouWantTo(Object name);

  /// In lib/src/screens/home_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Delete category'**
  String get deleteCategory;

  /// In lib/src/screens/home_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Leave \'{name}\''**
  String leave2(Object name);

  /// In lib/src/screens/home_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to leave {name}? You\'ll need a new invite, or its link, to come back.'**
  String areYouSureYouWantTo2(Object name);

  /// In lib/src/screens/home_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Leave server'**
  String get leaveServer;

  /// In lib/src/screens/home_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Pick a channel to start chatting'**
  String get pickAChannelToStartChatting;

  /// In lib/src/screens/home_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Reconnecting…'**
  String get reconnecting;

  /// In lib/src/screens/home_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Sync stopped: {message}'**
  String syncStopped(Object message);

  /// In lib/src/screens/invite_view.dart.
  ///
  /// In en, this message translates to:
  /// **'Decline'**
  String get decline;

  /// In lib/src/screens/invite_view.dart.
  ///
  /// In en, this message translates to:
  /// **'Report as spam'**
  String get reportAsSpam;

  /// In lib/src/screens/invite_view.dart.
  ///
  /// In en, this message translates to:
  /// **'Joining also joins the server\'s suggested channels.'**
  String get joiningAlsoJoinsTheServersSuggested;

  /// In lib/src/screens/invite_view.dart.
  ///
  /// In en, this message translates to:
  /// **'Report as spam?'**
  String get reportAsSpam2;

  /// In lib/src/screens/invite_view.dart.
  ///
  /// In en, this message translates to:
  /// **'Your homeserver\'s admins hear of it, and the request goes, its sender blocked.'**
  String get yourHomeserversAdminsHearOfIt;

  /// In lib/src/screens/invite_view.dart.
  ///
  /// In en, this message translates to:
  /// **'Why (optional)'**
  String get whyOptional;

  /// In lib/src/screens/invite_view.dart.
  ///
  /// In en, this message translates to:
  /// **'Report'**
  String get report;

  /// In lib/src/screens/linked_accounts.dart.
  ///
  /// In en, this message translates to:
  /// **'LINKED ACCOUNTS'**
  String get linkedAccounts;

  /// In lib/src/screens/linked_accounts.dart.
  ///
  /// In en, this message translates to:
  /// **'Show that accounts are the same person. Each one you pick shows the others on its profile, signed with a key kept on this device, and a new account can ask back into the old one\'s direct messages. An account you leave off shows nothing that ties it to the others.'**
  String get showThatAccountsAreTheSame;

  /// In lib/src/screens/login_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Sign in with your Matrix account'**
  String get signInWithYourMatrixAccount;

  /// In lib/src/screens/login_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get back;

  /// In lib/src/screens/login_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Homeserver'**
  String get homeserver;

  /// On the sign-in screen, beside the servers offered with a tap: type another Matrix server
  ///
  /// In en, this message translates to:
  /// **'Other…'**
  String get otherServer;

  /// In lib/src/screens/login_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get continueLabel;

  /// In lib/src/screens/login_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'{hostOf} signs you in on its own page. Your password never passes through Miscord.'**
  String signsYouInOnItsOwn(Object hostOf);

  /// In lib/src/screens/login_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Sign in with a QR code'**
  String get signInWithAQrCode;

  /// In lib/src/screens/login_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Use a password instead'**
  String get useAPasswordInstead;

  /// In lib/src/screens/login_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Username'**
  String get username;

  /// In lib/src/screens/login_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get password;

  /// In lib/src/screens/login_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Log In'**
  String get logIn;

  /// In lib/src/screens/login_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Sign in with the browser instead'**
  String get signInWithTheBrowserInstead;

  /// In lib/src/screens/login_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'{hostOf} offers no way to sign in that Miscord knows.'**
  String offersNoWayToSignIn(Object hostOf);

  /// In lib/src/screens/login_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Create an account'**
  String get createAnAccount;

  /// In lib/src/screens/login_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Proxy'**
  String get proxy;

  /// In lib/src/screens/login_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Back to signing in'**
  String get backToSigningIn;

  /// In lib/src/screens/login_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'I agree to {host}\'s'**
  String iAgreeToS(Object host);

  /// In lib/src/screens/login_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Create account'**
  String get createAccount;

  /// In lib/src/screens/login_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Finish signing in in your browser'**
  String get finishSigningInInYourBrowser;

  /// In lib/src/screens/login_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Miscord carries on once {hostOf} sends you back here.'**
  String miscordCarriesOnOnceSendsYou(Object hostOf);

  /// In lib/src/screens/login_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Open the browser again'**
  String get openTheBrowserAgain;

  /// In lib/src/screens/message_header_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Message header'**
  String get messageHeader;

  /// In lib/src/screens/message_header_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Reset'**
  String get reset;

  /// In lib/src/screens/message_header_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Clock'**
  String get clock;

  /// In lib/src/screens/message_header_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Seconds'**
  String get seconds;

  /// In lib/src/screens/message_header_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Move up'**
  String get moveUp;

  /// In lib/src/screens/message_header_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Move down'**
  String get moveDown;

  /// In lib/src/screens/message_header_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Drag to move'**
  String get dragToMove;

  /// In lib/src/screens/message_header_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Move to the start'**
  String get moveToTheStart;

  /// In lib/src/screens/message_header_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Move to the end'**
  String get moveToTheEnd;

  /// In lib/src/screens/message_header_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Always shown'**
  String get alwaysShown;

  /// In lib/src/screens/pack_browser.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t look for packs: {errorText}'**
  String couldntLookForPacks(Object errorText);

  /// In lib/src/screens/pack_browser.dart.
  ///
  /// In en, this message translates to:
  /// **'Emoji and sticker packs from your servers and rooms. Use one in all your rooms, or copy it to your own emoji or a server you run. Packs made in Element, Cinny or FluffyChat work too.'**
  String get emojiAndStickerPacksFromYour;

  /// In lib/src/screens/pack_browser.dart.
  ///
  /// In en, this message translates to:
  /// **'Paste a room\'s link or address to see its packs'**
  String get pasteARoomsLinkOrAddress;

  /// In lib/src/screens/pack_browser.dart.
  ///
  /// In en, this message translates to:
  /// **'Look'**
  String get look;

  /// In lib/src/screens/pack_browser.dart.
  ///
  /// In en, this message translates to:
  /// **'Search packs and emoji'**
  String get searchPacksAndEmoji;

  /// In lib/src/screens/pack_browser.dart.
  ///
  /// In en, this message translates to:
  /// **'Emoji packs'**
  String get emojiPacks;

  /// In lib/src/screens/pack_browser.dart.
  ///
  /// In en, this message translates to:
  /// **'In your picker in every room'**
  String get inYourPickerInEveryRoom;

  /// In lib/src/screens/pack_browser.dart.
  ///
  /// In en, this message translates to:
  /// **'Add to a server'**
  String get addToAServer;

  /// In lib/src/screens/pack_browser.dart.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get close;

  /// In lib/src/screens/pack_browser.dart.
  ///
  /// In en, this message translates to:
  /// **'Use in all my rooms'**
  String get useInAllMyRooms;

  /// In lib/src/screens/pack_browser.dart.
  ///
  /// In en, this message translates to:
  /// **'Only for you, and nothing is copied: it stays {roomName}\'s.'**
  String onlyForYouAndNothingIs(Object roomName);

  /// In lib/src/screens/pack_browser.dart.
  ///
  /// In en, this message translates to:
  /// **'See the whole pack ({imagesLength})'**
  String seeTheWholePack(Object imagesLength);

  /// In lib/src/screens/profile_editor.dart.
  ///
  /// In en, this message translates to:
  /// **'PREVIEW'**
  String get preview;

  /// In lib/src/screens/profile_editor.dart.
  ///
  /// In en, this message translates to:
  /// **'Profile'**
  String get profile;

  /// In lib/src/screens/profile_editor.dart.
  ///
  /// In en, this message translates to:
  /// **'Your homeserver doesn\'t support extended profiles yet, so only your name and avatar can be changed.'**
  String get yourHomeserverDoesntSupportExtendedProfiles;

  /// In lib/src/screens/profile_editor.dart.
  ///
  /// In en, this message translates to:
  /// **'Status emoji'**
  String get statusEmoji;

  /// In lib/src/screens/profile_editor.dart.
  ///
  /// In en, this message translates to:
  /// **'Clear status'**
  String get clearStatus;

  /// In lib/src/screens/profile_editor.dart.
  ///
  /// In en, this message translates to:
  /// **'Clear after'**
  String get clearAfter;

  /// In lib/src/screens/profile_editor.dart.
  ///
  /// In en, this message translates to:
  /// **'Show my local time'**
  String get showMyLocalTime;

  /// In lib/src/screens/profile_editor.dart.
  ///
  /// In en, this message translates to:
  /// **'Puts this device\'s time zone on your profile, so people can see what time it is for you. It follows you as you travel.'**
  String get putsThisDevicesTimeZoneOn;

  /// In lib/src/screens/profile_editor.dart.
  ///
  /// In en, this message translates to:
  /// **'Discard your changes?'**
  String get discardYourChanges;

  /// In lib/src/screens/profile_editor.dart.
  ///
  /// In en, this message translates to:
  /// **'You haven\'t saved them, and they\'ll be lost.'**
  String get youHaventSavedThemAndTheyll;

  /// In lib/src/screens/profile_editor.dart.
  ///
  /// In en, this message translates to:
  /// **'Keep editing'**
  String get keepEditing;

  /// In lib/src/screens/profile_editor.dart.
  ///
  /// In en, this message translates to:
  /// **'Discard'**
  String get discard;

  /// In lib/src/screens/profile_editor.dart.
  ///
  /// In en, this message translates to:
  /// **'Careful, you have unsaved changes!'**
  String get carefulYouHaveUnsavedChanges;

  /// In lib/src/screens/profile_editor.dart.
  ///
  /// In en, this message translates to:
  /// **'Save changes'**
  String get saveChanges;

  /// In lib/src/screens/qr_login_dialog.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t sign in this way: {error}'**
  String couldntSignInThisWay(Object error);

  /// In lib/src/screens/reauth_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Sign in again'**
  String get signInAgain;

  /// In lib/src/screens/reauth_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Your homeserver ended this session. Enter the password for {userId} to carry on: this device keeps its messages and encryption keys.'**
  String yourHomeserverEndedThisSessionEnter(Object userId);

  /// In lib/src/screens/reauth_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get signIn;

  /// In lib/src/screens/reauth_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Sign out instead'**
  String get signOutInstead;

  /// In lib/src/screens/roles_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Use roles to group the server\'s members and give them permissions. A private channel can be opened to a role, so everyone with it can see it.'**
  String get useRolesToGroupTheServers;

  /// In lib/src/screens/roles_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Default permissions for every member'**
  String get defaultPermissionsForEveryMember;

  /// In lib/src/screens/roles_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Create role'**
  String get createRole;

  /// In lib/src/screens/roles_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'No roles yet.'**
  String get noRolesYet;

  /// In lib/src/screens/roles_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Drag to order them: higher roles come first in the member list, and a role can do anything the roles below it can.'**
  String get dragToOrderThemHigherRoles;

  /// In lib/src/screens/roles_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Roles'**
  String get roles;

  /// In lib/src/screens/roles_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Moderator'**
  String get moderator;

  /// In lib/src/screens/roles_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Create'**
  String get create;

  /// In lib/src/screens/roles_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save the role: {errorText}'**
  String couldntSaveTheRole(Object errorText);

  /// In lib/src/screens/roles_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Add members to {savedName}'**
  String addMembersTo(Object savedName);

  /// In lib/src/screens/roles_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Delete {savedName}?'**
  String delete(Object savedName);

  /// In lib/src/screens/roles_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Everyone with it loses it, and private channels it opened stay open only to the people and roles added to them.'**
  String get everyoneWithItLosesItAnd;

  /// In lib/src/screens/roles_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get delete2;

  /// In lib/src/screens/roles_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Members take the colour of their highest role that has one.'**
  String get membersTakeTheColourOfTheir;

  /// In lib/src/screens/roles_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Allow anyone to @mention this role'**
  String get allowAnyoneToMentionThisRole;

  /// In lib/src/screens/roles_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Mentioning it notifies everyone who has it. People who can mention @room can mention any role.'**
  String get mentioningItNotifiesEveryoneWhoHas;

  /// In lib/src/screens/roles_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Add members'**
  String get addMembers;

  /// In lib/src/screens/roles_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Nobody has this role yet.'**
  String get nobodyHasThisRoleYet;

  /// In lib/src/screens/roles_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Delete role'**
  String get deleteRole;

  /// In lib/src/screens/roles_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Remove from role'**
  String get removeFromRole;

  /// In lib/src/screens/roles_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Search members'**
  String get searchMembers;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Upgrade the {what}'**
  String upgradeThe(Object what);

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Upgrade'**
  String get upgrade;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Overview'**
  String get overview;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Join new members to this channel'**
  String get joinNewMembersToThisChannel;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Newcomers are in it as soon as they join the server. Turned off, it waits in the channel list for them to join themselves. The welcome channel is always joined.'**
  String get newcomersAreInItAsSoon;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Age-restricted channel'**
  String get ageRestrictedChannel;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'For adults: members say they\'re 18 or over before it opens the first time, and its pictures and videos are blurred till tapped. Shown in Miscord; other Matrix apps don\'t know the mark.'**
  String get forAdultsMembersSayTheyre18;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'No category'**
  String get noCategory;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'It goes at the bottom of the category. Drag it in the channel list to put it somewhere else.'**
  String get itGoesAtTheBottomOf;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Roles that can see it'**
  String get rolesThatCanSeeIt;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Everyone with these roles is let in, and anyone given one later.'**
  String get everyoneWithTheseRolesIsLet;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Role permissions'**
  String get rolePermissions;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'What each role can do here: who can post, react, mention @room and manage messages'**
  String get whatEachRoleCanDoHere;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Link previews'**
  String get linkPreviews;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Show what linked pages are about, for everyone whose settings allow it here. Anyone can still choose for themselves from the channel\'s menu.'**
  String get showWhatLinkedPagesAreAbout;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Background'**
  String get background;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'A picture behind the channel\'s messages, for everyone in Miscord. Anyone can set their own instead from the channel\'s menu, or turn them off in Settings → Appearance.'**
  String get aPictureBehindTheChannelsMessages;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'How long everyone waits between messages, unless they can manage messages. Miscord holds it; other Matrix apps don\'t know of it.'**
  String get howLongEveryoneWaitsBetweenMessages;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Announcement channel'**
  String get announcementChannel;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Only roles allowed to post here can, under Role permissions; everyone else reads.'**
  String get onlyRolesAllowedToPostHere;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'A line under the server\'s name on its invites and guide.'**
  String get aLineUnderTheServersName;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'What the server is about, in a line'**
  String get whatTheServerIsAboutIn;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Behind the server\'s guide, and its invites and links when anyone can read the server (Matrix shows others nothing more of a server they aren\'t in).'**
  String get behindTheServersGuideAndIts;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Tints the server\'s channel list for everyone using Miscord.'**
  String get tintsTheServersChannelListFor;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Up to {tagMax} letters members can wear beside their name everywhere, with a badge in the server\'s colours. Clear the letters to remove it.'**
  String upToLettersMembersCanWear(Object tagMax);

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Only people invited'**
  String get onlyPeopleInvited;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Members invite whoever they like; nobody else gets in'**
  String get membersInviteWhoeverTheyLikeNobody;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Anyone can ask to join'**
  String get anyoneCanAskToJoin;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'People with the link ask, and anyone who can invite lets them in'**
  String get peopleWithTheLinkAskAnd;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Anyone with the link'**
  String get anyoneWithTheLink;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'The server\'s link or address is all anyone needs'**
  String get theServersLinkOrAddressIs;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Show in Discover'**
  String get showInDiscover;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'The first channel'**
  String get theFirstChannel;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Where people land when they join, even if it isn\'t one everyone joins.'**
  String get wherePeopleLandWhenTheyJoin;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Each member\'s own default'**
  String get eachMembersOwnDefault;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'All messages'**
  String get allMessages;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Only @mentions'**
  String get onlyMentions;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'What the server\'s channels notify members for until they choose for themselves. Busy servers are quieter on mentions only.'**
  String get whatTheServersChannelsNotifyMembers;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Group members, give them permissions and open private channels to them'**
  String get groupMembersGiveThemPermissionsAnd;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Bans'**
  String get bans;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'People banned from the server, and lifting a ban'**
  String get peopleBannedFromTheServerAnd;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'AutoMod and join gate'**
  String get automodAndJoinGate;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Blocked words, links, invites and mass mentions; newcomers agree to the rules before posting'**
  String get blockedWordsLinksInvitesAndMass;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Lockdown'**
  String get lockdown;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'During a raid: nobody new joins, and newcomers can\'t post until it\'s lifted'**
  String get duringARaidNobodyNewJoins;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Moving from Discord'**
  String get movingFromDiscord;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Who has come over, telling everyone how, and making Discord\'s side read only'**
  String get whoHasComeOverTellingEveryone;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Bots'**
  String get bots;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Who kicked, banned, deleted messages and changed roles and settings'**
  String get whoKickedBannedDeletedMessagesAnd;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Emoji and stickers'**
  String get emojiAndStickers;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Transfer ownership'**
  String get transferOwnership;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Make someone else an owner of the server, and step down if you like'**
  String get makeSomeoneElseAnOwnerOf;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Upgrade to room version {version}'**
  String upgradeToRoomVersion(Object version);

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'It\'s on version {version}; your homeserver makes new rooms on {version2}.'**
  String itsOnVersionYourHomeserverMakes(Object version, Object version2);

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t transfer ownership: {errorText}'**
  String couldntTransferOwnership(Object errorText);

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'We recommend an image of at least 512×512.'**
  String get weRecommendAnImageOfAt;

  /// In lib/src/screens/server_guide.dart.
  ///
  /// In en, this message translates to:
  /// **'Edit guide'**
  String get editGuide;

  /// In lib/src/screens/server_guide.dart.
  ///
  /// In en, this message translates to:
  /// **'No guide yet'**
  String get noGuideYet;

  /// In lib/src/screens/server_guide.dart.
  ///
  /// In en, this message translates to:
  /// **'A guide welcomes newcomers with the server\'s rules and the channels to start in.'**
  String get aGuideWelcomesNewcomersWithThe;

  /// In lib/src/screens/server_guide.dart.
  ///
  /// In en, this message translates to:
  /// **'Set up the guide'**
  String get setUpTheGuide;

  /// In lib/src/screens/server_guide.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save the guide: {errorText}'**
  String couldntSaveTheGuide(Object errorText);

  /// In lib/src/screens/server_guide.dart.
  ///
  /// In en, this message translates to:
  /// **'Server guide'**
  String get serverGuide;

  /// In lib/src/screens/server_guide.dart.
  ///
  /// In en, this message translates to:
  /// **'Welcome! Here\'s how things work around here…'**
  String get welcomeHeresHowThingsWorkAround;

  /// In lib/src/screens/server_guide.dart.
  ///
  /// In en, this message translates to:
  /// **'A rule'**
  String get aRule;

  /// In lib/src/screens/server_guide.dart.
  ///
  /// In en, this message translates to:
  /// **'Remove rule'**
  String get removeRule;

  /// In lib/src/screens/server_guide.dart.
  ///
  /// In en, this message translates to:
  /// **'Add rule'**
  String get addRule;

  /// In lib/src/screens/sessions_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Sign out'**
  String get signOut;

  /// In lib/src/screens/sessions_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Sessions'**
  String get sessions;

  /// In lib/src/screens/sessions_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Everywhere your account is signed in. Verified sessions can read your encrypted messages; sign out any you don\'t recognise.'**
  String get everywhereYourAccountIsSignedIn;

  /// In lib/src/screens/sessions_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load your sessions: {errorText}'**
  String couldntLoadYourSessions(Object errorText);

  /// In lib/src/screens/sessions_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'You\'re not signed in anywhere else.'**
  String get youreNotSignedInAnywhereElse;

  /// In lib/src/screens/sessions_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Sign out of all other sessions'**
  String get signOutOfAllOtherSessions;

  /// In lib/src/screens/sessions_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Link a new device'**
  String get linkANewDevice;

  /// In lib/src/screens/sessions_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Sign in on a phone or computer by scanning a code, already verified.'**
  String get signInOnAPhoneOr;

  /// In lib/src/screens/sessions_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Sessions on your account page'**
  String get sessionsOnYourAccountPage;

  /// In lib/src/screens/sessions_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Your homeserver signs sessions out there, in the browser.'**
  String get yourHomeserverSignsSessionsOutThere;

  /// In lib/src/screens/sessions_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Session options'**
  String get sessionOptions;

  /// In lib/src/screens/sessions_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get rename2;

  /// In lib/src/screens/sessions_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Rename session'**
  String get renameSession;

  /// In lib/src/screens/sessions_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Everyone checking your keys can see this name.'**
  String get everyoneCheckingYourKeysCanSee;

  /// In lib/src/screens/sessions_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Confirm it\'s you'**
  String get confirmItsYou;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settings;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'All accounts\' direct messages together'**
  String get allAccountsDirectMessagesTogether;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Each account\'s conversations in one list, marked with whose they are. Opening one switches to its account.'**
  String get eachAccountsConversationsInOneList;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Name, avatar, banner, accent colour, status and about me'**
  String get nameAvatarBannerAccentColourStatus;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Your emoji'**
  String get yourEmoji;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Custom emoji and stickers you can use in every room'**
  String get customEmojiAndStickersYouCan;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Activity'**
  String get activity;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Share what you\'re listening to and playing, and scrobble it'**
  String get shareWhatYoureListeningToAnd;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Account & security'**
  String get accountSecurity;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Where you\'re signed in, secure backup, your data, email and password'**
  String get whereYoureSignedInSecureBackup;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Where you\'re signed in: verify, rename or sign out'**
  String get whereYoureSignedInVerifyRename;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Secure backup'**
  String get secureBackup;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Your data'**
  String get yourData;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Download it, bring it in, or move to another account'**
  String get downloadItBringItInOr;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get appearance;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Theme, accent colour, app icon, shapes, chat font and accessibility'**
  String get themeAccentColourAppIconShapes;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Notifications'**
  String get notifications;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'How they arrive while Miscord is closed, defaults, keywords and quiet hours'**
  String get howTheyArriveWhileMiscordIs;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Privacy'**
  String get privacy;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Typing, read receipts and link previews'**
  String get typingReadReceiptsAndLinkPreviews;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'A SOCKS or HTTP proxy, or Tor, for networks that block Matrix'**
  String get aSocksOrHttpProxyOr;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Voice & Video'**
  String get voiceVideo;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Microphone, speakers and camera, volumes, mic test and noise suppression'**
  String get microphoneSpeakersAndCameraVolumesMic;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Startup & tray'**
  String get startupTray;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Opening Miscord when you log in, and keeping it in the system tray'**
  String get openingMiscordWhenYouLogIn;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Desktop'**
  String get desktop;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Scripts and shortcuts, phone calls, staying awake and Do Not Disturb'**
  String get scriptsAndShortcutsPhoneCallsStaying;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Messages'**
  String get messages;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Troubleshooting'**
  String get troubleshooting;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'The log, to send along when something goes wrong'**
  String get theLogToSendAlongWhen;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get about;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Version, source code, release notes and open-source licences'**
  String get versionSourceCodeReleaseNotesAnd;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t change it: {errorText}'**
  String couldntChangeIt(Object errorText);

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Choose what notifies you per channel, DM or server from its menu: right-click it, or long-press on a phone. Those choices are saved to your account, so other Matrix apps follow them too.'**
  String get chooseWhatNotifiesYouPerChannel;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Distributor'**
  String get distributor;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Calls ring as a pop-up notification rather than full screen over the lock screen: Android hasn\'t allowed Miscord full-screen notifications.'**
  String get callsRingAsAPopUp;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Allow full-screen calls'**
  String get allowFullScreenCalls;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'For conversations you haven\'t chosen a level for.'**
  String get forConversationsYouHaventChosenA;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Whether each message alerts, or a conversation\'s notification updates quietly once it\'s up. Mentions always get through. Servers and channels can have their own, from their menus.'**
  String get whetherEachMessageAlertsOrA;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Messages with these words notify you even where only @mentions do.'**
  String get messagesWithTheseWordsNotifyYou;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Add a keyword'**
  String get addAKeyword;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'People and conversations that always notify you: even muted, in quiet hours, paused or set to Do Not Disturb, and every message. Your homeserver pushes them to all your devices, and other Matrix apps let them through too.'**
  String get peopleAndConversationsThatAlwaysNotify;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Nobody yet. Make someone a VIP from their profile or the member list, or a channel or DM from its menu.'**
  String get nobodyYetMakeSomeoneAVip;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Quiet while I\'m at the computer'**
  String get quietWhileImAtTheComputer;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Notifications here, while Miscord is closed, don\'t make a sound when you were just active somewhere else. Needs your homeserver to share presence.'**
  String get notificationsHereWhileMiscordIsClosed;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'What notifications show'**
  String get whatNotificationsShow;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'For screens others can see. Kept on this device.'**
  String get forScreensOthersCanSeeKept;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Keep messages off the lock screen'**
  String get keepMessagesOffTheLockScreen;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'They still sound, and show once your phone\'s unlocked.'**
  String get theyStillSoundAndShowOnce;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'To hide them on the lock screen, set Show Previews to When Unlocked in iOS Settings → Notifications → Miscord.'**
  String get toHideThemOnTheLock;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Quiet hours'**
  String get quietHours;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'No notifications on this device between these times. Unread counts carry on.'**
  String get noNotificationsOnThisDeviceBetween;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'From'**
  String get from;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Sync with desktop'**
  String get syncWithDesktop;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Add theme file'**
  String get addThemeFile;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Open themes folder'**
  String get openThemesFolder;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Reload themes'**
  String get reloadThemes;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'The theme\'s'**
  String get theThemes;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Your desktop\'s'**
  String get yourDesktops;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Your own'**
  String get yourOwn;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Message display'**
  String get messageDisplay;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Cozy'**
  String get cozy;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Compact'**
  String get compact;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Chat font'**
  String get chatFont;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Chat text size'**
  String get chatTextSize;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Space between message groups'**
  String get spaceBetweenMessageGroups;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Saturation'**
  String get saturation;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Reduce motion'**
  String get reduceMotion;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Message effects'**
  String get messageEffects;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Confetti, snow and the rest play over the room as a message with them comes in, as sent with /confetti or a 🎉. Never while motion is reduced.'**
  String get confettiSnowAndTheRestPlay;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Channel backgrounds'**
  String get channelBackgrounds;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Window title'**
  String get windowTitle;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'What Miscord\'s title says in Alt-Tab, the taskbar and window lists. \"Miscord\" always ends it.'**
  String get whatTheWindowsTitleSays;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Unread count'**
  String get titleUnreadCount;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Channel'**
  String get titleChannel;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Server'**
  String get titleServer;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Call you\'re in'**
  String get titleCall;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Account, with more than one'**
  String get titleAccount;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Pictures behind channels\' messages: set by a server\'s admins, or by you from a channel\'s menu.'**
  String get picturesBehindChannelsMessagesSetBy;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Reddit app ID'**
  String get redditAppId;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Imgur Client ID'**
  String get imgurClientId;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Unblock'**
  String get unblock;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'There\'s no system tray here, so closing the window quits Miscord. On GNOME, the AppIndicator extension adds one.'**
  String get theresNoSystemTrayHereSo;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Send smaller pictures'**
  String get sendSmallerPictures;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Big photos go as a smaller copy, at most 2048 pixels across, and without what\'s stored in them, such as where they were taken. Animated pictures stay as they are.'**
  String get bigPhotosGoAsASmaller;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Not chosen yet: Miscord asks on your first download.'**
  String get notChosenYetMiscordAsksOn;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Pick another folder'**
  String get pickAnotherFolder;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'System language'**
  String get systemLanguage;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t read the log: {errorText}'**
  String couldntReadTheLog(Object errorText);

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Miscord keeps a log of what it does, without your messages. If something goes wrong, sending it along helps find out why.'**
  String get miscordKeepsALogOfWhat;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Send in a message'**
  String get sendInAMessage;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get share;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Open folder'**
  String get openFolder;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Path copied'**
  String get pathCopied;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Copy path'**
  String get copyPath;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Account'**
  String get account;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Email and password, on your homeserver\'s page'**
  String get emailAndPasswordOnYourHomeservers;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Finish on your account page. Miscord signs out once it\'s done.'**
  String get finishOnYourAccountPageMiscord;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Delete account'**
  String get deleteAccount;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'For good: what goes and what stays is said first'**
  String get forGoodWhatGoesAndWhat;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t get those emoji: {errorText}'**
  String couldntGetThoseEmoji(Object errorText);

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'How emoji look to you. Others see their own choice. Sets other than your device\'s are downloaded when picked.'**
  String get howEmojiLookToYouOthers;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'This device\'s emoji aren\'t all in colour here. Pick a set above to fix that.'**
  String get thisDevicesEmojiArentAllIn;

  /// In lib/src/screens/voice_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Voice on this device is still to come: you can see who\'s in voice channels, but not join yet.'**
  String get voiceOnThisDeviceIsStill;

  /// In lib/src/screens/voice_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Your phone picks the microphone and speaker: a headset when one is connected, otherwise the speaker.'**
  String get yourPhonePicksTheMicrophoneAnd;

  /// In lib/src/screens/voice_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t list devices: {errorText}'**
  String couldntListDevices(Object errorText);

  /// In lib/src/screens/voice_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Input device'**
  String get inputDevice;

  /// In lib/src/screens/voice_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Output device'**
  String get outputDevice;

  /// In lib/src/screens/voice_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Input volume'**
  String get inputVolume;

  /// In lib/src/screens/voice_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Output volume'**
  String get outputVolume;

  /// In lib/src/screens/voice_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Decide automatically'**
  String get decideAutomatically;

  /// In lib/src/screens/voice_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Voice detection tells your speech from everything else.'**
  String get voiceDetectionTellsYourSpeechFrom;

  /// In lib/src/screens/voice_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'You\'re heard when the meter passes the line.'**
  String get youreHeardWhenTheMeterPasses;

  /// In lib/src/screens/voice_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'{round} dB'**
  String db(Object round);

  /// In lib/src/screens/voice_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Noise suppression'**
  String get noiseSuppression;

  /// In lib/src/screens/voice_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Takes out fans, keyboards and background hum.'**
  String get takesOutFansKeyboardsAndBackground;

  /// In lib/src/screens/voice_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Reduce rumble and pops'**
  String get reduceRumbleAndPops;

  /// In lib/src/screens/voice_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Filters out the low thumps of desk knocks and breathing on the mic.'**
  String get filtersOutTheLowThumpsOf;

  /// In lib/src/screens/voice_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Echo cancellation'**
  String get echoCancellation;

  /// In lib/src/screens/voice_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Keeps the others from hearing themselves through your speakers.'**
  String get keepsTheOthersFromHearingThemselves;

  /// In lib/src/screens/voice_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Automatic gain control'**
  String get automaticGainControl;

  /// In lib/src/screens/voice_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Evens out your volume when you\'re too quiet or too loud.'**
  String get evensOutYourVolumeWhenYoure;

  /// In lib/src/screens/voice_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Turns other apps down while the call is talking, such as music or a game.'**
  String get turnsOtherAppsDownWhileThe;

  /// In lib/src/screens/voice_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Turn down by'**
  String get turnDownBy;

  /// In lib/src/screens/voice_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'When others speak'**
  String get whenOthersSpeak;

  /// In lib/src/screens/voice_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'When I speak'**
  String get whenISpeak;

  /// In lib/src/screens/voice_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Call sounds'**
  String get callSounds;

  /// In lib/src/screens/voice_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'A chime when someone joins or leaves or raises a hand, a sound for reactions, and when you mute or deafen.'**
  String get aChimeWhenSomeoneJoinsOr;

  /// In lib/src/screens/voice_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Hold Talk in the call bar to be heard.'**
  String get holdTalkInTheCallBar;

  /// In lib/src/screens/voice_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get clear;

  /// In lib/src/screens/voice_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t list cameras: {errorText}'**
  String couldntListCameras(Object errorText);

  /// In lib/src/screens/voice_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'There\'s no camera to use.'**
  String get theresNoCameraToUse;

  /// In lib/src/screens/voice_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Camera'**
  String get camera;

  /// In lib/src/screens/voice_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Not connected'**
  String get notConnected;

  /// In lib/src/widgets/account_switcher.dart.
  ///
  /// In en, this message translates to:
  /// **'Switch accounts'**
  String get switchAccounts;

  /// In lib/src/widgets/account_switcher.dart.
  ///
  /// In en, this message translates to:
  /// **'Add account'**
  String get addAccount;

  /// In lib/src/widgets/account_switcher.dart.
  ///
  /// In en, this message translates to:
  /// **'Drag to reorder'**
  String get dragToReorder;

  /// In lib/src/widgets/account_switcher.dart.
  ///
  /// In en, this message translates to:
  /// **'Share from other apps to'**
  String get shareFromOtherAppsTo;

  /// In lib/src/widgets/account_switcher.dart.
  ///
  /// In en, this message translates to:
  /// **'The accounts whose conversations the share sheet offers.'**
  String get theAccountsWhoseConversationsTheShare;

  /// In lib/src/widgets/active_now.dart.
  ///
  /// In en, this message translates to:
  /// **'It\'s quiet for now'**
  String get itsQuietForNow;

  /// In lib/src/widgets/active_now.dart.
  ///
  /// In en, this message translates to:
  /// **'When a friend plays a game, listens to music or joins a voice channel, it shows here.'**
  String get whenAFriendPlaysAGame;

  /// A session: in use right now.
  ///
  /// In en, this message translates to:
  /// **'Active now'**
  String get activeNow;

  /// In lib/src/widgets/active_now.dart.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get open;

  /// In lib/src/widgets/activity_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'A game or player'**
  String get aGameOrPlayer;

  /// In lib/src/widgets/activity_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Forget {gameName}'**
  String forget(Object gameName);

  /// In lib/src/widgets/activity_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Add a game'**
  String get addAGame;

  /// In lib/src/widgets/activity_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Start it first, and it\'ll be in the list'**
  String get startItFirstAndItllBe;

  /// In lib/src/widgets/activity_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Pick one below, or type its name'**
  String get pickOneBelowOrTypeIts;

  /// In lib/src/widgets/activity_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t see what\'s running'**
  String get couldntSeeWhatsRunning;

  /// In lib/src/widgets/activity_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Nothing running by that name'**
  String get nothingRunningByThatName;

  /// In lib/src/widgets/activity_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'What others see'**
  String get whatOthersSee;

  /// In lib/src/widgets/activity_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Privacy in {serverName}'**
  String privacyIn(Object serverName);

  /// In lib/src/widgets/activity_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Show what you\'re playing'**
  String get showWhatYourePlaying;

  /// In lib/src/widgets/activity_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Members can show what they\'re playing'**
  String get membersCanShowWhatTheyrePlaying;

  /// In lib/src/widgets/activity_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'For members who choose server by server which servers see their music and games. Others show it on their profile, whatever this says'**
  String get forMembersWhoChooseServerBy;

  /// In lib/src/widgets/app_lock_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'App lock'**
  String get appLock;

  /// In lib/src/widgets/app_lock_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Lock'**
  String get lock;

  /// In lib/src/widgets/app_lock_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Unlock with fingerprint or face'**
  String get unlockWithFingerprintOrFace;

  /// In lib/src/widgets/app_lock_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Change PIN'**
  String get changePin;

  /// In lib/src/widgets/app_lock_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Lock now'**
  String get lockNow;

  /// In lib/src/widgets/app_lock_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Choose a PIN'**
  String get chooseAPin;

  /// In lib/src/widgets/app_lock_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'{min} to {max} digits. If you forget it, Miscord can only sign you out.'**
  String toDigitsIfYouForgetIt(Object min, Object max);

  /// In lib/src/widgets/app_lock_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'PIN'**
  String get pin;

  /// In lib/src/widgets/app_lock_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Again'**
  String get again;

  /// In lib/src/widgets/app_lock_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Your PIN'**
  String get yourPin;

  /// In lib/src/widgets/app_lock_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get ok;

  /// In lib/src/widgets/automod.dart.
  ///
  /// In en, this message translates to:
  /// **'Server rules'**
  String get serverRules;

  /// In lib/src/widgets/automod.dart.
  ///
  /// In en, this message translates to:
  /// **'Read them, then agree to post here.'**
  String get readThemThenAgreeToPost;

  /// Puts off making a recovery key; the banner keeps asking
  ///
  /// In en, this message translates to:
  /// **'Not now'**
  String get notNow;

  /// In lib/src/widgets/automod.dart.
  ///
  /// In en, this message translates to:
  /// **'I agree'**
  String get iAgree;

  /// In lib/src/widgets/automod.dart.
  ///
  /// In en, this message translates to:
  /// **'AutoMod'**
  String get automod;

  /// In lib/src/widgets/automod.dart.
  ///
  /// In en, this message translates to:
  /// **'Rules for what messages may say, and for newcomers, enforced by your homeserver\'s AutoMod bot. Moderators are left alone. In encrypted channels it can\'t read messages, so only the join gate applies there.'**
  String get rulesForWhatMessagesMaySay;

  /// In lib/src/widgets/automod.dart.
  ///
  /// In en, this message translates to:
  /// **'Check messages against the rules'**
  String get checkMessagesAgainstTheRules;

  /// In lib/src/widgets/automod.dart.
  ///
  /// In en, this message translates to:
  /// **'RULES'**
  String get rules;

  /// In lib/src/widgets/automod.dart.
  ///
  /// In en, this message translates to:
  /// **'Add a rule'**
  String get addARule;

  /// In lib/src/widgets/automod.dart.
  ///
  /// In en, this message translates to:
  /// **'ALERTS'**
  String get alerts;

  /// In lib/src/widgets/automod.dart.
  ///
  /// In en, this message translates to:
  /// **'Where AutoMod tells moderators what it deleted or flagged'**
  String get whereAutomodTellsModeratorsWhatIt;

  /// In lib/src/widgets/automod.dart.
  ///
  /// In en, this message translates to:
  /// **'Nowhere'**
  String get nowhere;

  /// In lib/src/widgets/automod.dart.
  ///
  /// In en, this message translates to:
  /// **'JOIN GATE'**
  String get joinGate;

  /// In lib/src/widgets/automod.dart.
  ///
  /// In en, this message translates to:
  /// **'Newcomers agree to the rules first'**
  String get newcomersAgreeToTheRulesFirst;

  /// In lib/src/widgets/automod.dart.
  ///
  /// In en, this message translates to:
  /// **'Until they do, they can read but not post. Changing the rules asks everyone again.'**
  String get untilTheyDoTheyCanRead;

  /// In lib/src/widgets/automod.dart.
  ///
  /// In en, this message translates to:
  /// **'1. Be kind.\n2. No spam or self-promotion.\n3. Keep it on topic.'**
  String get n1BeKind2NoSpam;

  /// In lib/src/widgets/automod.dart.
  ///
  /// In en, this message translates to:
  /// **'Markdown works'**
  String get markdownWorks;

  /// In lib/src/widgets/automod.dart.
  ///
  /// In en, this message translates to:
  /// **'Newcomers wait before posting'**
  String get newcomersWaitBeforePosting;

  /// In lib/src/widgets/automod.dart.
  ///
  /// In en, this message translates to:
  /// **'THEN'**
  String get then;

  /// In lib/src/widgets/bots.dart.
  ///
  /// In en, this message translates to:
  /// **'Your homeserver doesn\'t offer any bots.'**
  String get yourHomeserverDoesntOfferAnyBots;

  /// In lib/src/widgets/bots.dart.
  ///
  /// In en, this message translates to:
  /// **'Bots your homeserver offers, for {serverName}\'s channels.'**
  String botsYourHomeserverOffersForS(Object serverName);

  /// In lib/src/widgets/bots.dart.
  ///
  /// In en, this message translates to:
  /// **'Channels'**
  String get channels;

  /// In lib/src/widgets/bots.dart.
  ///
  /// In en, this message translates to:
  /// **'{bName} is on its way. To use it:'**
  String isOnItsWayToUse(Object bName);

  /// In lib/src/widgets/bots.dart.
  ///
  /// In en, this message translates to:
  /// **'The server has no text channels yet.'**
  String get theServerHasNoTextChannels;

  /// In lib/src/widgets/calendar_feed.dart.
  ///
  /// In en, this message translates to:
  /// **'Subscribe in your calendar'**
  String get subscribeInYourCalendar;

  /// In lib/src/widgets/calendar_feed.dart.
  ///
  /// In en, this message translates to:
  /// **'Add to Google Calendar'**
  String get addToGoogleCalendar;

  /// In lib/src/widgets/calendar_feed.dart.
  ///
  /// In en, this message translates to:
  /// **'Open in my calendar app'**
  String get openInMyCalendarApp;

  /// In lib/src/widgets/calendar_feed.dart.
  ///
  /// In en, this message translates to:
  /// **'Outlook, Thunderbird and others: subscribe \"from URL\" with this link. It\'s yours alone: anyone with it can see {name}\'s events, so get a new one if it gets out.'**
  String outlookThunderbirdAndOthersSubscribeFrom(Object name);

  /// In lib/src/widgets/calendar_feed.dart.
  ///
  /// In en, this message translates to:
  /// **'Stop feed'**
  String get stopFeed;

  /// In lib/src/widgets/calendar_feed.dart.
  ///
  /// In en, this message translates to:
  /// **'New link'**
  String get newLink;

  /// In lib/src/widgets/call_link_dialog.dart.
  ///
  /// In en, this message translates to:
  /// **'Call link for {channelName}'**
  String callLinkFor(Object channelName);

  /// In lib/src/widgets/call_link_dialog.dart.
  ///
  /// In en, this message translates to:
  /// **'Anyone with the link can join this channel\'s call from a browser, without an account, as a guest. Share it only with people you\'d let in.'**
  String get anyoneWithTheLinkCanJoin;

  /// In lib/src/widgets/call_link_dialog.dart.
  ///
  /// In en, this message translates to:
  /// **'Lasts'**
  String get lasts;

  /// In lib/src/widgets/call_link_dialog.dart.
  ///
  /// In en, this message translates to:
  /// **'It works until {formatSendAt}.'**
  String itWorksUntil(Object formatSendAt);

  /// In lib/src/widgets/call_link_dialog.dart.
  ///
  /// In en, this message translates to:
  /// **'End the link'**
  String get endTheLink;

  /// In lib/src/widgets/call_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Call settings'**
  String get callSettings;

  /// In lib/src/widgets/call_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Soundboard'**
  String get soundboard;

  /// In lib/src/widgets/call_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Volume'**
  String get volume;

  /// In lib/src/widgets/call_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'All voice & video settings'**
  String get allVoiceVideoSettings;

  /// In lib/src/widgets/call_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get stop;

  /// In lib/src/widgets/call_stage.dart.
  ///
  /// In en, this message translates to:
  /// **'Not end-to-end encrypted: it comes in through the server'**
  String get notEndToEndEncryptedIt;

  /// In lib/src/widgets/call_stage.dart.
  ///
  /// In en, this message translates to:
  /// **'Not end-to-end encrypted'**
  String get notEndToEndEncrypted;

  /// In lib/src/widgets/call_stage.dart.
  ///
  /// In en, this message translates to:
  /// **'Muted'**
  String get muted;

  /// In lib/src/widgets/call_stage.dart.
  ///
  /// In en, this message translates to:
  /// **'Pop out'**
  String get popOut;

  /// In lib/src/widgets/call_stage.dart.
  ///
  /// In en, this message translates to:
  /// **'Back into Miscord'**
  String get backIntoMiscord;

  /// In lib/src/widgets/call_stage.dart.
  ///
  /// In en, this message translates to:
  /// **'Disconnect'**
  String get disconnect;

  /// In lib/src/widgets/call_stage.dart.
  ///
  /// In en, this message translates to:
  /// **'The call is in its own window'**
  String get theCallIsInItsOwn;

  /// In lib/src/widgets/call_stage.dart.
  ///
  /// In en, this message translates to:
  /// **'Show it'**
  String get showIt;

  /// In lib/src/widgets/call_stage.dart.
  ///
  /// In en, this message translates to:
  /// **'Bring it back'**
  String get bringItBack;

  /// In lib/src/widgets/call_stage.dart.
  ///
  /// In en, this message translates to:
  /// **'Back to the call'**
  String get backToTheCall;

  /// In lib/src/widgets/catch_up.dart.
  ///
  /// In en, this message translates to:
  /// **'Welcome back'**
  String get welcomeBack;

  /// In lib/src/widgets/catch_up.dart.
  ///
  /// In en, this message translates to:
  /// **'Dismiss'**
  String get dismiss;

  /// In lib/src/widgets/catch_up.dart.
  ///
  /// In en, this message translates to:
  /// **'Catch up'**
  String get catchUp;

  /// In lib/src/widgets/catch_up.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t mark read: {errorText}'**
  String couldntMarkRead(Object errorText);

  /// In lib/src/widgets/catch_up.dart.
  ///
  /// In en, this message translates to:
  /// **'Marked {name} read'**
  String markedRead(Object name);

  /// In lib/src/widgets/catch_up.dart.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get undo;

  /// In lib/src/widgets/catch_up.dart.
  ///
  /// In en, this message translates to:
  /// **'Mark all read'**
  String get markAllRead;

  /// In lib/src/widgets/catch_up.dart.
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get more;

  /// In lib/src/widgets/catch_up.dart.
  ///
  /// In en, this message translates to:
  /// **'Mark read as I scroll past'**
  String get markReadAsIScrollPast;

  /// In lib/src/widgets/catch_up.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load unreads: {errorText}'**
  String couldntLoadUnreads(Object errorText);

  /// In lib/src/widgets/catch_up.dart.
  ///
  /// In en, this message translates to:
  /// **'Replied in {where}'**
  String repliedIn(Object where);

  /// In lib/src/widgets/catch_up.dart.
  ///
  /// In en, this message translates to:
  /// **'Read'**
  String get read;

  /// In lib/src/widgets/catch_up.dart.
  ///
  /// In en, this message translates to:
  /// **'Marked unread'**
  String get markedUnread;

  /// In lib/src/widgets/catch_up.dart.
  ///
  /// In en, this message translates to:
  /// **'Earlier unread messages are in the channel'**
  String get earlierUnreadMessagesAreInThe;

  /// In lib/src/widgets/catch_up.dart.
  ///
  /// In en, this message translates to:
  /// **'Send'**
  String get send;

  /// In lib/src/widgets/catch_up.dart.
  ///
  /// In en, this message translates to:
  /// **'in a thread'**
  String get inAThread;

  /// In lib/src/widgets/channel_list.dart.
  ///
  /// In en, this message translates to:
  /// **'Press and drag channels and categories to move them'**
  String get pressAndDragChannelsAndCategories;

  /// In lib/src/widgets/channel_list.dart.
  ///
  /// In en, this message translates to:
  /// **'Server Guide'**
  String get serverGuide2;

  /// In lib/src/widgets/channel_list.dart.
  ///
  /// In en, this message translates to:
  /// **'Events'**
  String get events;

  /// In lib/src/widgets/channel_list.dart.
  ///
  /// In en, this message translates to:
  /// **'Mentions'**
  String get mentions;

  /// In lib/src/widgets/channel_list.dart.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get search;

  /// In lib/src/widgets/channel_list.dart.
  ///
  /// In en, this message translates to:
  /// **'No channels yet'**
  String get noChannelsYet;

  /// In lib/src/widgets/channel_list.dart.
  ///
  /// In en, this message translates to:
  /// **'Invite people'**
  String get invitePeople;

  /// In lib/src/widgets/channel_list.dart.
  ///
  /// In en, this message translates to:
  /// **'Requests to join'**
  String get requestsToJoin;

  /// In lib/src/widgets/channel_list.dart.
  ///
  /// In en, this message translates to:
  /// **'Create channel'**
  String get createChannel;

  /// In lib/src/widgets/channel_list.dart.
  ///
  /// In en, this message translates to:
  /// **'Age-restricted'**
  String get ageRestricted;

  /// In lib/src/widgets/channel_list.dart.
  ///
  /// In en, this message translates to:
  /// **'Join'**
  String get join;

  /// In lib/src/widgets/channel_list.dart.
  ///
  /// In en, this message translates to:
  /// **'Edit channel'**
  String get editChannel;

  /// In lib/src/widgets/chat_folders.dart.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get all;

  /// In lib/src/widgets/chat_folders.dart.
  ///
  /// In en, this message translates to:
  /// **'Work, Family, Bots'**
  String get workFamilyBots;

  /// In lib/src/widgets/chat_folders.dart.
  ///
  /// In en, this message translates to:
  /// **'Find a conversation'**
  String get findAConversation;

  /// In lib/src/widgets/chat_folders.dart.
  ///
  /// In en, this message translates to:
  /// **'No conversations yet.'**
  String get noConversationsYet;

  /// In lib/src/widgets/chat_preview.dart.
  ///
  /// In en, this message translates to:
  /// **'Looking for a group'**
  String get lookingForAGroup;

  /// In lib/src/widgets/delete_account.dart.
  ///
  /// In en, this message translates to:
  /// **'Delete your account?'**
  String get deleteYourAccount;

  /// In lib/src/widgets/delete_account.dart.
  ///
  /// In en, this message translates to:
  /// **'{userId} goes for good. This can\'t be undone, by you or by your homeserver.'**
  String goesForGoodThisCantBe(Object userId);

  /// In lib/src/widgets/delete_account.dart.
  ///
  /// In en, this message translates to:
  /// **'Want a copy first? Settings → Your data downloads it.'**
  String get wantACopyFirstSettingsYour;

  /// In lib/src/widgets/delete_account.dart.
  ///
  /// In en, this message translates to:
  /// **'Also hide my messages from anyone who hasn\'t seen them'**
  String get alsoHideMyMessagesFromAnyone;

  /// In lib/src/widgets/delete_account.dart.
  ///
  /// In en, this message translates to:
  /// **'People who join later won\'t see them. Those who already have them keep them.'**
  String get peopleWhoJoinLaterWontSee;

  /// In lib/src/widgets/delete_account.dart.
  ///
  /// In en, this message translates to:
  /// **'Type {name} to confirm'**
  String typeToConfirm(Object name);

  /// In lib/src/widgets/delete_account.dart.
  ///
  /// In en, this message translates to:
  /// **'Your homeserver deletes accounts on its own page, which opens next. Miscord signs out here once it\'s done.'**
  String get yourHomeserverDeletesAccountsOnIts;

  /// In lib/src/widgets/desktop_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get copy;

  /// In lib/src/widgets/desktop_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Copied'**
  String get copied;

  /// In lib/src/widgets/desktop_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Let programs here control Miscord'**
  String get letProgramsHereControlMiscord;

  /// In lib/src/widgets/desktop_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Find rooms from Plasma\'s search'**
  String get findRoomsFromPlasmasSearch;

  /// In lib/src/widgets/desktop_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Stay awake during calls'**
  String get stayAwakeDuringCalls;

  /// In lib/src/widgets/desktop_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'With KDE Connect, Miscord hears when your phone rings. What it does then:'**
  String get withKdeConnectMiscordHearsWhen;

  /// In lib/src/widgets/desktop_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'It\'s put back when the call\'s missed, or once it\'s over if KDE Connect\'s \"Pause media during calls\" is on (with resuming after) and Miscord shows in the media controls.'**
  String get itsPutBackWhenTheCalls;

  /// In lib/src/widgets/desktop_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Show in the media controls'**
  String get showInTheMediaControls;

  /// In lib/src/widgets/desktop_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Put Plasma\'s on with ours'**
  String get putPlasmasOnWithOurs;

  /// In lib/src/widgets/desktop_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Idle when the screen locks'**
  String get idleWhenTheScreenLocks;

  /// In lib/src/widgets/discord_bring_over.dart.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get next;

  /// In lib/src/widgets/discord_bring_over.dart.
  ///
  /// In en, this message translates to:
  /// **'Change bot'**
  String get changeBot;

  /// In lib/src/widgets/discord_bring_over.dart.
  ///
  /// In en, this message translates to:
  /// **'Open the Developer Portal'**
  String get openTheDeveloperPortal;

  /// In lib/src/widgets/discord_bring_over.dart.
  ///
  /// In en, this message translates to:
  /// **'The token goes to your Matrix server\'s bridge, which signs in to Discord as the bot. Only a bot: never paste your own account\'s token.'**
  String get theTokenGoesToYourMatrix;

  /// In lib/src/widgets/discord_bring_over.dart.
  ///
  /// In en, this message translates to:
  /// **'Add the bot to a Discord server'**
  String get addTheBotToADiscord;

  /// In lib/src/widgets/discord_bring_over.dart.
  ///
  /// In en, this message translates to:
  /// **'The bridge isn\'t connected to Discord just now. It keeps trying.'**
  String get theBridgeIsntConnectedToDiscord;

  /// In lib/src/widgets/discord_bring_over.dart.
  ///
  /// In en, this message translates to:
  /// **'Making its channels and bringing in recent messages. A big server takes a minute.'**
  String get makingItsChannelsAndBringingIn;

  /// In lib/src/widgets/discord_bring_over.dart.
  ///
  /// In en, this message translates to:
  /// **'Brought over already'**
  String get broughtOverAlready;

  /// In lib/src/widgets/discord_moving.dart.
  ///
  /// In en, this message translates to:
  /// **'Who has come over to {serverName}, and getting the rest here.'**
  String whoHasComeOverToAnd(Object serverName);

  /// In lib/src/widgets/discord_moving.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t ask the Discord bridge.'**
  String get couldntAskTheDiscordBridge;

  /// Part of a sentence, with the rest in bold beside it: After a Discord name shown in bold: that person is now this Matrix user.
  ///
  /// In en, this message translates to:
  /// **'  is now {userId}'**
  String isNow(Object userId);

  /// In lib/src/widgets/discord_moving.dart.
  ///
  /// In en, this message translates to:
  /// **'Post in Discord'**
  String get postInDiscord;

  /// In lib/src/widgets/discord_moving.dart.
  ///
  /// In en, this message translates to:
  /// **'DM everyone'**
  String get dmEveryone;

  /// In lib/src/widgets/discord_moving.dart.
  ///
  /// In en, this message translates to:
  /// **'Read only on Discord'**
  String get readOnlyOnDiscord;

  /// In lib/src/widgets/discord_moving.dart.
  ///
  /// In en, this message translates to:
  /// **'Nobody posts there but Miscord, so everyone follows here. What\'s said here still shows there, and it\'s posted how to get your link.'**
  String get nobodyPostsThereButMiscordSo;

  /// Part of a sentence, with the rest in bold beside it: Followed by an invite code, shown in a box of its own.
  ///
  /// In en, this message translates to:
  /// **'Your invite code, if it asks: '**
  String get yourInviteCodeIfItAsks;

  /// In lib/src/widgets/dm_actions.dart.
  ///
  /// In en, this message translates to:
  /// **'Leave {name}?'**
  String leave3(Object name);

  /// In lib/src/widgets/dm_actions.dart.
  ///
  /// In en, this message translates to:
  /// **'You won\'t get its messages any more, and someone will have to add you to come back.'**
  String get youWontGetItsMessagesAny;

  /// In lib/src/widgets/dm_actions.dart.
  ///
  /// In en, this message translates to:
  /// **'Leave group'**
  String get leaveGroup;

  /// In lib/src/widgets/dm_actions.dart.
  ///
  /// In en, this message translates to:
  /// **'Rename group'**
  String get renameGroup;

  /// In lib/src/widgets/dm_actions.dart.
  ///
  /// In en, this message translates to:
  /// **'Group name'**
  String get groupName;

  /// In lib/src/widgets/dm_actions.dart.
  ///
  /// In en, this message translates to:
  /// **'Leave it empty to name it after who\'s in it.'**
  String get leaveItEmptyToNameIt;

  /// In lib/src/widgets/dm_profile.dart.
  ///
  /// In en, this message translates to:
  /// **'MUTUAL SERVERS — {mutualLength}'**
  String mutualServers(Object mutualLength);

  /// In lib/src/widgets/emoji_picker.dart.
  ///
  /// In en, this message translates to:
  /// **'No emoji match that.'**
  String get noEmojiMatchThat;

  /// In lib/src/widgets/emoji_picker.dart.
  ///
  /// In en, this message translates to:
  /// **'Find the perfect emoji'**
  String get findThePerfectEmoji;

  /// In lib/src/widgets/emoji_picker.dart.
  ///
  /// In en, this message translates to:
  /// **'Skin tone'**
  String get skinTone;

  /// In lib/src/widgets/emoji_verification.dart.
  ///
  /// In en, this message translates to:
  /// **'Verify by comparing emoji'**
  String get verifyByComparingEmoji;

  /// In lib/src/widgets/emoji_verification.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t verify: {errorText}'**
  String couldntVerify(Object errorText);

  /// In lib/src/widgets/emoji_verification.dart.
  ///
  /// In en, this message translates to:
  /// **'Accept'**
  String get accept;

  /// In lib/src/widgets/emoji_verification.dart.
  ///
  /// In en, this message translates to:
  /// **'They don\'t match'**
  String get theyDontMatch;

  /// In lib/src/widgets/emoji_verification.dart.
  ///
  /// In en, this message translates to:
  /// **'They match'**
  String get theyMatch;

  /// In lib/src/widgets/event_repeat.dart.
  ///
  /// In en, this message translates to:
  /// **'On day'**
  String get onDay;

  /// In lib/src/widgets/event_repeat.dart.
  ///
  /// In en, this message translates to:
  /// **'On the'**
  String get onThe;

  /// In lib/src/widgets/event_repeat.dart.
  ///
  /// In en, this message translates to:
  /// **'Repeats'**
  String get repeats;

  /// In lib/src/widgets/event_repeat.dart.
  ///
  /// In en, this message translates to:
  /// **'Every'**
  String get every;

  /// In lib/src/widgets/event_repeat.dart.
  ///
  /// In en, this message translates to:
  /// **'Never'**
  String get never;

  /// In lib/src/widgets/event_repeat.dart.
  ///
  /// In en, this message translates to:
  /// **'On'**
  String get onLabel;

  /// In lib/src/widgets/event_repeat.dart.
  ///
  /// In en, this message translates to:
  /// **'After'**
  String get after;

  /// In lib/src/widgets/folder_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Folder settings'**
  String get folderSettings;

  /// In lib/src/widgets/forward_dialog.dart.
  ///
  /// In en, this message translates to:
  /// **'Forward to'**
  String get forwardTo;

  /// In lib/src/widgets/forward_dialog.dart.
  ///
  /// In en, this message translates to:
  /// **'Search channels and conversations'**
  String get searchChannelsAndConversations;

  /// In lib/src/widgets/forward_dialog.dart.
  ///
  /// In en, this message translates to:
  /// **'Nowhere by that name.'**
  String get nowhereByThatName;

  /// In lib/src/widgets/forward_dialog.dart.
  ///
  /// In en, this message translates to:
  /// **'Add a message (optional)'**
  String get addAMessageOptional;

  /// In lib/src/widgets/friends_view.dart.
  ///
  /// In en, this message translates to:
  /// **'Remove {rowName}?'**
  String remove4(Object rowName);

  /// In lib/src/widgets/friends_view.dart.
  ///
  /// In en, this message translates to:
  /// **'You\'ll stop being friends on both sides. Your DM stays.'**
  String get youllStopBeingFriendsOnBoth;

  /// In lib/src/widgets/friends_view.dart.
  ///
  /// In en, this message translates to:
  /// **'Remove friend'**
  String get removeFriend;

  /// In lib/src/widgets/friends_view.dart.
  ///
  /// In en, this message translates to:
  /// **'Add friend'**
  String get addFriend;

  /// In lib/src/widgets/friends_view.dart.
  ///
  /// In en, this message translates to:
  /// **'ADD FRIEND'**
  String get addFriend2;

  /// In lib/src/widgets/friends_view.dart.
  ///
  /// In en, this message translates to:
  /// **'Ask someone by their Matrix ID. They\'ll get a DM invite marked as a friend request.'**
  String get askSomeoneByTheirMatrixId;

  /// In lib/src/widgets/friends_view.dart.
  ///
  /// In en, this message translates to:
  /// **'Send friend request'**
  String get sendFriendRequest;

  /// In lib/src/widgets/friends_view.dart.
  ///
  /// In en, this message translates to:
  /// **'Friends'**
  String get friends;

  /// In lib/src/widgets/friends_view.dart.
  ///
  /// In en, this message translates to:
  /// **'Sent'**
  String get sent;

  /// In lib/src/widgets/gif_picker.dart.
  ///
  /// In en, this message translates to:
  /// **'Search {searchName}'**
  String search2(Object searchName);

  /// In lib/src/widgets/gif_picker.dart.
  ///
  /// In en, this message translates to:
  /// **'Favourites'**
  String get favourites;

  /// In lib/src/widgets/gif_picker.dart.
  ///
  /// In en, this message translates to:
  /// **'Star a GIF to keep it here'**
  String get starAGifToKeepIt;

  /// In lib/src/widgets/gif_picker.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t reach {searchName}'**
  String couldntReach(Object searchName);

  /// In lib/src/widgets/gif_picker.dart.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get retry;

  /// In lib/src/widgets/gif_picker.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load more. Retry'**
  String get couldntLoadMoreRetry;

  /// In lib/src/widgets/handoff_banner.dart.
  ///
  /// In en, this message translates to:
  /// **'{who} moved to {new_}'**
  String movedTo(Object who, Object new_);

  /// Part of a sentence, with the rest in bold beside it: After a name shown in bold: someone who moved accounts asks back in.
  ///
  /// In en, this message translates to:
  /// **' and asks back into your conversation. Their accounts are linked by a signed key.'**
  String get andAsksBackIntoYourConversation;

  /// In lib/src/widgets/handoff_banner.dart.
  ///
  /// In en, this message translates to:
  /// **'Let them in'**
  String get letThemIn;

  /// In lib/src/widgets/history_ask_banner.dart.
  ///
  /// In en, this message translates to:
  /// **'{who} asked for {where}\'s history'**
  String askedForSHistory(Object who, Object where);

  /// In lib/src/widgets/history_ask_banner.dart.
  ///
  /// In en, this message translates to:
  /// **': what was said there before they joined.'**
  String get whatWasSaidThereBeforeThey;

  /// In lib/src/widgets/history_ask_banner.dart.
  ///
  /// In en, this message translates to:
  /// **'Send it'**
  String get sendIt;

  /// In lib/src/widgets/home_list.dart.
  ///
  /// In en, this message translates to:
  /// **'Saved'**
  String get saved;

  /// In lib/src/widgets/home_list.dart.
  ///
  /// In en, this message translates to:
  /// **'Upcoming'**
  String get upcoming;

  /// In lib/src/widgets/home_list.dart.
  ///
  /// In en, this message translates to:
  /// **'Invites — {invitesLength}'**
  String invites2(Object invitesLength);

  /// In lib/src/widgets/home_list.dart.
  ///
  /// In en, this message translates to:
  /// **'Message requests — {requestsLength}'**
  String messageRequests(Object requestsLength);

  /// In lib/src/widgets/home_list.dart.
  ///
  /// In en, this message translates to:
  /// **'Make a folder'**
  String get makeAFolder;

  /// In lib/src/widgets/home_list.dart.
  ///
  /// In en, this message translates to:
  /// **'New message'**
  String get newMessage;

  /// In lib/src/widgets/home_list.dart.
  ///
  /// In en, this message translates to:
  /// **'Other rooms'**
  String get otherRooms;

  /// In lib/src/widgets/home_list.dart.
  ///
  /// In en, this message translates to:
  /// **'New folder with it'**
  String get newFolderWithIt;

  /// In lib/src/widgets/home_list.dart.
  ///
  /// In en, this message translates to:
  /// **'Leave room'**
  String get leaveRoom;

  /// In lib/src/widgets/home_list.dart.
  ///
  /// In en, this message translates to:
  /// **'Find or start a conversation'**
  String get findOrStartAConversation;

  /// In lib/src/widgets/home_list.dart.
  ///
  /// In en, this message translates to:
  /// **'On {userId}'**
  String onLabel2(Object userId);

  /// In lib/src/widgets/identity_warnings.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t do it: {errorText}'**
  String couldntDoIt(Object errorText);

  /// In lib/src/widgets/identity_warnings.dart.
  ///
  /// In en, this message translates to:
  /// **'Only sessions their owners verified'**
  String get onlySessionsTheirOwnersVerified;

  /// In lib/src/widgets/invite_rules.dart.
  ///
  /// In en, this message translates to:
  /// **'No friends to add yet.'**
  String get noFriendsToAddYet;

  /// In lib/src/widgets/invite_rules.dart.
  ///
  /// In en, this message translates to:
  /// **'Another app set rules of its own. They stay as they are until you pick one of these.'**
  String get anotherAppSetRulesOfIts;

  /// In lib/src/widgets/invite_rules.dart.
  ///
  /// In en, this message translates to:
  /// **'@name:example.org or example.org'**
  String get nameExampleOrgOrExampleOrg;

  /// In lib/src/widgets/invite_rules.dart.
  ///
  /// In en, this message translates to:
  /// **'Add my friends'**
  String get addMyFriends;

  /// In lib/src/widgets/invite_rules.dart.
  ///
  /// In en, this message translates to:
  /// **'Everyone on {myServer}'**
  String everyoneOn(Object myServer);

  /// In lib/src/widgets/join_requests.dart.
  ///
  /// In en, this message translates to:
  /// **'Nobody is asking to join right now.'**
  String get nobodyIsAskingToJoinRight;

  /// In lib/src/widgets/join_requests.dart.
  ///
  /// In en, this message translates to:
  /// **'Turn away'**
  String get turnAway;

  /// In lib/src/widgets/join_requests.dart.
  ///
  /// In en, this message translates to:
  /// **'Let in'**
  String get letIn;

  /// In lib/src/widgets/link_device_dialog.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t link it: {errorText}'**
  String couldntLinkIt(Object errorText);

  /// In lib/src/widgets/link_device_dialog.dart.
  ///
  /// In en, this message translates to:
  /// **'Open it again'**
  String get openItAgain;

  /// In lib/src/widgets/link_preview_choice.dart.
  ///
  /// In en, this message translates to:
  /// **'Link previews in {room}'**
  String linkPreviewsIn(Object room);

  /// In lib/src/widgets/link_preview_choice.dart.
  ///
  /// In en, this message translates to:
  /// **'Go by your privacy settings and the room\'s'**
  String get goByYourPrivacySettingsAnd;

  /// In lib/src/widgets/link_preview_choice.dart.
  ///
  /// In en, this message translates to:
  /// **'Your homeserver fetches each linked page, so it sees the links, even here if encrypted'**
  String get yourHomeserverFetchesEachLinkedPage;

  /// In lib/src/widgets/link_preview_choice.dart.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get off;

  /// In lib/src/widgets/link_preview_choice.dart.
  ///
  /// In en, this message translates to:
  /// **'Links stay plain links'**
  String get linksStayPlainLinks;

  /// In lib/src/widgets/lockdown.dart.
  ///
  /// In en, this message translates to:
  /// **'Who can\'t post while it lasts'**
  String get whoCantPostWhileItLasts;

  /// In lib/src/widgets/lockdown.dart.
  ///
  /// In en, this message translates to:
  /// **'Lift it'**
  String get liftIt;

  /// In lib/src/widgets/lock_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Forgot your PIN?'**
  String get forgotYourPin;

  /// In lib/src/widgets/lock_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Miscord can sign every account on this device out and turn the lock off. Sign in again afterwards: with your recovery key or another device, your encrypted messages come back.'**
  String get miscordCanSignEveryAccountOn;

  /// In lib/src/widgets/lock_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Miscord is locked'**
  String get miscordIsLocked;

  /// In lib/src/widgets/lock_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Fingerprint or face'**
  String get fingerprintOrFace;

  /// In lib/src/widgets/lock_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Delete a digit'**
  String get deleteADigit;

  /// In lib/src/widgets/mentions_inbox.dart.
  ///
  /// In en, this message translates to:
  /// **'They leave your inbox for good. The messages stay where they are.'**
  String get theyLeaveYourInboxForGood;

  /// In lib/src/widgets/mentions_inbox.dart.
  ///
  /// In en, this message translates to:
  /// **'Clear all'**
  String get clearAll;

  /// In lib/src/widgets/mentions_inbox.dart.
  ///
  /// In en, this message translates to:
  /// **'Load older mentions'**
  String get loadOlderMentions;

  /// In lib/src/widgets/mentions_inbox.dart.
  ///
  /// In en, this message translates to:
  /// **'Jump'**
  String get jump;

  /// In lib/src/widgets/moderation.dart.
  ///
  /// In en, this message translates to:
  /// **'Reason (optional)'**
  String get reasonOptional;

  /// In lib/src/widgets/moderation.dart.
  ///
  /// In en, this message translates to:
  /// **'They and the server see it'**
  String get theyAndTheServerSeeIt;

  /// In lib/src/widgets/moderation.dart.
  ///
  /// In en, this message translates to:
  /// **'Delete their messages'**
  String get deleteTheirMessages;

  /// In lib/src/widgets/moderation.dart.
  ///
  /// In en, this message translates to:
  /// **'Timeout {widgetName}?'**
  String timeout(Object widgetName);

  /// In lib/src/widgets/moderation.dart.
  ///
  /// In en, this message translates to:
  /// **'They can read but can\'t post, react or join voice anywhere in the server until it ends. It ends by itself once someone who can manage roles has Miscord open.'**
  String get theyCanReadButCantPost;

  /// In lib/src/widgets/moderation.dart.
  ///
  /// In en, this message translates to:
  /// **'The audit log keeps it'**
  String get theAuditLogKeepsIt;

  /// In lib/src/widgets/moderation.dart.
  ///
  /// In en, this message translates to:
  /// **'Timeout'**
  String get timeout2;

  /// In lib/src/widgets/moderation.dart.
  ///
  /// In en, this message translates to:
  /// **'Delete message?'**
  String get deleteMessage;

  /// In lib/src/widgets/moderation.dart.
  ///
  /// In en, this message translates to:
  /// **'This deletes {name}\'s message for everyone. It can\'t be undone.'**
  String thisDeletesSMessageForEveryone(Object name);

  /// In lib/src/widgets/moderation.dart.
  ///
  /// In en, this message translates to:
  /// **'Report message?'**
  String get reportMessage;

  /// In lib/src/widgets/moderation.dart.
  ///
  /// In en, this message translates to:
  /// **'Your homeserver\'s admins get the message and your reason. {name} isn\'t told who reported it.'**
  String yourHomeserversAdminsGetTheMessage(Object name);

  /// In lib/src/widgets/moderation.dart.
  ///
  /// In en, this message translates to:
  /// **'Nobody is banned.'**
  String get nobodyIsBanned;

  /// In lib/src/widgets/moderation.dart.
  ///
  /// In en, this message translates to:
  /// **'People banned from {serverName}. Lifting a ban lets them back in by an invite or the link.'**
  String peopleBannedFromLiftingABan(Object serverName);

  /// In lib/src/widgets/moderation.dart.
  ///
  /// In en, this message translates to:
  /// **'Unban'**
  String get unban;

  /// Part of a sentence, with the rest in bold beside it: {what} is "room" or "server"; followed by a link to it.
  ///
  /// In en, this message translates to:
  /// **'This {what} moved to a new version. '**
  String thisMovedToANewVersion(Object what);

  /// In lib/src/widgets/new_message_dialog.dart.
  ///
  /// In en, this message translates to:
  /// **'Pick one person for a DM, or up to {maxGroupDm} for a group DM.'**
  String pickOnePersonForADm(Object maxGroupDm);

  /// In lib/src/widgets/new_message_dialog.dart.
  ///
  /// In en, this message translates to:
  /// **'Name or @user:server'**
  String get nameOrUserServer;

  /// In lib/src/widgets/new_message_dialog.dart.
  ///
  /// In en, this message translates to:
  /// **'Note to self'**
  String get noteToSelf;

  /// In lib/src/widgets/new_message_dialog.dart.
  ///
  /// In en, this message translates to:
  /// **'Notes, links and drafts only you can see'**
  String get notesLinksAndDraftsOnlyYou;

  /// In lib/src/widgets/notify_menu.dart.
  ///
  /// In en, this message translates to:
  /// **'Always notify (VIP)'**
  String get alwaysNotifyVip;

  /// In lib/src/widgets/notify_menu.dart.
  ///
  /// In en, this message translates to:
  /// **'NOTIFY ME ABOUT'**
  String get notifyMeAbout;

  /// In lib/src/widgets/ownership.dart.
  ///
  /// In en, this message translates to:
  /// **'Delete \'{widgetName}\'?'**
  String delete3(Object widgetName);

  /// In lib/src/widgets/ownership.dart.
  ///
  /// In en, this message translates to:
  /// **'Everyone is taken out of the server and all its channels, which close for good. Matrix keeps what was said on each member\'s homeserver, but nobody can get back in. This can\'t be undone.'**
  String get everyoneIsTakenOutOfThe;

  /// In lib/src/widgets/ownership.dart.
  ///
  /// In en, this message translates to:
  /// **'Type the server\'s name to confirm'**
  String get typeTheServersNameToConfirm;

  /// In lib/src/widgets/ownership.dart.
  ///
  /// In en, this message translates to:
  /// **'Delete server'**
  String get deleteServer;

  /// In lib/src/widgets/ownership.dart.
  ///
  /// In en, this message translates to:
  /// **'Hand {server} to {chosenName}?'**
  String handTo(Object server, Object chosenName);

  /// In lib/src/widgets/ownership.dart.
  ///
  /// In en, this message translates to:
  /// **'Step down'**
  String get stepDown;

  /// In lib/src/widgets/ownership.dart.
  ///
  /// In en, this message translates to:
  /// **'Keep only what your roles give you. Unticked, you\'re both owners.'**
  String get keepOnlyWhatYourRolesGive;

  /// In lib/src/widgets/ownership.dart.
  ///
  /// In en, this message translates to:
  /// **'Who should own {server}? They need to be in it.'**
  String whoShouldOwnTheyNeedTo(Object server);

  /// In lib/src/widgets/panel_sizes.dart.
  ///
  /// In en, this message translates to:
  /// **'Resize'**
  String get resize;

  /// In lib/src/widgets/playing_now.dart.
  ///
  /// In en, this message translates to:
  /// **'Listen along'**
  String get listenAlong;

  /// In lib/src/widgets/playing_now.dart.
  ///
  /// In en, this message translates to:
  /// **'On {site}'**
  String onLabel3(Object site);

  /// In lib/src/widgets/playing_now.dart.
  ///
  /// In en, this message translates to:
  /// **'Find it'**
  String get findIt;

  /// In lib/src/widgets/profile_card.dart.
  ///
  /// In en, this message translates to:
  /// **'Close profile'**
  String get closeProfile;

  /// In lib/src/widgets/profile_card.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t keep the note: {errorText}'**
  String couldntKeepTheNote(Object errorText);

  /// In lib/src/widgets/profile_card.dart.
  ///
  /// In en, this message translates to:
  /// **'Click to add a note'**
  String get clickToAddANote;

  /// In lib/src/widgets/profile_card.dart.
  ///
  /// In en, this message translates to:
  /// **'Both accounts carry a claim signed by the same key'**
  String get bothAccountsCarryAClaimSigned;

  /// In lib/src/widgets/profile_card.dart.
  ///
  /// In en, this message translates to:
  /// **'Server tag'**
  String get serverTag;

  /// In lib/src/widgets/profile_card.dart.
  ///
  /// In en, this message translates to:
  /// **'Copy user ID {userId}'**
  String copyUserId(Object userId);

  /// In lib/src/widgets/profile_card.dart.
  ///
  /// In en, this message translates to:
  /// **'Copy user ID'**
  String get copyUserId2;

  /// In lib/src/widgets/profile_card.dart.
  ///
  /// In en, this message translates to:
  /// **'Edit profile'**
  String get editProfile;

  /// In lib/src/widgets/profile_card.dart.
  ///
  /// In en, this message translates to:
  /// **'Message {shown}'**
  String message(Object shown);

  /// In lib/src/widgets/profile_card.dart.
  ///
  /// In en, this message translates to:
  /// **'Verified'**
  String get verified;

  /// In lib/src/widgets/profile_card.dart.
  ///
  /// In en, this message translates to:
  /// **'Not verified'**
  String get notVerified;

  /// In lib/src/widgets/profile_card.dart.
  ///
  /// In en, this message translates to:
  /// **'Add role'**
  String get addRole;

  /// In lib/src/widgets/profile_card.dart.
  ///
  /// In en, this message translates to:
  /// **'Set a status'**
  String get setAStatus;

  /// In lib/src/widgets/proxy_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save it: {errorText}'**
  String couldntSaveIt(Object errorText);

  /// In lib/src/widgets/proxy_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Test'**
  String get test;

  /// In lib/src/widgets/quick_switcher.dart.
  ///
  /// In en, this message translates to:
  /// **'Where would you like to go?'**
  String get whereWouldYouLikeToGo;

  /// In lib/src/widgets/quick_switcher.dart.
  ///
  /// In en, this message translates to:
  /// **'Start with # for channels, @ for people, * for servers'**
  String get startWithForChannelsForPeople;

  /// In lib/src/widgets/reaction_notify_setting.dart.
  ///
  /// In en, this message translates to:
  /// **'Reactions to your messages'**
  String get reactionsToYourMessages;

  /// In lib/src/widgets/reaction_notify_setting.dart.
  ///
  /// In en, this message translates to:
  /// **'Never in muted conversations. Your homeserver can\'t push these, so they come while Miscord is open or checking in the background.'**
  String get neverInMutedConversationsYourHomeserver;

  /// In lib/src/widgets/roles.dart.
  ///
  /// In en, this message translates to:
  /// **'Remove {roleName}'**
  String remove5(Object roleName);

  /// In lib/src/widgets/roles.dart.
  ///
  /// In en, this message translates to:
  /// **'Nobody here goes by “{trim}”.'**
  String nobodyHereGoesBy(Object trim);

  /// In lib/src/widgets/roles.dart.
  ///
  /// In en, this message translates to:
  /// **'Message'**
  String get message2;

  /// In lib/src/widgets/roles.dart.
  ///
  /// In en, this message translates to:
  /// **'Unblock {mName}'**
  String unblock2(Object mName);

  /// In lib/src/widgets/roles.dart.
  ///
  /// In en, this message translates to:
  /// **'Timed out'**
  String get timedOut;

  /// In lib/src/widgets/saved_view.dart.
  ///
  /// In en, this message translates to:
  /// **'Remind me'**
  String get remindMe;

  /// In lib/src/widgets/saved_view.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save that: {errorText}'**
  String couldntSaveThat(Object errorText);

  /// In lib/src/widgets/saved_view.dart.
  ///
  /// In en, this message translates to:
  /// **'On all your devices'**
  String get onAllYourDevices;

  /// In lib/src/widgets/saved_view.dart.
  ///
  /// In en, this message translates to:
  /// **'Nothing saved yet'**
  String get nothingSavedYet;

  /// In lib/src/widgets/saved_view.dart.
  ///
  /// In en, this message translates to:
  /// **'Save a message from its menu to find it here on any of your devices, or have Miscord remind you of it later.'**
  String get saveAMessageFromItsMenu;

  /// In lib/src/widgets/saved_view.dart.
  ///
  /// In en, this message translates to:
  /// **'Reminds you {formatSendAt}'**
  String remindsYou(Object formatSendAt);

  /// In lib/src/widgets/saved_view.dart.
  ///
  /// In en, this message translates to:
  /// **'Remove from saved'**
  String get removeFromSaved;

  /// In lib/src/widgets/scrobble_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'ListenBrainz'**
  String get listenbrainz;

  /// In lib/src/widgets/scrobble_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Connect'**
  String get connect;

  /// In lib/src/widgets/scrobble_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Last.fm'**
  String get lastFm;

  /// In lib/src/widgets/scrobble_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Show what your scrobbler says'**
  String get showWhatYourScrobblerSays;

  /// In lib/src/widgets/scrobble_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'A player, as it names itself'**
  String get aPlayerAsItNamesItself;

  /// In lib/src/widgets/scrobble_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Connect ListenBrainz'**
  String get connectListenbrainz;

  /// In lib/src/widgets/scrobble_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Your token is on listenbrainz.org, under Settings'**
  String get yourTokenIsOnListenbrainzOrg;

  /// In lib/src/widgets/scrobble_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Paste it here'**
  String get pasteItHere;

  /// In lib/src/widgets/scrobble_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'For Maloja, Koito or another server that takes ListenBrainz\'s scrobbles, its API\'s address.'**
  String get forMalojaKoitoOrAnotherServer;

  /// In lib/src/widgets/scrobble_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Stop connecting Last.fm?'**
  String get stopConnectingLastFm;

  /// In lib/src/widgets/scrobble_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'If you\'ve approved Miscord on Last.fm, it won\'t be connected; you\'ll have to start again.'**
  String get ifYouveApprovedMiscordOnLast;

  /// In lib/src/widgets/scrobble_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Connect Last.fm'**
  String get connectLastFm;

  /// In lib/src/widgets/server_events.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t answer: {errorText}'**
  String couldntAnswer(Object errorText);

  /// In lib/src/widgets/server_events.dart.
  ///
  /// In en, this message translates to:
  /// **'Cancel {title}?'**
  String cancel2(Object title);

  /// In lib/src/widgets/server_events.dart.
  ///
  /// In en, this message translates to:
  /// **'It stays on everyone\'s list for a day, marked cancelled, so nobody turns up for nothing.'**
  String get itStaysOnEveryonesListFor;

  /// In lib/src/widgets/server_events.dart.
  ///
  /// In en, this message translates to:
  /// **'Keep it'**
  String get keepIt;

  /// In lib/src/widgets/server_events.dart.
  ///
  /// In en, this message translates to:
  /// **'Cancel event'**
  String get cancelEvent;

  /// In lib/src/widgets/server_events.dart.
  ///
  /// In en, this message translates to:
  /// **'Skip {title} on {at}?'**
  String skipOn(Object title, Object at);

  /// In lib/src/widgets/server_events.dart.
  ///
  /// In en, this message translates to:
  /// **'Just {when} is left out. The times after it stay as they are.'**
  String justIsLeftOutTheTimes(Object when);

  /// In lib/src/widgets/server_events.dart.
  ///
  /// In en, this message translates to:
  /// **'Skip this one'**
  String get skipThisOne;

  /// In lib/src/widgets/server_events.dart.
  ///
  /// In en, this message translates to:
  /// **'Create event'**
  String get createEvent;

  /// In lib/src/widgets/server_events.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load the events'**
  String get couldntLoadTheEvents;

  /// In lib/src/widgets/server_events.dart.
  ///
  /// In en, this message translates to:
  /// **'Nothing planned yet'**
  String get nothingPlannedYet;

  /// Heading in a role's settings
  ///
  /// In en, this message translates to:
  /// **'Linked role'**
  String get linkedRole;

  /// Under the Linked role heading
  ///
  /// In en, this message translates to:
  /// **'Give this role to whoever has a Connection of a kind on their profile that names their Matrix ID back, and take it when it stops. Your Miscord checks every few hours while it\'s open, asking each site as a profile\'s ✓ does; it gives and takes the role by itself, so it can\'t also be handed out by hand.'**
  String get linkedRoleAbout;

  /// Linked role choice: given by hand
  ///
  /// In en, this message translates to:
  /// **'Not linked'**
  String get linkedRoleNone;

  /// Linked role choice
  ///
  /// In en, this message translates to:
  /// **'A {site} that links back'**
  String linkedRoleFor(String site);

  /// Error from the core
  ///
  /// In en, this message translates to:
  /// **'A role can\'t be linked to that kind of account.'**
  String get coreNotALinkableKind;

  /// The member list's group at the top for members streaming now
  ///
  /// In en, this message translates to:
  /// **'Live'**
  String get membersLive;

  /// In lib/src/widgets/server_events.dart.
  ///
  /// In en, this message translates to:
  /// **'LIVE'**
  String get live;

  /// In lib/src/widgets/server_events.dart.
  ///
  /// In en, this message translates to:
  /// **'Add to calendar'**
  String get addToCalendar;

  /// In lib/src/widgets/server_events.dart.
  ///
  /// In en, this message translates to:
  /// **'Edit event'**
  String get editEvent;

  /// In lib/src/widgets/server_events.dart.
  ///
  /// In en, this message translates to:
  /// **'Interested'**
  String get interested;

  /// In lib/src/widgets/server_events.dart.
  ///
  /// In en, this message translates to:
  /// **'Going'**
  String get going;

  /// In lib/src/widgets/server_events.dart.
  ///
  /// In en, this message translates to:
  /// **'Custom…'**
  String get custom;

  /// In lib/src/widgets/server_events.dart.
  ///
  /// In en, this message translates to:
  /// **'No end time'**
  String get noEndTime;

  /// In lib/src/widgets/server_events.dart.
  ///
  /// In en, this message translates to:
  /// **'Voice'**
  String get voice;

  /// In lib/src/widgets/server_events.dart.
  ///
  /// In en, this message translates to:
  /// **'Place'**
  String get place;

  /// In lib/src/widgets/server_events.dart.
  ///
  /// In en, this message translates to:
  /// **'Link'**
  String get link;

  /// In lib/src/widgets/server_events.dart.
  ///
  /// In en, this message translates to:
  /// **'Joe\'s place, the park…'**
  String get joesPlaceThePark;

  /// In lib/src/widgets/server_events.dart.
  ///
  /// In en, this message translates to:
  /// **'Game night'**
  String get gameNight;

  /// In lib/src/widgets/server_events.dart.
  ///
  /// In en, this message translates to:
  /// **'What\'s happening, what to bring (optional)'**
  String get whatsHappeningWhatToBringOptional;

  /// In lib/src/widgets/server_events.dart.
  ///
  /// In en, this message translates to:
  /// **'Don\'t announce it'**
  String get dontAnnounceIt;

  /// In lib/src/widgets/server_events.dart.
  ///
  /// In en, this message translates to:
  /// **'Posts the event there as a card people can answer; other Matrix apps show it as text.'**
  String get postsTheEventThereAsA;

  /// In lib/src/widgets/server_events.dart.
  ///
  /// In en, this message translates to:
  /// **'Previous month'**
  String get previousMonth;

  /// In lib/src/widgets/server_events.dart.
  ///
  /// In en, this message translates to:
  /// **'Next month'**
  String get nextMonth;

  /// In lib/src/widgets/server_events.dart.
  ///
  /// In en, this message translates to:
  /// **'Events in all your servers'**
  String get eventsInAllYourServers;

  /// In lib/src/widgets/server_events.dart.
  ///
  /// In en, this message translates to:
  /// **'Nothing coming up'**
  String get nothingComingUp;

  /// In lib/src/widgets/server_profile.dart.
  ///
  /// In en, this message translates to:
  /// **'Use your profile\'s'**
  String get useYourProfiles;

  /// In lib/src/widgets/server_profile.dart.
  ///
  /// In en, this message translates to:
  /// **'Server profile'**
  String get serverProfile;

  /// In lib/src/widgets/server_profile.dart.
  ///
  /// In en, this message translates to:
  /// **'How you look in {serverName}. Anything left unset comes from your profile.'**
  String howYouLookInAnythingLeft(Object serverName);

  /// In lib/src/widgets/server_profile.dart.
  ///
  /// In en, this message translates to:
  /// **'Wear'**
  String get wear;

  /// In lib/src/widgets/server_rail.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t move it: {errorText}'**
  String couldntMoveIt(Object errorText);

  /// In lib/src/widgets/server_rail.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t change the folder: {errorText}'**
  String couldntChangeTheFolder(Object errorText);

  /// In lib/src/widgets/server_rail.dart.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get home;

  /// In lib/src/widgets/server_rail.dart.
  ///
  /// In en, this message translates to:
  /// **'Done arranging'**
  String get doneArranging;

  /// In lib/src/widgets/server_rail.dart.
  ///
  /// In en, this message translates to:
  /// **'Add a server'**
  String get addAServer;

  /// In lib/src/widgets/server_setup.dart.
  ///
  /// In en, this message translates to:
  /// **'{ownerName}\'s server'**
  String sServer(Object ownerName);

  /// In lib/src/widgets/server_setup.dart.
  ///
  /// In en, this message translates to:
  /// **'Join server'**
  String get joinServer;

  /// In lib/src/widgets/server_setup.dart.
  ///
  /// In en, this message translates to:
  /// **'Create my own'**
  String get createMyOwn;

  /// In lib/src/widgets/server_setup.dart.
  ///
  /// In en, this message translates to:
  /// **'Starts with #general and a voice channel'**
  String get startsWithGeneralAndAVoice;

  /// In lib/src/widgets/server_setup.dart.
  ///
  /// In en, this message translates to:
  /// **'Have an invite already?'**
  String get haveAnInviteAlready;

  /// In lib/src/widgets/server_setup.dart.
  ///
  /// In en, this message translates to:
  /// **'Join a server'**
  String get joinAServer;

  /// In lib/src/widgets/server_setup.dart.
  ///
  /// In en, this message translates to:
  /// **'Bring over a Discord server'**
  String get bringOverADiscordServer;

  /// In lib/src/widgets/server_setup.dart.
  ///
  /// In en, this message translates to:
  /// **'Its channels and history, still talking with Discord while people move'**
  String get itsChannelsAndHistoryStillTalking;

  /// In lib/src/widgets/server_setup.dart.
  ///
  /// In en, this message translates to:
  /// **'START FROM A TEMPLATE'**
  String get startFromATemplate;

  /// In lib/src/widgets/server_setup.dart.
  ///
  /// In en, this message translates to:
  /// **'UPLOAD'**
  String get upload2;

  /// In lib/src/widgets/server_setup.dart.
  ///
  /// In en, this message translates to:
  /// **'Only people I invite'**
  String get onlyPeopleIInvite;

  /// In lib/src/widgets/server_setup.dart.
  ///
  /// In en, this message translates to:
  /// **'Channels are end-to-end encrypted'**
  String get channelsAreEndToEndEncrypted;

  /// In lib/src/widgets/server_setup.dart.
  ///
  /// In en, this message translates to:
  /// **'For communities: channels aren\'t encrypted'**
  String get forCommunitiesChannelsArentEncrypted;

  /// In lib/src/widgets/server_setup.dart.
  ///
  /// In en, this message translates to:
  /// **'or your own link from /miscord, in a Discord server that moved here'**
  String get orYourOwnLinkFromMiscord;

  /// In lib/src/widgets/server_setup.dart.
  ///
  /// In en, this message translates to:
  /// **'Text'**
  String get text;

  /// In lib/src/widgets/server_setup.dart.
  ///
  /// In en, this message translates to:
  /// **'Send messages, images, GIFs, emoji, opinions and puns'**
  String get sendMessagesImagesGifsEmojiOpinions;

  /// In lib/src/widgets/server_setup.dart.
  ///
  /// In en, this message translates to:
  /// **'Hang out together by voice, video and screen sharing'**
  String get hangOutTogetherByVoiceVideo;

  /// In lib/src/widgets/server_setup.dart.
  ///
  /// In en, this message translates to:
  /// **'Private channel'**
  String get privateChannel;

  /// In lib/src/widgets/server_setup.dart.
  ///
  /// In en, this message translates to:
  /// **'Only people you add will be able to see and join this channel.'**
  String get onlyPeopleYouAddWillBe;

  /// In lib/src/widgets/server_setup.dart.
  ///
  /// In en, this message translates to:
  /// **'Create category'**
  String get createCategory;

  /// In lib/src/widgets/server_setup.dart.
  ///
  /// In en, this message translates to:
  /// **'New Category'**
  String get newCategory;

  /// In lib/src/widgets/server_setup.dart.
  ///
  /// In en, this message translates to:
  /// **'Private category'**
  String get privateCategory;

  /// In lib/src/widgets/server_setup.dart.
  ///
  /// In en, this message translates to:
  /// **'Only people you add will be able to see this category and the channels you make in it.'**
  String get onlyPeopleYouAddWillBe2;

  /// In lib/src/widgets/server_setup.dart.
  ///
  /// In en, this message translates to:
  /// **'Join {name} on Matrix: {link}'**
  String joinOnMatrix(Object name, Object link);

  /// In lib/src/widgets/server_setup.dart.
  ///
  /// In en, this message translates to:
  /// **'Link to {name} copied'**
  String linkToCopied(Object name);

  /// In lib/src/widgets/server_setup.dart.
  ///
  /// In en, this message translates to:
  /// **'Search for friends, or @user:server'**
  String get searchForFriendsOrUserServer;

  /// In lib/src/widgets/server_tags.dart.
  ///
  /// In en, this message translates to:
  /// **'On Discord, speaking here through the bridge'**
  String get onDiscordSpeakingHereThroughThe;

  /// In lib/src/widgets/server_tags.dart.
  ///
  /// In en, this message translates to:
  /// **'DISCORD'**
  String get discord;

  /// In lib/src/widgets/server_tags.dart.
  ///
  /// In en, this message translates to:
  /// **'TAG'**
  String get tag;

  /// In lib/src/widgets/server_tags.dart.
  ///
  /// In en, this message translates to:
  /// **'no tag'**
  String get noTag;

  /// In lib/src/widgets/server_tags.dart.
  ///
  /// In en, this message translates to:
  /// **'None of your servers has a tag yet. A server\'s admins can make one in its settings.'**
  String get noneOfYourServersHasA;

  /// In lib/src/widgets/share_picker.dart.
  ///
  /// In en, this message translates to:
  /// **'Share to'**
  String get shareTo;

  /// In lib/src/widgets/share_picker.dart.
  ///
  /// In en, this message translates to:
  /// **'Search people, channels and rooms'**
  String get searchPeopleChannelsAndRooms;

  /// In lib/src/widgets/status_dialog.dart.
  ///
  /// In en, this message translates to:
  /// **'Set a custom status'**
  String get setACustomStatus;

  /// In lib/src/widgets/status_dialog.dart.
  ///
  /// In en, this message translates to:
  /// **'What\'s up?'**
  String get whatsUp;

  /// In lib/src/widgets/status_dialog.dart.
  ///
  /// In en, this message translates to:
  /// **'Put my status on my messages'**
  String get putMyStatusOnMyMessages;

  /// In lib/src/widgets/status_dialog.dart.
  ///
  /// In en, this message translates to:
  /// **'Each message keeps the status you had when you sent it. Miscord shows it beside the time.'**
  String get eachMessageKeepsTheStatusYou;

  /// In lib/src/widgets/stream_key_dialog.dart.
  ///
  /// In en, this message translates to:
  /// **'Stream from OBS'**
  String get streamFromObs;

  /// In lib/src/widgets/stream_key_dialog.dart.
  ///
  /// In en, this message translates to:
  /// **'Go live in {channelName}: your stream shows in its call as your screen.'**
  String goLiveInYourStreamShows(Object channelName);

  /// In lib/src/widgets/stream_key_dialog.dart.
  ///
  /// In en, this message translates to:
  /// **'In OBS 30 or newer: Settings → Stream, Service WHIP, then paste the server and the key (as the bearer token). Start Streaming to go live, and stop it to stop.'**
  String get inObs30OrNewerSettings;

  /// In lib/src/widgets/stream_key_dialog.dart.
  ///
  /// In en, this message translates to:
  /// **'Your stream goes out as OBS encodes it, so set the encoder (H.264 is the safe choice) and a bitrate the people watching can keep up with. Keep the key to yourself: anyone with it can stream here as you.'**
  String get yourStreamGoesOutAsObs;

  /// In lib/src/widgets/stream_key_dialog.dart.
  ///
  /// In en, this message translates to:
  /// **'Remove key'**
  String get removeKey;

  /// In lib/src/widgets/stream_key_dialog.dart.
  ///
  /// In en, this message translates to:
  /// **'New key'**
  String get newKey;

  /// In lib/src/widgets/user_panel.dart.
  ///
  /// In en, this message translates to:
  /// **'User settings'**
  String get userSettings;

  /// In lib/src/widgets/verification_card.dart.
  ///
  /// In en, this message translates to:
  /// **'Verify'**
  String get verify;

  /// In lib/src/widgets/verification_dock.dart.
  ///
  /// In en, this message translates to:
  /// **'Verifying {other}'**
  String verifying(Object other);

  /// In lib/src/widgets/verification_dock.dart.
  ///
  /// In en, this message translates to:
  /// **'Put aside'**
  String get putAside;

  /// In lib/src/widgets/verify_session.dart.
  ///
  /// In en, this message translates to:
  /// **'This session\'s encryption keys changed, so your other sessions can\'t trust it again. Sign in again to start a new session.'**
  String get thisSessionsEncryptionKeysChangedSo;

  /// In lib/src/widgets/verify_session.dart.
  ///
  /// In en, this message translates to:
  /// **'Set up backup'**
  String get setUpBackup;

  /// In lib/src/widgets/verify_session.dart.
  ///
  /// In en, this message translates to:
  /// **'Session verified. Older messages will decrypt as they load.'**
  String get sessionVerifiedOlderMessagesWillDecrypt;

  /// In lib/src/widgets/verify_session.dart.
  ///
  /// In en, this message translates to:
  /// **'Verify this session'**
  String get verifyThisSession;

  /// In lib/src/widgets/verify_session.dart.
  ///
  /// In en, this message translates to:
  /// **'Enter the recovery key (Element calls it the Security Key) or the recovery passphrase you set up for this account.'**
  String get enterTheRecoveryKeyElementCalls;

  /// In lib/src/widgets/verify_session.dart.
  ///
  /// In en, this message translates to:
  /// **'Recovery key or passphrase'**
  String get recoveryKeyOrPassphrase;

  /// In lib/src/widgets/verify_session.dart.
  ///
  /// In en, this message translates to:
  /// **'Lost your recovery key and every other session?'**
  String get lostYourRecoveryKeyAndEvery;

  /// In lib/src/widgets/verify_session.dart.
  ///
  /// In en, this message translates to:
  /// **'Use another device'**
  String get useAnotherDevice;

  /// In lib/src/widgets/verify_session.dart.
  ///
  /// In en, this message translates to:
  /// **'Reset your identity'**
  String get resetYourIdentity;

  /// In lib/src/widgets/verify_session.dart.
  ///
  /// In en, this message translates to:
  /// **'Confirm'**
  String get confirm;

  /// In lib/src/widgets/verify_session.dart.
  ///
  /// In en, this message translates to:
  /// **'Open account page'**
  String get openAccountPage;

  /// In lib/src/widgets/verify_session.dart.
  ///
  /// In en, this message translates to:
  /// **'Passphrase (optional)'**
  String get passphraseOptional;

  /// In lib/src/widgets/verify_session.dart.
  ///
  /// In en, this message translates to:
  /// **'Something you\'ll remember, to use instead of the key'**
  String get somethingYoullRememberToUseInstead;

  /// In lib/src/widgets/verify_session.dart.
  ///
  /// In en, this message translates to:
  /// **'I\'ve saved it'**
  String get iveSavedIt;

  /// In lib/src/widgets/verify_session.dart.
  ///
  /// In en, this message translates to:
  /// **'New sign-in to your account: {name}. Was this you?'**
  String newSignInToYourAccount(Object name);

  /// In lib/src/widgets/verify_session.dart.
  ///
  /// In en, this message translates to:
  /// **'Yes, verify it'**
  String get yesVerifyIt;

  /// In lib/src/widgets/verify_session.dart.
  ///
  /// In en, this message translates to:
  /// **'Review sessions'**
  String get reviewSessions;

  /// In lib/src/widgets/verify_session.dart.
  ///
  /// In en, this message translates to:
  /// **'It was me'**
  String get itWasMe;

  /// In lib/src/widgets/voice_widgets.dart.
  ///
  /// In en, this message translates to:
  /// **'Muted for you'**
  String get mutedForYou;

  /// In lib/src/widgets/voice_widgets.dart.
  ///
  /// In en, this message translates to:
  /// **'Deafened'**
  String get deafened;

  /// In lib/src/widgets/voice_widgets.dart.
  ///
  /// In en, this message translates to:
  /// **'End-to-end encrypted'**
  String get endToEndEncrypted;

  /// In lib/src/widgets/voice_widgets.dart.
  ///
  /// In en, this message translates to:
  /// **'SHARE YOUR SCREEN'**
  String get shareYourScreen;

  /// In lib/src/widgets/voice_widgets.dart.
  ///
  /// In en, this message translates to:
  /// **'Hold to talk'**
  String get holdToTalk;

  /// In lib/src/widgets/voice_widgets.dart.
  ///
  /// In en, this message translates to:
  /// **'Talk'**
  String get talk;

  /// In lib/src/widgets/voice_widgets.dart.
  ///
  /// In en, this message translates to:
  /// **'You need a role with the Connect permission to join. Ask a moderator for one.'**
  String get youNeedARoleWithThe;

  /// In lib/src/widgets/voice_widgets.dart.
  ///
  /// In en, this message translates to:
  /// **'Leave'**
  String get leave4;

  /// In lib/src/widgets/voice_widgets.dart.
  ///
  /// In en, this message translates to:
  /// **'Needs the Connect permission'**
  String get needsTheConnectPermission;

  /// Under a server's name on the server list, when people are in its calls
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 person in voice} other{{count} people in voice}}'**
  String peopleInVoice(int count);

  /// Channel settings, webhooks and feeds
  ///
  /// In en, this message translates to:
  /// **'Webhooks and feeds'**
  String get webhooksAndFeeds;

  /// Channel settings, webhooks and feeds
  ///
  /// In en, this message translates to:
  /// **'Post what other services send, and new entries of feeds'**
  String get webhooksAndFeedsExplained;

  /// Channel settings, webhooks and feeds
  ///
  /// In en, this message translates to:
  /// **'Webhooks'**
  String get webhooks;

  /// Channel settings, webhooks and feeds
  ///
  /// In en, this message translates to:
  /// **'Anything that can send a web request (CI, monitoring, a game server, a script) posts in this channel through a webhook\'s URL. Keep it secret: whoever has it can post here.'**
  String get webhooksExplained;

  /// Channel settings, webhooks and feeds
  ///
  /// In en, this message translates to:
  /// **'New webhook'**
  String get newWebhook;

  /// Channel settings, webhooks and feeds
  ///
  /// In en, this message translates to:
  /// **'Name, shown on what it posts'**
  String get webhookName;

  /// Channel settings, webhooks and feeds
  ///
  /// In en, this message translates to:
  /// **'No webhooks yet.'**
  String get noWebhooksYet;

  /// Channel settings, webhooks and feeds
  ///
  /// In en, this message translates to:
  /// **'Webhook URL copied'**
  String get webhookUrlCopied;

  /// Channel settings, webhooks and feeds
  ///
  /// In en, this message translates to:
  /// **'Copy URL'**
  String get copyWebhookUrl;

  /// Channel settings, webhooks and feeds
  ///
  /// In en, this message translates to:
  /// **'Rename webhook'**
  String get renameWebhook;

  /// Channel settings, webhooks and feeds
  ///
  /// In en, this message translates to:
  /// **'Its URL is secret: copy it into the service that posts'**
  String get webhookUrlSecret;

  /// Channel settings, webhooks and feeds
  ///
  /// In en, this message translates to:
  /// **'Only those who can change the channel see its URL'**
  String get webhookUrlHidden;

  /// Channel settings, webhooks and feeds
  ///
  /// In en, this message translates to:
  /// **'Feeds'**
  String get feeds;

  /// Channel settings, webhooks and feeds
  ///
  /// In en, this message translates to:
  /// **'New entries of an RSS or Atom feed (a blog, a repo\'s releases, a status page) are posted in this channel, checked every ten minutes.'**
  String get feedsExplained;

  /// Channel settings, webhooks and feeds
  ///
  /// In en, this message translates to:
  /// **'Follow a feed'**
  String get followAFeed;

  /// Channel settings, webhooks and feeds
  ///
  /// In en, this message translates to:
  /// **'No feeds yet.'**
  String get noFeedsYet;

  /// Channel settings, webhooks and feeds
  ///
  /// In en, this message translates to:
  /// **'Rename feed'**
  String get renameFeed;

  /// Channel settings, webhooks and feeds
  ///
  /// In en, this message translates to:
  /// **'Label'**
  String get feedLabel;

  /// Channel settings, webhooks and feeds
  ///
  /// In en, this message translates to:
  /// **'Label (optional)'**
  String get feedLabelOptional;

  /// Channel settings, webhooks and feeds
  ///
  /// In en, this message translates to:
  /// **'Feed address'**
  String get feedUrl;

  /// Channel settings, webhooks and feeds
  ///
  /// In en, this message translates to:
  /// **'The address of an RSS or Atom feed. A GitHub repo\'s releases are at https://github.com/OWNER/REPO/releases.atom.'**
  String get feedUrlExplained;

  /// Channel settings, webhooks and feeds
  ///
  /// In en, this message translates to:
  /// **'Stop following'**
  String get stopFollowing;

  /// Channel settings, webhooks and feeds
  ///
  /// In en, this message translates to:
  /// **'Its URL stops working, so whatever posts with it can\'t any more. Messages it posted stay.'**
  String get deleteWebhookBody;

  /// Channel settings, webhooks and feeds
  ///
  /// In en, this message translates to:
  /// **'Its new entries won\'t be posted here any more. Those already posted stay.'**
  String get stopFollowingFeedBody;

  /// Channel settings, webhooks and feeds
  ///
  /// In en, this message translates to:
  /// **'Your homeserver doesn\'t run hookshot, which keeps webhooks and feeds. A Miscord server in a box has it with HOOKSHOT=true.'**
  String get noHookshot;

  /// Channel settings, webhooks and feeds
  ///
  /// In en, this message translates to:
  /// **'Paste this URL into the service that should post here. It\'s shown to you and others who can change the channel; anyone who has it can post.'**
  String get webhookMadeExplained;

  /// Channel settings, webhooks and feeds
  ///
  /// In en, this message translates to:
  /// **'Following {name}'**
  String followingFeed(String name);

  /// Channel settings, webhooks and feeds
  ///
  /// In en, this message translates to:
  /// **'Delete {name}?'**
  String deleteWebhookTitle(String name);

  /// Channel settings, webhooks and feeds
  ///
  /// In en, this message translates to:
  /// **'Stop following {name}?'**
  String stopFollowingFeedTitle(String name);

  /// Channel settings, webhooks and feeds
  ///
  /// In en, this message translates to:
  /// **'{name} is ready'**
  String webhookMade(String name);

  /// Game server status workflows and cards
  ///
  /// In en, this message translates to:
  /// **'Game server status'**
  String get workflowWhenGameServer;

  /// Game server status workflows and cards
  ///
  /// In en, this message translates to:
  /// **'A card in the channel below shows whether your game server is up, who\'s playing and on which map, kept up to date every minute and pinned where the bot may. Only servers on the internet can be asked.'**
  String get workflowGameServerExplained;

  /// Game server status workflows and cards
  ///
  /// In en, this message translates to:
  /// **'Minecraft'**
  String get gameMinecraft;

  /// Game server status workflows and cards
  ///
  /// In en, this message translates to:
  /// **'Steam (A2S)'**
  String get gameSteam;

  /// Game server status workflows and cards
  ///
  /// In en, this message translates to:
  /// **'Server address'**
  String get gameServerAddress;

  /// Game server status workflows and cards
  ///
  /// In en, this message translates to:
  /// **'Its host, and :port if it isn\'t 25565. Java edition.'**
  String get gameServerAddressHintMinecraft;

  /// Game server status workflows and cards
  ///
  /// In en, this message translates to:
  /// **'Its host and query port (27015 if left out). Valve\'s games and most others on Steam answer.'**
  String get gameServerAddressHintSteam;

  /// Game server status workflows and cards
  ///
  /// In en, this message translates to:
  /// **'Name on the card (optional)'**
  String get gameServerName;

  /// Game server status workflows and cards
  ///
  /// In en, this message translates to:
  /// **'Up'**
  String get gameServerUp;

  /// Game server status workflows and cards
  ///
  /// In en, this message translates to:
  /// **'Not answering'**
  String get gameServerDown;

  /// Game server status workflows and cards
  ///
  /// In en, this message translates to:
  /// **'Copy address'**
  String get copyServerAddress;

  /// Game server status workflows and cards
  ///
  /// In en, this message translates to:
  /// **'Address copied'**
  String get serverAddressCopied;

  /// Game server status workflows and cards
  ///
  /// In en, this message translates to:
  /// **'Status of {name}'**
  String workflowGameServer(String name);

  /// Game server status workflows and cards
  ///
  /// In en, this message translates to:
  /// **'{players} of {max} playing'**
  String gameServerPlayers(String players, String max);

  /// Game server status workflows and cards
  ///
  /// In en, this message translates to:
  /// **'since {time}'**
  String gameServerSince(String time);

  /// In lib/src/widgets/voice_widgets.dart.
  ///
  /// In en, this message translates to:
  /// **'Join voice'**
  String get joinVoice;

  /// In lib/src/timeline/attachments.dart.
  ///
  /// In en, this message translates to:
  /// **'Download'**
  String get download;

  /// In lib/src/timeline/attachments.dart.
  ///
  /// In en, this message translates to:
  /// **'Play video'**
  String get playVideo;

  /// In lib/src/timeline/attachments.dart.
  ///
  /// In en, this message translates to:
  /// **'Playing without sound · Tap for sound'**
  String get playingWithoutSoundTapForSound;

  /// In lib/src/timeline/attachments.dart.
  ///
  /// In en, this message translates to:
  /// **'GIF'**
  String get gif;

  /// In lib/src/timeline/composer.dart.
  ///
  /// In en, this message translates to:
  /// **'Send silently'**
  String get sendSilently;

  /// In lib/src/timeline/composer.dart.
  ///
  /// In en, this message translates to:
  /// **'Send later…'**
  String get sendLater;

  /// In lib/src/timeline/composer.dart.
  ///
  /// In en, this message translates to:
  /// **'Upload a file'**
  String get uploadAFile;

  /// In lib/src/timeline/composer.dart.
  ///
  /// In en, this message translates to:
  /// **'Create a poll'**
  String get createAPoll;

  /// In lib/src/timeline/composer.dart.
  ///
  /// In en, this message translates to:
  /// **'Write full screen'**
  String get writeFullScreen;

  /// In lib/src/timeline/composer.dart.
  ///
  /// In en, this message translates to:
  /// **'GIFs and stickers'**
  String get gifsAndStickers;

  /// In lib/src/timeline/composer.dart.
  ///
  /// In en, this message translates to:
  /// **'Stickers'**
  String get stickers;

  /// In lib/src/timeline/composer.dart.
  ///
  /// In en, this message translates to:
  /// **'Record a voice message'**
  String get recordAVoiceMessage;

  /// Part of a sentence, with the rest in bold beside it: Followed by the name of whoever is replied to, in bold.
  ///
  /// In en, this message translates to:
  /// **'Replying to '**
  String get replyingTo;

  /// In lib/src/timeline/composer.dart.
  ///
  /// In en, this message translates to:
  /// **'Read the rules'**
  String get readTheRules;

  /// In lib/src/timeline/composer.dart.
  ///
  /// In en, this message translates to:
  /// **'Back to the chat'**
  String get backToTheChat;

  /// In lib/src/timeline/edit_history.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load its earlier versions: {errorText}'**
  String couldntLoadItsEarlierVersions(Object errorText);

  /// In lib/src/timeline/edit_history.dart.
  ///
  /// In en, this message translates to:
  /// **'Its earlier versions aren\'t to be had.'**
  String get itsEarlierVersionsArentToBe;

  /// In lib/src/timeline/edit_history.dart.
  ///
  /// In en, this message translates to:
  /// **'Edit history'**
  String get editHistory;

  /// In lib/src/timeline/link_preview.dart.
  ///
  /// In en, this message translates to:
  /// **'Picture: {url}'**
  String picture(Object url);

  /// In lib/src/timeline/link_preview.dart.
  ///
  /// In en, this message translates to:
  /// **'Remove embeds'**
  String get removeEmbeds;

  /// In lib/src/timeline/location_card.dart.
  ///
  /// In en, this message translates to:
  /// **'Coordinates copied'**
  String get coordinatesCopied;

  /// In lib/src/timeline/message_list.dart.
  ///
  /// In en, this message translates to:
  /// **'Reported to your homeserver\'s admins. Thanks for letting them know.'**
  String get reportedToYourHomeserversAdminsThanks;

  /// In lib/src/timeline/message_list.dart.
  ///
  /// In en, this message translates to:
  /// **'Saved. You\'ll be reminded {formatSendAt}.'**
  String savedYoullBeReminded(Object formatSendAt);

  /// In lib/src/timeline/message_list.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load older messages'**
  String get couldntLoadOlderMessages;

  /// In lib/src/timeline/message_list.dart.
  ///
  /// In en, this message translates to:
  /// **'You\'re viewing older messages'**
  String get youreViewingOlderMessages;

  /// In lib/src/timeline/message_list.dart.
  ///
  /// In en, this message translates to:
  /// **'Jump to present'**
  String get jumpToPresent;

  /// In lib/src/timeline/message_list.dart.
  ///
  /// In en, this message translates to:
  /// **'NEW'**
  String get newLabel;

  /// In lib/src/timeline/message_list.dart.
  ///
  /// In en, this message translates to:
  /// **'It was upgraded: see the messages from before'**
  String get itWasUpgradedSeeTheMessages;

  /// In lib/src/timeline/message_tile.dart.
  ///
  /// In en, this message translates to:
  /// **'Select text'**
  String get selectText;

  /// In lib/src/timeline/message_tile.dart.
  ///
  /// In en, this message translates to:
  /// **'Add reaction'**
  String get addReaction;

  /// In lib/src/timeline/message_tile.dart.
  ///
  /// In en, this message translates to:
  /// **'{name}\'s profile'**
  String sProfile(Object name);

  /// In lib/src/timeline/message_tile.dart.
  ///
  /// In en, this message translates to:
  /// **'Go to the message it answers'**
  String get goToTheMessageItAnswers;

  /// In lib/src/timeline/message_tile.dart.
  ///
  /// In en, this message translates to:
  /// **'Select all'**
  String get selectAll;

  /// In lib/src/timeline/message_tile.dart.
  ///
  /// In en, this message translates to:
  /// **'React with {r}'**
  String reactWith(Object r);

  /// In lib/src/timeline/message_tile.dart.
  ///
  /// In en, this message translates to:
  /// **'Super'**
  String get superLabel;

  /// In lib/src/timeline/message_tile.dart.
  ///
  /// In en, this message translates to:
  /// **'Super reaction'**
  String get superReaction;

  /// In lib/src/timeline/message_tile.dart.
  ///
  /// In en, this message translates to:
  /// **'Super reaction with any emoji'**
  String get superReactionWithAnyEmoji;

  /// In lib/src/timeline/message_tile.dart.
  ///
  /// In en, this message translates to:
  /// **'Encryption'**
  String get encryption;

  /// In lib/src/timeline/message_tile.dart.
  ///
  /// In en, this message translates to:
  /// **'Wave to say hi'**
  String get waveToSayHi;

  /// In lib/src/timeline/message_tile.dart.
  ///
  /// In en, this message translates to:
  /// **'Failed to send: {message}'**
  String failedToSend(Object message);

  /// In lib/src/timeline/message_tile.dart.
  ///
  /// In en, this message translates to:
  /// **'Description'**
  String get description;

  /// In lib/src/timeline/message_tile.dart.
  ///
  /// In en, this message translates to:
  /// **'ALT'**
  String get alt;

  /// In lib/src/timeline/message_tile.dart.
  ///
  /// In en, this message translates to:
  /// **'Edited: see earlier versions'**
  String get editedSeeEarlierVersions;

  /// In lib/src/timeline/message_tile.dart.
  ///
  /// In en, this message translates to:
  /// **'See earlier versions'**
  String get seeEarlierVersions;

  /// In lib/src/timeline/message_tile.dart.
  ///
  /// In en, this message translates to:
  /// **'[sticker] {body}'**
  String sticker(Object body);

  /// In lib/src/timeline/message_tile.dart.
  ///
  /// In en, this message translates to:
  /// **'Asked {to} to verify'**
  String askedToVerify(Object to);

  /// In lib/src/timeline/message_tile.dart.
  ///
  /// In en, this message translates to:
  /// **'Message deleted'**
  String get messageDeleted;

  /// Part of a sentence, with the rest in bold beside it: Before who reacted, in a reaction's tooltip.
  ///
  /// In en, this message translates to:
  /// **'Super reaction · '**
  String get superReaction2;

  /// Part of a sentence, with the rest in bold beside it: Followed by the names of who reacted, in bold.
  ///
  /// In en, this message translates to:
  /// **'reacted by '**
  String get reactedBy;

  /// In lib/src/timeline/message_tile.dart.
  ///
  /// In en, this message translates to:
  /// **'Sticker: {filename}'**
  String sticker2(Object filename);

  /// In lib/src/timeline/message_tile.dart.
  ///
  /// In en, this message translates to:
  /// **'Picture: {filename}'**
  String picture2(Object filename);

  /// In lib/src/timeline/message_tile.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load the image'**
  String get couldntLoadTheImage;

  /// In lib/src/timeline/message_tile.dart.
  ///
  /// In en, this message translates to:
  /// **'Uploading… {formatBytes} of {formatBytes2}'**
  String uploadingOf(Object formatBytes, Object formatBytes2);

  /// In lib/src/timeline/message_tile.dart.
  ///
  /// In en, this message translates to:
  /// **'Their time when they sent it: {theirs}, {theirs2} ({where})'**
  String theirTimeWhenTheySentIt(Object theirs, Object theirs2, Object where);

  /// In lib/src/timeline/now_playing.dart.
  ///
  /// In en, this message translates to:
  /// **'Playback speed'**
  String get playbackSpeed;

  /// In lib/src/timeline/open_link.dart.
  ///
  /// In en, this message translates to:
  /// **'Copy link'**
  String get copyLink;

  /// In lib/src/timeline/open_link.dart.
  ///
  /// In en, this message translates to:
  /// **'Leaving Miscord'**
  String get leavingMiscord;

  /// In lib/src/timeline/open_link.dart.
  ///
  /// In en, this message translates to:
  /// **'This link goes to'**
  String get thisLinkGoesTo;

  /// In lib/src/timeline/open_link.dart.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to go there?'**
  String get areYouSureYouWantTo3;

  /// In lib/src/timeline/open_link.dart.
  ///
  /// In en, this message translates to:
  /// **'Go back'**
  String get goBack;

  /// In lib/src/timeline/open_link.dart.
  ///
  /// In en, this message translates to:
  /// **'Visit site'**
  String get visitSite;

  /// In lib/src/timeline/pins.dart.
  ///
  /// In en, this message translates to:
  /// **'No pinned messages'**
  String get noPinnedMessages;

  /// In lib/src/timeline/pins.dart.
  ///
  /// In en, this message translates to:
  /// **'Pin a message from its menu to keep it here.'**
  String get pinAMessageFromItsMenu;

  /// In lib/src/timeline/pins.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load pinned messages'**
  String get couldntLoadPinnedMessages;

  /// In lib/src/timeline/pins.dart.
  ///
  /// In en, this message translates to:
  /// **'Pinned messages unavailable'**
  String get pinnedMessagesUnavailable;

  /// In lib/src/timeline/pins.dart.
  ///
  /// In en, this message translates to:
  /// **'They may have been deleted, or sent before you joined.'**
  String get theyMayHaveBeenDeletedOr;

  /// In lib/src/timeline/pins.dart.
  ///
  /// In en, this message translates to:
  /// **'Pinned messages'**
  String get pinnedMessages;

  /// In lib/src/timeline/pins.dart.
  ///
  /// In en, this message translates to:
  /// **'Unpin'**
  String get unpin;

  /// In lib/src/timeline/polls.dart.
  ///
  /// In en, this message translates to:
  /// **'End poll'**
  String get endPoll;

  /// In lib/src/timeline/polls.dart.
  ///
  /// In en, this message translates to:
  /// **'QUESTION'**
  String get question;

  /// In lib/src/timeline/polls.dart.
  ///
  /// In en, this message translates to:
  /// **'ANSWERS'**
  String get answers;

  /// In lib/src/timeline/polls.dart.
  ///
  /// In en, this message translates to:
  /// **'Remove answer'**
  String get removeAnswer;

  /// In lib/src/timeline/polls.dart.
  ///
  /// In en, this message translates to:
  /// **'Add another answer'**
  String get addAnotherAnswer;

  /// In lib/src/timeline/polls.dart.
  ///
  /// In en, this message translates to:
  /// **'DURATION'**
  String get duration;

  /// In lib/src/timeline/polls.dart.
  ///
  /// In en, this message translates to:
  /// **'Allow more than one answer'**
  String get allowMoreThanOneAnswer;

  /// In lib/src/timeline/polls.dart.
  ///
  /// In en, this message translates to:
  /// **'Show results only when it ends'**
  String get showResultsOnlyWhenItEnds;

  /// In lib/src/timeline/polls.dart.
  ///
  /// In en, this message translates to:
  /// **'Anonymous'**
  String get anonymous;

  /// In lib/src/timeline/polls.dart.
  ///
  /// In en, this message translates to:
  /// **'Your server counts the votes and shows only the totals. Votes from apps other than Miscord won\'t count.'**
  String get yourServerCountsTheVotesAnd;

  /// In lib/src/timeline/post_cards.dart.
  ///
  /// In en, this message translates to:
  /// **'Coming soon'**
  String get comingSoon;

  /// In lib/src/timeline/post_cards.dart.
  ///
  /// In en, this message translates to:
  /// **'Sale {saleEnds}'**
  String sale(Object saleEnds);

  /// In lib/src/timeline/post_cards.dart.
  ///
  /// In en, this message translates to:
  /// **'Steam Deck: {deck}'**
  String steamDeck(Object deck);

  /// In lib/src/timeline/post_cards.dart.
  ///
  /// In en, this message translates to:
  /// **'Metacritic {score}'**
  String metacritic(Object score);

  /// In lib/src/timeline/post_cards.dart.
  ///
  /// In en, this message translates to:
  /// **'Verified by the store'**
  String get verifiedByTheStore;

  /// In lib/src/timeline/post_cards.dart.
  ///
  /// In en, this message translates to:
  /// **'Sensitive media · Show'**
  String get sensitiveMediaShow;

  /// In lib/src/timeline/post_cards.dart.
  ///
  /// In en, this message translates to:
  /// **'Full screen'**
  String get fullScreen;

  /// In lib/src/timeline/post_cards.dart.
  ///
  /// In en, this message translates to:
  /// **'Open on {site}'**
  String openOn(Object site);

  /// In lib/src/timeline/post_cards.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load the picture'**
  String get couldntLoadThePicture;

  /// In lib/src/timeline/receipts.dart.
  ///
  /// In en, this message translates to:
  /// **'Read by {userIdsLength}'**
  String readBy(Object userIdsLength);

  /// In lib/src/timeline/room_view.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t find that message.'**
  String get couldntFindThatMessage;

  /// In lib/src/timeline/room_view.dart.
  ///
  /// In en, this message translates to:
  /// **'Close member list'**
  String get closeMemberList;

  /// In lib/src/timeline/room_view.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t open this room: {errorText}'**
  String couldntOpenThisRoom(Object errorText);

  /// In lib/src/timeline/room_view.dart.
  ///
  /// In en, this message translates to:
  /// **'You blocked {partnerName}: their messages don\'t reach you.'**
  String youBlockedTheirMessagesDontReach(Object partnerName);

  /// In lib/src/timeline/room_view.dart.
  ///
  /// In en, this message translates to:
  /// **'Threads'**
  String get threads;

  /// In lib/src/timeline/search.dart.
  ///
  /// In en, this message translates to:
  /// **'Search (Ctrl+F)'**
  String get searchCtrlF;

  /// In lib/src/timeline/search.dart.
  ///
  /// In en, this message translates to:
  /// **'Search messages'**
  String get searchMessages;

  /// In lib/src/timeline/send_later.dart.
  ///
  /// In en, this message translates to:
  /// **'That time has already gone.'**
  String get thatTimeHasAlreadyGone;

  /// In lib/src/timeline/send_later.dart.
  ///
  /// In en, this message translates to:
  /// **'See all'**
  String get seeAll;

  /// In lib/src/timeline/send_later.dart.
  ///
  /// In en, this message translates to:
  /// **'Sending later'**
  String get sendingLater;

  /// In lib/src/timeline/send_later.dart.
  ///
  /// In en, this message translates to:
  /// **'Your homeserver can\'t hold it, so this device sends it: Miscord has to be running then.'**
  String get yourHomeserverCantHoldItSo;

  /// In lib/src/timeline/send_later.dart.
  ///
  /// In en, this message translates to:
  /// **'Send now'**
  String get sendNow;

  /// In lib/src/timeline/send_later.dart.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get edit;

  /// In lib/src/timeline/send_later.dart.
  ///
  /// In en, this message translates to:
  /// **'Don\'t send'**
  String get dontSend;

  /// In lib/src/timeline/send_later.dart.
  ///
  /// In en, this message translates to:
  /// **'Change message'**
  String get changeMessage;

  /// In lib/src/timeline/send_later.dart.
  ///
  /// In en, this message translates to:
  /// **'Sends {formatSendAt}'**
  String sends(Object formatSendAt);

  /// In lib/src/timeline/send_later.dart.
  ///
  /// In en, this message translates to:
  /// **'Change time'**
  String get changeTime;

  /// In lib/src/timeline/threads.dart.
  ///
  /// In en, this message translates to:
  /// **'Unread mentions'**
  String get unreadMentions;

  /// In lib/src/timeline/threads.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t open this thread: {errorText}'**
  String couldntOpenThisThread(Object errorText);

  /// In lib/src/timeline/threads.dart.
  ///
  /// In en, this message translates to:
  /// **'No threads yet'**
  String get noThreadsYet;

  /// In lib/src/timeline/threads.dart.
  ///
  /// In en, this message translates to:
  /// **'Start one from any message with \"Create thread\".'**
  String get startOneFromAnyMessageWith;

  /// In lib/src/timeline/threads.dart.
  ///
  /// In en, this message translates to:
  /// **'New replies'**
  String get newReplies;

  /// In lib/src/timeline/typing.dart.
  ///
  /// In en, this message translates to:
  /// **'Several people'**
  String get severalPeople;

  /// Part of a sentence, with the rest in bold beside it: After the names of two or more people, in bold.
  ///
  /// In en, this message translates to:
  /// **' are typing…'**
  String get areTyping;

  /// In lib/src/timeline/uploads.dart.
  ///
  /// In en, this message translates to:
  /// **'Upload to #{roomName}'**
  String uploadTo(Object roomName);

  /// In lib/src/timeline/uploads.dart.
  ///
  /// In en, this message translates to:
  /// **'Add a comment before sending, if you like.'**
  String get addACommentBeforeSendingIf;

  /// In lib/src/timeline/uploads.dart.
  ///
  /// In en, this message translates to:
  /// **'Describe the picture'**
  String get describeThePicture;

  /// In lib/src/timeline/uploads.dart.
  ///
  /// In en, this message translates to:
  /// **'For people who can\'t see it: screen readers read it out, and it shows when the picture\'s hovered or held.'**
  String get forPeopleWhoCantSeeIt;

  /// In lib/src/timeline/uploads.dart.
  ///
  /// In en, this message translates to:
  /// **'What\'s in it'**
  String get whatsInIt;

  /// In lib/src/timeline/uploads.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t open it: {message}'**
  String couldntOpenIt(Object message);

  /// In lib/src/timeline/voice_record.dart.
  ///
  /// In en, this message translates to:
  /// **'Slide to cancel · up to lock'**
  String get slideToCancelUpToLock;

  /// In lib/src/timeline/voice_record.dart.
  ///
  /// In en, this message translates to:
  /// **'Send voice message'**
  String get sendVoiceMessage;

  /// In lib/src/about.dart.
  ///
  /// In en, this message translates to:
  /// **'Miscord'**
  String get miscord;

  /// In lib/src/about.dart.
  ///
  /// In en, this message translates to:
  /// **'Copy version'**
  String get copyVersion;

  /// In lib/src/about.dart.
  ///
  /// In en, this message translates to:
  /// **'Version copied, ready to paste in a report'**
  String get versionCopiedReadyToPasteIn;

  /// In lib/src/about.dart.
  ///
  /// In en, this message translates to:
  /// **'A Matrix chat client with Discord-style servers. Free and open source, under the MIT licence.'**
  String get aMatrixChatClientWithDiscord;

  /// In lib/src/about.dart.
  ///
  /// In en, this message translates to:
  /// **'Changelog'**
  String get changelog;

  /// In lib/src/about.dart.
  ///
  /// In en, this message translates to:
  /// **'Source code'**
  String get sourceCode;

  /// In lib/src/about.dart.
  ///
  /// In en, this message translates to:
  /// **'Miscord on GitHub'**
  String get miscordOnGithub;

  /// In lib/src/about.dart.
  ///
  /// In en, this message translates to:
  /// **'Report a problem'**
  String get reportAProblem;

  /// In lib/src/about.dart.
  ///
  /// In en, this message translates to:
  /// **'Or ask for something. The log, from Troubleshooting, helps'**
  String get orAskForSomethingTheLog;

  /// In lib/src/about.dart.
  ///
  /// In en, this message translates to:
  /// **'Open-source licences'**
  String get openSourceLicences;

  /// In lib/src/about.dart.
  ///
  /// In en, this message translates to:
  /// **'Of the libraries, fonts and data Miscord is built from'**
  String get ofTheLibrariesFontsAndData;

  /// In lib/src/about.dart.
  ///
  /// In en, this message translates to:
  /// **'Miscord {label}\n{platform}'**
  String miscord2(Object label, Object platform);

  /// In lib/src/blocking.dart.
  ///
  /// In en, this message translates to:
  /// **'Block {name}?'**
  String block(Object name);

  /// In lib/src/blocking.dart.
  ///
  /// In en, this message translates to:
  /// **'Their messages and invites won\'t reach you, anywhere you sign in, and nothing of theirs will notify you. They aren\'t told. You can unblock them in Settings → Privacy.'**
  String get theirMessagesAndInvitesWontReach;

  /// In lib/src/blocking.dart.
  ///
  /// In en, this message translates to:
  /// **'Block'**
  String get block2;

  /// In lib/src/channel_backgrounds.dart.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get none;

  /// In lib/src/channel_backgrounds.dart.
  ///
  /// In en, this message translates to:
  /// **'Messages read like this'**
  String get messagesReadLikeThis;

  /// In lib/src/channel_backgrounds.dart.
  ///
  /// In en, this message translates to:
  /// **'Tone'**
  String get tone;

  /// In lib/src/downloads.dart.
  ///
  /// In en, this message translates to:
  /// **'Where should downloads go?'**
  String get whereShouldDownloadsGo;

  /// In lib/src/downloads.dart.
  ///
  /// In en, this message translates to:
  /// **'You can change this in Settings → Messages.'**
  String get youCanChangeThisInSettings;

  /// In lib/src/jobs.dart.
  ///
  /// In en, this message translates to:
  /// **'Keep going'**
  String get keepGoing;

  /// In lib/src/sensitive.dart.
  ///
  /// In en, this message translates to:
  /// **'Sensitive · tap to show'**
  String get sensitiveTapToShow;

  /// In lib/src/sensitive.dart.
  ///
  /// In en, this message translates to:
  /// **'{name} is age-restricted'**
  String isAgeRestricted(Object name);

  /// In lib/src/sensitive.dart.
  ///
  /// In en, this message translates to:
  /// **'The server\'s admins marked it for adults: it may have content that isn\'t for everyone. Its pictures and videos stay blurred till you tap them.'**
  String get theServersAdminsMarkedItFor;

  /// In lib/src/sensitive.dart.
  ///
  /// In en, this message translates to:
  /// **'I\'m 18 or over, open it'**
  String get im18OrOverOpenIt;

  /// In lib/src/sensitive.dart.
  ///
  /// In en, this message translates to:
  /// **'Not for me'**
  String get notForMe;

  /// In lib/src/shortcuts.dart.
  ///
  /// In en, this message translates to:
  /// **'Keyboard shortcuts'**
  String get keyboardShortcuts;

  /// In lib/src/updates.dart.
  ///
  /// In en, this message translates to:
  /// **'Miscord {version} is out.'**
  String miscordIsOut(Object version);

  /// In lib/src/updates.dart.
  ///
  /// In en, this message translates to:
  /// **'What\'s new'**
  String get whatsNew;

  /// In lib/src/updates.dart.
  ///
  /// In en, this message translates to:
  /// **'Stop downloading'**
  String get stopDownloading;

  /// In lib/src/updates.dart.
  ///
  /// In en, this message translates to:
  /// **'Restart now?'**
  String get restartNow;

  /// In lib/src/updates.dart.
  ///
  /// In en, this message translates to:
  /// **'You\'ll leave the call you\'re in. Miscord opens again straight away, updated.'**
  String get youllLeaveTheCallYoureIn;

  /// In lib/src/updates.dart.
  ///
  /// In en, this message translates to:
  /// **'Restart'**
  String get restart;

  /// In lib/src/updates.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t update: {reason}.'**
  String couldntUpdate(Object reason);

  /// In lib/src/updates.dart.
  ///
  /// In en, this message translates to:
  /// **'What\'s new in {version}'**
  String whatsNewIn(Object version);

  /// In lib/src/updates.dart.
  ///
  /// In en, this message translates to:
  /// **'Check for updates'**
  String get checkForUpdates;

  /// In lib/src/updates.dart.
  ///
  /// In en, this message translates to:
  /// **'Once a day, Miscord asks GitHub for its latest release and shows a banner when there\'s a newer one. Nothing about you is sent, though GitHub sees your IP address.'**
  String get onceADayMiscordAsksGithub;

  /// In lib/src/updates.dart.
  ///
  /// In en, this message translates to:
  /// **'Check now'**
  String get checkNow;

  /// In lib/src/user_tags.dart.
  ///
  /// In en, this message translates to:
  /// **'Your tags open once this device has their key: verify it, or open Miscord on another of your devices.'**
  String get yourTagsOpenOnceThisDevice;

  /// In lib/src/user_tags.dart.
  ///
  /// In en, this message translates to:
  /// **'Tags for {widgetName}'**
  String tagsFor(Object widgetName);

  /// In lib/src/user_tags.dart.
  ///
  /// In en, this message translates to:
  /// **'Only you see them, beside their name. They\'re kept encrypted in your account.'**
  String get onlyYouSeeThemBesideTheir;

  /// In lib/src/user_tags.dart.
  ///
  /// In en, this message translates to:
  /// **'Remove {label}'**
  String remove6(Object label);

  /// In lib/src/user_tags.dart.
  ///
  /// In en, this message translates to:
  /// **'Add tag'**
  String get addTag;

  /// In lib/src/web_player.dart.
  ///
  /// In en, this message translates to:
  /// **'Leave full screen'**
  String get leaveFullScreen;

  /// In lib/src/whats_new.dart.
  ///
  /// In en, this message translates to:
  /// **'Nice'**
  String get nice;

  /// In lib/src/whats_new.dart.
  ///
  /// In en, this message translates to:
  /// **'This version'**
  String get thisVersion;

  /// In lib/src/picture_edit/editor.dart.
  ///
  /// In en, this message translates to:
  /// **'Edit {label}'**
  String edit2(Object label);

  /// In lib/src/picture_edit/editor.dart.
  ///
  /// In en, this message translates to:
  /// **'Turn left'**
  String get turnLeft;

  /// In lib/src/picture_edit/editor.dart.
  ///
  /// In en, this message translates to:
  /// **'Turn right'**
  String get turnRight;

  /// In lib/src/picture_edit/editor.dart.
  ///
  /// In en, this message translates to:
  /// **'Flip'**
  String get flip;

  /// In lib/src/picture_edit/editor.dart.
  ///
  /// In en, this message translates to:
  /// **'Whole picture'**
  String get wholePicture;

  /// In lib/src/picture_edit/editor.dart.
  ///
  /// In en, this message translates to:
  /// **'Ink'**
  String get ink;

  /// In lib/src/picture_edit/editor.dart.
  ///
  /// In en, this message translates to:
  /// **'Drag over what to hide:'**
  String get dragOverWhatToHide;

  /// In lib/src/picture_edit/editor.dart.
  ///
  /// In en, this message translates to:
  /// **'Blur'**
  String get blur;

  /// In lib/src/picture_edit/editor.dart.
  ///
  /// In en, this message translates to:
  /// **'Black out'**
  String get blackOut;

  /// In lib/src/picture_edit/editor.dart.
  ///
  /// In en, this message translates to:
  /// **'Reset tone'**
  String get resetTone;

  /// In lib/src/screens/account_data.dart.
  ///
  /// In en, this message translates to:
  /// **'At least 8 characters'**
  String get atLeast8Characters;

  /// In lib/src/screens/account_data.dart.
  ///
  /// In en, this message translates to:
  /// **'The two don\'t match'**
  String get theTwoDontMatch;

  /// In lib/src/screens/account_data.dart.
  ///
  /// In en, this message translates to:
  /// **'Saved to {where}: your profile, {settings} settings, {said}. Keep the passphrase: the file can\'t be opened without it.'**
  String savedToYourProfileSettingsKeep(
    Object where,
    Object settings,
    Object said,
  );

  /// In lib/src/screens/account_data.dart.
  ///
  /// In en, this message translates to:
  /// **'Getting it ready…'**
  String get gettingItReady;

  /// In lib/src/screens/account_data.dart.
  ///
  /// In en, this message translates to:
  /// **'Saving messages: conversation {conversation} of {conversations}, {number} so far'**
  String savingMessagesConversationOfSoFar(
    Object conversation,
    Object conversations,
    Object number,
  );

  /// In lib/src/screens/account_data.dart.
  ///
  /// In en, this message translates to:
  /// **'Download your data'**
  String get downloadYourData;

  /// In lib/src/screens/account_data.dart.
  ///
  /// In en, this message translates to:
  /// **'None picked'**
  String get nonePicked;

  /// In lib/src/screens/account_data.dart.
  ///
  /// In en, this message translates to:
  /// **'Unlock'**
  String get unlock;

  /// In lib/src/screens/account_data.dart.
  ///
  /// In en, this message translates to:
  /// **'Set'**
  String get setLabel;

  /// In lib/src/screens/account_data.dart.
  ///
  /// In en, this message translates to:
  /// **'Unnamed room'**
  String get unnamedRoom;

  /// In lib/src/screens/account_data.dart.
  ///
  /// In en, this message translates to:
  /// **'Already in'**
  String get alreadyIn;

  /// In lib/src/screens/account_data.dart.
  ///
  /// In en, this message translates to:
  /// **'Asked them to let you back in'**
  String get askedThemToLetYouBack;

  /// In lib/src/screens/account_data.dart.
  ///
  /// In en, this message translates to:
  /// **'Asked them to a new conversation'**
  String get askedThemToANewConversation;

  /// In lib/src/screens/account_data.dart.
  ///
  /// In en, this message translates to:
  /// **'Takes an invite from them'**
  String get takesAnInviteFromThem;

  /// In lib/src/screens/account_data.dart.
  ///
  /// In en, this message translates to:
  /// **'Takes an invite: ask someone in it'**
  String get takesAnInviteAskSomeoneIn;

  /// In lib/src/screens/account_data.dart.
  ///
  /// In en, this message translates to:
  /// **'Profile: name, avatar, about me'**
  String get profileNameAvatarAboutMe;

  /// In lib/src/screens/account_data.dart.
  ///
  /// In en, this message translates to:
  /// **'Settings: {settings} of them, from notifications to emoji'**
  String settingsOfThemFromNotificationsTo(Object settings);

  /// In lib/src/screens/account_data.dart.
  ///
  /// In en, this message translates to:
  /// **'Link this account with {userId}, to show they\'re the same person'**
  String linkThisAccountWithToShow(Object userId);

  /// In lib/src/screens/account_data.dart.
  ///
  /// In en, this message translates to:
  /// **'Message keys, to read your encrypted history'**
  String get messageKeysToReadYourEncrypted;

  /// In lib/src/screens/account_data.dart.
  ///
  /// In en, this message translates to:
  /// **'Servers, rooms and direct messages'**
  String get serversRoomsAndDirectMessages;

  /// In lib/src/screens/account_data.dart.
  ///
  /// In en, this message translates to:
  /// **'Messages kept'**
  String get messagesKept;

  /// In lib/src/screens/archive_reader.dart.
  ///
  /// In en, this message translates to:
  /// **'Stop searching'**
  String get stopSearching;

  /// A conversation in an export: nothing in it.
  ///
  /// In en, this message translates to:
  /// **'No messages'**
  String get noMessages;

  /// In lib/src/screens/archive_reader.dart.
  ///
  /// In en, this message translates to:
  /// **'Nothing matches'**
  String get nothingMatches;

  /// In lib/src/screens/channel_permissions.dart.
  ///
  /// In en, this message translates to:
  /// **'As the role has it'**
  String get asTheRoleHasIt;

  /// In lib/src/screens/discover_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'No public servers here yet'**
  String get noPublicServersHereYet;

  /// In lib/src/screens/discover_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Nothing matches \"{term}\"'**
  String nothingMatches2(Object term);

  /// In lib/src/screens/discover_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Unnamed server'**
  String get unnamedServer;

  /// In lib/src/screens/discover_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Ask to join'**
  String get askToJoin;

  /// In lib/src/screens/emoji_manager.dart.
  ///
  /// In en, this message translates to:
  /// **'Add a WebP copy instead?'**
  String get addAWebpCopyInstead;

  /// In lib/src/screens/emoji_manager.dart.
  ///
  /// In en, this message translates to:
  /// **'Add WebP copies instead?'**
  String get addWebpCopiesInstead;

  /// In lib/src/screens/emoji_manager.dart.
  ///
  /// In en, this message translates to:
  /// **'Use a WebP copy'**
  String get useAWebpCopy;

  /// In lib/src/screens/emoji_manager.dart.
  ///
  /// In en, this message translates to:
  /// **'Use WebP copies'**
  String get useWebpCopies;

  /// In lib/src/screens/emoji_manager.dart.
  ///
  /// In en, this message translates to:
  /// **'Left out {s}'**
  String leftOut(Object s);

  /// In lib/src/screens/emoji_manager.dart.
  ///
  /// In en, this message translates to:
  /// **'Everyone can use these in the server\'s channels, as emoji in messages and reactions, or as stickers. Other Matrix apps that support image packs show them too.'**
  String get everyoneCanUseTheseInThe;

  /// In lib/src/screens/emoji_manager.dart.
  ///
  /// In en, this message translates to:
  /// **'Yours to use in every room, on all your devices.'**
  String get yoursToUseInEveryRoom;

  /// In lib/src/screens/emoji_manager.dart.
  ///
  /// In en, this message translates to:
  /// **'Emoji and sticker'**
  String get emojiAndSticker;

  /// In lib/src/screens/emoji_manager.dart.
  ///
  /// In en, this message translates to:
  /// **'Already used above'**
  String get alreadyUsedAbove;

  /// In lib/src/screens/handover.dart.
  ///
  /// In en, this message translates to:
  /// **'Joined {joined}; {failed} couldn\'t be. They\'re still in your invites.'**
  String joinedCouldntBeTheyreStillIn(Object joined, Object failed);

  /// In lib/src/screens/handover.dart.
  ///
  /// In en, this message translates to:
  /// **'Invites from your other account'**
  String get invitesFromYourOtherAccount;

  /// In lib/src/screens/handover.dart.
  ///
  /// In en, this message translates to:
  /// **'Accept them all'**
  String get acceptThemAll;

  /// In lib/src/screens/handover.dart.
  ///
  /// In en, this message translates to:
  /// **'Already there{extra}'**
  String alreadyThere(Object extra);

  /// In lib/src/screens/handover.dart.
  ///
  /// In en, this message translates to:
  /// **'Only some members may invite here: ask one'**
  String get onlySomeMembersMayInviteHere;

  /// In lib/src/screens/handover.dart.
  ///
  /// In en, this message translates to:
  /// **'Servers, channels and direct messages'**
  String get serversChannelsAndDirectMessages;

  /// An event reminder's text, given as it starts
  ///
  /// In en, this message translates to:
  /// **'Starting now'**
  String get startingNow;

  /// An event reminder's text
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Starts in an hour} other{Starts in {count} hours}}'**
  String startsInHours(int count);

  /// An event reminder's text, given a day before
  ///
  /// In en, this message translates to:
  /// **'Starts tomorrow'**
  String get startsTomorrow;

  /// A choice of when to be reminded of an event: not at all
  ///
  /// In en, this message translates to:
  /// **'No reminder'**
  String get noReminder;

  /// A choice of when to be reminded of an event
  ///
  /// In en, this message translates to:
  /// **'When it starts'**
  String get remindAtStart;

  /// A choice of when to be reminded of an event
  ///
  /// In en, this message translates to:
  /// **'{count} minutes before'**
  String remindMinutesBefore(int count);

  /// A choice of when to be reminded of an event
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{An hour before} other{{count} hours before}}'**
  String remindHoursBefore(int count);

  /// A choice of when to be reminded of an event
  ///
  /// In en, this message translates to:
  /// **'A day before'**
  String get remindDayBefore;

  /// Settings, notifications: when to be reminded of events
  ///
  /// In en, this message translates to:
  /// **'Event reminders'**
  String get eventReminders;

  /// Settings, under Event reminders
  ///
  /// In en, this message translates to:
  /// **'For events you\'re going to or interested in, on this device. An event\'s card can pick differently for it.'**
  String get eventRemindersHelp;

  /// In the composer's + menu: share where you are
  ///
  /// In en, this message translates to:
  /// **'Location'**
  String get plusLocation;

  /// Title of the sheet for sharing where you are
  ///
  /// In en, this message translates to:
  /// **'Share your location'**
  String get shareYourLocation;

  /// Sharing your location once
  ///
  /// In en, this message translates to:
  /// **'Send where I am now'**
  String get sendWhereIAmNow;

  /// Under Send where I am now
  ///
  /// In en, this message translates to:
  /// **'One place, as it is now'**
  String get sendWhereIAmNowHelp;

  /// Sharing your location live for a while
  ///
  /// In en, this message translates to:
  /// **'Live for {count} minutes'**
  String liveForMinutes(int count);

  /// Sharing your location live for a while
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Live for an hour} other{Live for {count} hours}}'**
  String liveForHours(int count);

  /// Under the first live location choice
  ///
  /// In en, this message translates to:
  /// **'A pin that moves as you do, until it runs out or you stop'**
  String get shareLiveHelp;

  /// While the phone works out where it is
  ///
  /// In en, this message translates to:
  /// **'Finding where you are…'**
  String get findingWhereYouAre;

  /// Above the composer while sharing live
  ///
  /// In en, this message translates to:
  /// **'Sharing your location live until {time}'**
  String sharingLiveUntil(String time);

  /// Stops sharing your location live
  ///
  /// In en, this message translates to:
  /// **'Stop sharing'**
  String get stopSharingLocation;

  /// Android's notification while sharing live
  ///
  /// In en, this message translates to:
  /// **'Sharing your location in {place}'**
  String sharingLocationIn(String place);

  /// In Create channel: how long the channel lasts
  ///
  /// In en, this message translates to:
  /// **'Lasts'**
  String get channelLasts;

  /// Under Lasts in Create channel
  ///
  /// In en, this message translates to:
  /// **'A temporary channel goes away for everyone when its time is up'**
  String get channelLastsHelp;

  /// A channel that doesn't end
  ///
  /// In en, this message translates to:
  /// **'For good'**
  String get lastsForGood;

  /// How long a temporary channel lasts
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 hour} other{{count} hours}}'**
  String lastsHours(int count);

  /// How long a temporary channel lasts
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 day} other{{count} days}}'**
  String lastsDays(int count);

  /// How long a temporary channel lasts
  ///
  /// In en, this message translates to:
  /// **'1 week'**
  String get lastsWeek;

  /// Tooltip on a temporary channel's timer
  ///
  /// In en, this message translates to:
  /// **'Temporary: goes away {time}'**
  String temporaryChannelEnds(String time);

  /// In lib/src/screens/home_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Starts in {inMinutes} minutes'**
  String startsInMinutes(Object inMinutes);

  /// In lib/src/screens/home_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to leave {name}? It\'s private, so you\'ll need to be added again to come back.'**
  String areYouSureYouWantTo4(Object name);

  /// In lib/src/screens/home_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to leave {name}? It goes from your list, and unless anyone can join it, you\'ll need a new invite to come back.'**
  String areYouSureYouWantTo5(Object name);

  /// In lib/src/screens/home_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Leave channel'**
  String get leaveChannel;

  /// In lib/src/screens/home_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Call'**
  String get call;

  /// In lib/src/screens/home_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Server'**
  String get server;

  /// In lib/src/screens/home_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Conversation'**
  String get conversation;

  /// In lib/src/screens/home_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'The server'**
  String get theServer;

  /// In lib/src/screens/home_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Unnamed category'**
  String get unnamedCategory;

  /// In lib/src/screens/home_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'This server'**
  String get thisServer;

  /// In lib/src/screens/invite_view.dart.
  ///
  /// In en, this message translates to:
  /// **'Decline and block {inviter}'**
  String declineAndBlock(Object inviter);

  /// In lib/src/screens/invite_view.dart.
  ///
  /// In en, this message translates to:
  /// **'You were invited {what}'**
  String youWereInvited(Object what);

  /// In lib/src/screens/linked_accounts.dart.
  ///
  /// In en, this message translates to:
  /// **'Open it once to link it'**
  String get openItOnceToLinkIt;

  /// In lib/src/screens/linked_accounts.dart.
  ///
  /// In en, this message translates to:
  /// **'Linked with a key that isn\'t on this device; turning it on links it with this one\'s'**
  String get linkedWithAKeyThatIsnt;

  /// In lib/src/screens/linked_accounts.dart.
  ///
  /// In en, this message translates to:
  /// **'Pick another to link it to'**
  String get pickAnotherToLinkItTo;

  /// In lib/src/screens/login_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Sign-in didn\'t finish: {errorText}'**
  String signInDidntFinish(Object errorText);

  /// In lib/src/screens/login_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t ask {hostOf} about signing up: {errorText}'**
  String couldntAskAboutSigningUp(Object hostOf, Object errorText);

  /// In lib/src/screens/login_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t open a browser. Open this address yourself:\n{url}'**
  String couldntOpenABrowserOpenThis(Object url);

  /// In lib/src/screens/login_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Welcome to Miscord'**
  String get welcomeToMiscord;

  /// In lib/src/screens/login_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Add an account'**
  String get addAnAccount;

  /// In lib/src/screens/login_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Continue in browser'**
  String get continueInBrowser;

  /// In lib/src/screens/login_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Continue with {providerName}'**
  String continueWith(Object providerName);

  /// In lib/src/screens/login_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Proxy: on'**
  String get proxyOn;

  /// In lib/src/screens/login_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Use a proxy or Tor'**
  String get useAProxyOrTor;

  /// In lib/src/screens/login_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'{host} isn\'t taking new accounts.'**
  String isntTakingNewAccounts(Object host);

  /// In lib/src/screens/login_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'{host} asks for something when signing up (such as a captcha or an email) that only its website does.'**
  String asksForSomethingWhenSigningUp(Object host);

  /// In lib/src/screens/login_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'A new account on {host}.'**
  String aNewAccountOn(Object host);

  /// In lib/src/screens/message_header_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'{name} (in use)'**
  String inUse(Object name);

  /// In lib/src/screens/message_header_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'What shows, in order'**
  String get whatShowsInOrder;

  /// In lib/src/screens/message_header_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Off while server tags are hidden, under Other people\'s flair'**
  String get offWhileServerTagsAreHidden;

  /// In lib/src/screens/message_header_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'The time'**
  String get theTime;

  /// In lib/src/screens/message_header_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'For every time in Miscord, cozy or compact.'**
  String get forEveryTimeInMiscordCozy;

  /// In lib/src/screens/pack_browser.dart.
  ///
  /// In en, this message translates to:
  /// **'From the link'**
  String get fromTheLink;

  /// In lib/src/screens/pack_browser.dart.
  ///
  /// In en, this message translates to:
  /// **'From your servers'**
  String get fromYourServers;

  /// In lib/src/screens/pack_browser.dart.
  ///
  /// In en, this message translates to:
  /// **'From your rooms'**
  String get fromYourRooms;

  /// In lib/src/screens/pack_browser.dart.
  ///
  /// In en, this message translates to:
  /// **'No packs in your rooms yet'**
  String get noPacksInYourRoomsYet;

  /// In lib/src/screens/pack_browser.dart.
  ///
  /// In en, this message translates to:
  /// **'No packs match'**
  String get noPacksMatch;

  /// In lib/src/screens/pack_browser.dart.
  ///
  /// In en, this message translates to:
  /// **'Copy to my emoji'**
  String get copyToMyEmoji;

  /// In lib/src/screens/pack_browser.dart.
  ///
  /// In en, this message translates to:
  /// **'One of your own'**
  String get oneOfYourOwn;

  /// In lib/src/screens/pack_browser.dart.
  ///
  /// In en, this message translates to:
  /// **'From {pName} in {w}'**
  String fromIn(Object pName, Object w);

  /// In lib/src/screens/profile_editor.dart.
  ///
  /// In en, this message translates to:
  /// **'Change banner'**
  String get changeBanner;

  /// In lib/src/screens/profile_editor.dart.
  ///
  /// In en, this message translates to:
  /// **'Change avatar'**
  String get changeAvatar;

  /// In lib/src/screens/profile_editor.dart.
  ///
  /// In en, this message translates to:
  /// **'Remove banner'**
  String get removeBanner;

  /// In lib/src/screens/profile_editor.dart.
  ///
  /// In en, this message translates to:
  /// **'Remove avatar'**
  String get removeAvatar;

  /// In lib/src/screens/profile_editor.dart.
  ///
  /// In en, this message translates to:
  /// **'DISPLAY NAME'**
  String get displayName;

  /// In lib/src/screens/profile_editor.dart.
  ///
  /// In en, this message translates to:
  /// **'A wide picture across the top of your card'**
  String get aWidePictureAcrossTheTop;

  /// In lib/src/screens/profile_editor.dart.
  ///
  /// In en, this message translates to:
  /// **'ACCENT COLOUR'**
  String get accentColour;

  /// In lib/src/screens/profile_editor.dart.
  ///
  /// In en, this message translates to:
  /// **'Tints your card'**
  String get tintsYourCard;

  /// In lib/src/screens/profile_editor.dart.
  ///
  /// In en, this message translates to:
  /// **'NAME COLOUR'**
  String get nameColour;

  /// In lib/src/screens/profile_editor.dart.
  ///
  /// In en, this message translates to:
  /// **'Your name in chats, unless a role colours it'**
  String get yourNameInChatsUnlessA;

  /// In lib/src/screens/profile_editor.dart.
  ///
  /// In en, this message translates to:
  /// **'PROFILE THEME'**
  String get profileTheme;

  /// In lib/src/screens/profile_editor.dart.
  ///
  /// In en, this message translates to:
  /// **'Two colours down your card'**
  String get twoColoursDownYourCard;

  /// In lib/src/screens/profile_editor.dart.
  ///
  /// In en, this message translates to:
  /// **'AVATAR DECORATION'**
  String get avatarDecoration;

  /// In lib/src/screens/profile_editor.dart.
  ///
  /// In en, this message translates to:
  /// **'Plays when someone opens your card'**
  String get playsWhenSomeoneOpensYourCard;

  /// In lib/src/screens/profile_editor.dart.
  ///
  /// In en, this message translates to:
  /// **'PROFILE EFFECT'**
  String get profileEffect;

  /// In lib/src/screens/profile_editor.dart.
  ///
  /// In en, this message translates to:
  /// **'Plays across your card when someone opens it'**
  String get playsAcrossYourCardWhenSomeone;

  /// In lib/src/screens/profile_editor.dart.
  ///
  /// In en, this message translates to:
  /// **'Behind your name in member lists'**
  String get behindYourNameInMemberLists;

  /// In lib/src/screens/profile_editor.dart.
  ///
  /// In en, this message translates to:
  /// **'SERVER TAG'**
  String get serverTag2;

  /// In lib/src/screens/profile_editor.dart.
  ///
  /// In en, this message translates to:
  /// **'Beside your name everywhere'**
  String get besideYourNameEverywhere;

  /// In lib/src/screens/profile_editor.dart.
  ///
  /// In en, this message translates to:
  /// **'ABOUT ME'**
  String get aboutMe;

  /// In lib/src/screens/profile_editor.dart.
  ///
  /// In en, this message translates to:
  /// **'Tell people a little about yourself'**
  String get tellPeopleALittleAboutYourself;

  /// In lib/src/screens/profile_editor.dart.
  ///
  /// In en, this message translates to:
  /// **'Start'**
  String get start;

  /// In lib/src/screens/profile_editor.dart.
  ///
  /// In en, this message translates to:
  /// **'Top'**
  String get top;

  /// In lib/src/screens/profile_editor.dart.
  ///
  /// In en, this message translates to:
  /// **'End'**
  String get end;

  /// In lib/src/screens/profile_editor.dart.
  ///
  /// In en, this message translates to:
  /// **'Bottom'**
  String get bottom;

  /// In lib/src/screens/profile_editor.dart.
  ///
  /// In en, this message translates to:
  /// **'No colour'**
  String get noColour;

  /// In lib/src/screens/profile_editor.dart.
  ///
  /// In en, this message translates to:
  /// **'On dark'**
  String get onDark;

  /// In lib/src/screens/profile_editor.dart.
  ///
  /// In en, this message translates to:
  /// **'On light'**
  String get onLight;

  /// In lib/src/screens/profile_editor.dart.
  ///
  /// In en, this message translates to:
  /// **'No decoration'**
  String get noDecoration;

  /// In lib/src/screens/profile_editor.dart.
  ///
  /// In en, this message translates to:
  /// **'No effect'**
  String get noEffect;

  /// In lib/src/screens/profile_editor.dart.
  ///
  /// In en, this message translates to:
  /// **'No nameplate'**
  String get noNameplate;

  /// In lib/src/screens/qr_login_dialog.dart.
  ///
  /// In en, this message translates to:
  /// **'On a device you\'re signed in on, scan this: in Miscord on a phone, Settings → Scan a QR code; in Element X, link a new device.'**
  String get onADeviceYoureSignedIn;

  /// In lib/src/screens/qr_login_dialog.dart.
  ///
  /// In en, this message translates to:
  /// **'Type the two digits your other device shows.'**
  String get typeTheTwoDigitsYourOther;

  /// In lib/src/screens/qr_login_dialog.dart.
  ///
  /// In en, this message translates to:
  /// **'Approve this device on your other one.'**
  String get approveThisDeviceOnYourOther;

  /// In lib/src/screens/qr_login_dialog.dart.
  ///
  /// In en, this message translates to:
  /// **'Bringing over your keys and verification…'**
  String get bringingOverYourKeysAndVerification;

  /// In lib/src/screens/reauth_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t sign in: {errorText}'**
  String couldntSignIn(Object errorText);

  /// In lib/src/screens/roles_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Role name'**
  String get roleName;

  /// In lib/src/screens/roles_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Edit role — {savedName}'**
  String editRole(Object savedName);

  /// In lib/src/screens/roles_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Role colour'**
  String get roleColour;

  /// In lib/src/screens/roles_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'What every member of the server can do, whatever their roles.'**
  String get whatEveryMemberOfTheServer;

  /// In lib/src/screens/roles_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Matrix gives each person one power level, so a role can also do anything the roles below it can.'**
  String get matrixGivesEachPersonOnePower;

  /// In lib/src/screens/roles_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Everyone already has it.'**
  String get everyoneAlreadyHasIt;

  /// In lib/src/screens/roles_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Nobody matches.'**
  String get nobodyMatches;

  /// In lib/src/screens/roles_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Add {chosenLength}'**
  String add4(Object chosenLength);

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Who can join'**
  String get whoCanJoin;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Invite splash'**
  String get inviteSplash;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Accent colour'**
  String get accentColour2;

  /// Voice channel and server settings: the heading over the call quality choices.
  ///
  /// In en, this message translates to:
  /// **'Call quality'**
  String get callQuality;

  /// Call quality: the microphone's quality.
  ///
  /// In en, this message translates to:
  /// **'Voice'**
  String get voiceQuality;

  /// Call quality: a shared screen's quality.
  ///
  /// In en, this message translates to:
  /// **'Shared screens'**
  String get streamQuality;

  /// Call quality: the default voice quality, chosen by WebRTC.
  ///
  /// In en, this message translates to:
  /// **'Standard (about 32 kbps)'**
  String get standardVoiceQuality;

  /// Server settings, call quality: the server sets no ceiling.
  ///
  /// In en, this message translates to:
  /// **'No limit'**
  String get noLimit;

  /// Voice channel settings, under the call quality choices.
  ///
  /// In en, this message translates to:
  /// **'Voice is what everyone in a call here sends at, from when they next join; a shared screen goes at the quality its sharer picks, up to the most set here. Higher takes more from everyone\'s connection. Element sends at its own.'**
  String get callQualityHint;

  /// Server settings, under the call quality ceilings.
  ///
  /// In en, this message translates to:
  /// **'The most this server\'s voice channels can be set to, as it\'s the server\'s bandwidth they use.'**
  String get serverCallQualityHint;

  /// Call quality: a bitrate in kilobits a second.
  ///
  /// In en, this message translates to:
  /// **'{n} kbps'**
  String kbpsValue(int n);

  /// Call quality: a bitrate in megabits a second.
  ///
  /// In en, this message translates to:
  /// **'{n} Mbps'**
  String mbpsValue(int n);

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Slow mode'**
  String get slowMode;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Welcome channel'**
  String get welcomeChannel;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Default notifications'**
  String get defaultNotifications;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Server settings'**
  String get serverSettings;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Category settings'**
  String get categorySettings;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Channel settings'**
  String get channelSettings;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Server name'**
  String get serverName;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Category name'**
  String get categoryName;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Channel name'**
  String get channelName;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Channel topic'**
  String get channelTopic;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'What\'s this server about?'**
  String get whatsThisServerAbout;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Let everyone know how to use this channel'**
  String get letEveryoneKnowHowToUse;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Only people you add, and the roles you pick, can see this category and its channels that aren\'t private themselves.'**
  String get onlyPeopleYouAddAndThe;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Only people you add, and the roles you pick, can see and join this channel.'**
  String get onlyPeopleYouAddAndThe2;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'People already in it keep it. Add anyone else who should see it once it\'s saved.'**
  String get peopleAlreadyInItKeepIt;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Everyone in the server will be able to see and join it.'**
  String get everyoneInTheServerWillBe;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Shown above the channels'**
  String get shownAboveTheChannels;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Shown behind invites'**
  String get shownBehindInvites;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Channels made from now on won\'t be encrypted. Ones that already are stay that way.'**
  String get channelsMadeFromNowOnWont;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Channels made from now on will be encrypted. Ones that aren\'t stay that way.'**
  String get channelsMadeFromNowOnWill;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'List it in your homeserver\'s directory, where anyone can find it. Some homeservers only let their admins do this.'**
  String get listItInYourHomeserversDirectory;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Only servers anyone can join, or ask to, can be listed.'**
  String get onlyServersAnyoneCanJoinOr;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'People can join by this address, and the server\'s link uses it. Leave it empty for none.'**
  String get peopleCanJoinByThisAddress;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Change {noun}'**
  String change(Object noun);

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Upload {noun}'**
  String upload3(Object noun);

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Upload icon'**
  String get uploadIcon;

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Speaker'**
  String get speaker;

  /// In lib/src/screens/server_guide.dart.
  ///
  /// In en, this message translates to:
  /// **'Get started'**
  String get getStarted;

  /// In lib/src/screens/server_guide.dart.
  ///
  /// In en, this message translates to:
  /// **'What newcomers read first. Leave everything empty to have no guide.'**
  String get whatNewcomersReadFirstLeaveEverything;

  /// In lib/src/screens/server_guide.dart.
  ///
  /// In en, this message translates to:
  /// **'Up to {channelsMax} channels for newcomers to start in, each with a line.'**
  String upToChannelsForNewcomersTo(Object channelsMax);

  /// In lib/src/screens/sessions_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Sign out {deviceLabel}?'**
  String signOut2(Object deviceLabel);

  /// In lib/src/screens/sessions_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'None of them has been used for {inDays} days. Each will need to sign in again to read your messages.'**
  String noneOfThemHasBeenUsed(Object inDays);

  /// In lib/src/screens/sessions_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'It will need to sign in again to read your messages. If it isn\'t verified, encrypted messages only it could read are lost.'**
  String get itWillNeedToSignIn;

  /// In lib/src/screens/sessions_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Each of them will need to sign in again to read your messages.'**
  String get eachOfThemWillNeedTo;

  /// In lib/src/screens/sessions_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Signed out {deviceLabel}.'**
  String signedOut(Object deviceLabel);

  /// In lib/src/screens/sessions_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Signed out {devicesLength} sessions.'**
  String signedOutSessions(Object devicesLength);

  /// In lib/src/screens/sessions_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Finish signing out on your account page.'**
  String get finishSigningOutOnYourAccount;

  /// In lib/src/screens/sessions_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'This session'**
  String get thisSession;

  /// In lib/src/screens/sessions_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Other sessions — {othersLength}'**
  String otherSessions(Object othersLength);

  /// In lib/src/screens/sessions_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Sign out of the inactive session'**
  String get signOutOfTheInactiveSession;

  /// In lib/src/screens/sessions_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Sign out of {inactiveLength} inactive sessions'**
  String signOutOfInactiveSessions(Object inactiveLength);

  /// In lib/src/screens/sessions_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'No encryption'**
  String get noEncryption;

  /// In lib/src/screens/sessions_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Last active {ago}'**
  String lastActive(Object ago);

  /// In lib/src/screens/sessions_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Push notifications'**
  String get pushNotifications;

  /// In lib/src/screens/sessions_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'That password isn\'t right.'**
  String get thatPasswordIsntRight;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Off: set it up to keep your encrypted messages when you sign in somewhere new'**
  String get offSetItUpToKeep;

  /// Settings → Account security → Secure backup, while Miscord is still asking the server (or offline).
  ///
  /// In en, this message translates to:
  /// **'Checking whether your account has a backup…'**
  String get checkingForABackup;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'On. Make a new recovery key if you lost yours or think someone else has it'**
  String get onMakeANewRecoveryKey;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'App settings'**
  String get appSettings;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Uploads, where downloads go, and spelling and grammar in the message box'**
  String get uploadsWhereDownloadsGoAndSpelling;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Uploads, and spelling and grammar in the message box'**
  String get uploadsAndSpellingAndGrammarIn;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'When Miscord is closed'**
  String get whenMiscordIsClosed;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'On iPhone, messages notify you while Miscord is open, and for a little while after you leave it, until iOS puts it to sleep. Event reminders still come, as they\'re set ahead of time.'**
  String get onIphoneMessagesNotifyYouWhile;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'On this device notifications show while Miscord is running.'**
  String get onThisDeviceNotificationsShowWhile;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Install a UnifiedPush distributor, such as ntfy from F-Droid or Google Play, to use this.'**
  String get installAUnifiedpushDistributorSuchAs;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Direct messages'**
  String get directMessages;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Group DMs and channels'**
  String get groupDmsAndChannels;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'How often'**
  String get howOften;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Active in the last {m} min'**
  String activeInTheLastMin(Object m);

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Dark or light as your desktop is. Pick a theme for each.'**
  String get darkOrLightAsYourDesktop;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Turn on to go dark or light with your desktop.'**
  String get turnOnToGoDarkOr;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'When it\'s dark'**
  String get whenItsDark;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get dark;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'When it\'s light'**
  String get whenItsLight;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get light;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Add your own themes as JSON files in the themes folder: a name and colours, at least background, foreground and accent, or a gradient.'**
  String get addYourOwnThemesAsJson;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Your desktop doesn\'t share an accent colour.'**
  String get yourDesktopDoesntShareAnAccent;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'App icon'**
  String get appIcon;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'How Miscord looks in your app menu and launcher.'**
  String get howMiscordLooksInYourApp;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'How icons, avatars, buttons and panels are cut, on this device.'**
  String get howIconsAvatarsButtonsAndPanels;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'How messages are laid out, on this device.'**
  String get howMessagesAreLaidOutOn;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Avatars, with names above the messages.'**
  String get avatarsWithNamesAboveTheMessages;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'More on screen: a line each, with the time and name beside it.'**
  String get moreOnScreenALineEach;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Other people\'s flair'**
  String get otherPeoplesFlair;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'What people choose to stand out with. Turned off, it isn\'t shown to you, anywhere in Miscord.'**
  String get whatPeopleChooseToStandOut;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Less colour everywhere in Miscord: names, roles, themes and pictures.'**
  String get lessColourEverywhereInMiscordNames;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'On, because your system asks for less motion.'**
  String get onBecauseYourSystemAsksFor;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Avatar decorations and other flair stay still, and fewer things slide and fade.'**
  String get avatarDecorationsAndOtherFlairStay;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Only mine'**
  String get onlyMine;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Screen security'**
  String get screenSecurity;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'No screenshots or screen recordings of Miscord, and a blank card for it in the app switcher.'**
  String get noScreenshotsOrScreenRecordingsOf;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Incognito keyboard'**
  String get incognitoKeyboard;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Asks the keyboard not to learn from or suggest what you type in messages and searches. Most keyboards go along with it.'**
  String get asksTheKeyboardNotToLearn;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Blur pictures from strangers'**
  String get blurPicturesFromStrangers;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'In DMs from people you share no server with, pictures and videos stay blurred till you tap them. Kept on this device.'**
  String get inDmsFromPeopleYouShare;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Send read receipts'**
  String get sendReadReceipts;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Others see how far you\'ve read. Turned off, your receipts are private: your other devices still know what you\'ve read, nobody else does.'**
  String get othersSeeHowFarYouveRead;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Show read receipts'**
  String get showReadReceipts;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Little faces beside messages show who has read up to there. Just on this device; it doesn\'t change what others see of you.'**
  String get littleFacesBesideMessagesShowWho;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Show when you\'re typing'**
  String get showWhenYoureTyping;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Others see \"typing…\" while you write a message.'**
  String get othersSeeTypingWhileYouWrite;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'See the GIFs others send.'**
  String get seeTheGifsOthersSend;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Search GIFs and stickers, and see the ones others send. What you search for goes to {label}.'**
  String searchGifsAndStickersAndSee(Object label);

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'GIFs from {label}'**
  String gifsFrom(Object label);

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'{what} The site a GIF comes from sees your device\'s address when it loads. Turned off, GIFs show as links.'**
  String theSiteAGifComesFrom(Object what);

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Search GIFs on'**
  String get searchGifsOn;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Cards for links to code'**
  String get cardsForLinksToCode;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Issues, pull requests, commits and lines of code on GitHub, GitLab and Codeberg show as cards. Miscord asks the site about each link itself, so it sees your device\'s address and the link.'**
  String get issuesPullRequestsCommitsAndLines;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Play linked videos and songs'**
  String get playLinkedVideosAndSongs;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Links straight to a video or audio file (.mp4, .webm, .mp3…) get a player in the message. Nothing is fetched until you press play; then the site sees your device\'s address.'**
  String get linksStraightToAVideoOr;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Play videos in posts by themselves'**
  String get playVideosInPostsByThemselves;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Videos play once and GIFs loop, without sound, while they\'re on screen; tap one for sound. Store trailers wait for play. Off, nothing is fetched until you press play.'**
  String get videosPlayOnceAndGifsLoop;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Bluesky posts'**
  String get blueskyPosts;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Links to Bluesky posts show the post, its pictures and video. Miscord asks Bluesky about each link itself, so it sees your device\'s address and the link.'**
  String get linksToBlueskyPostsShowThe;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Fediverse posts: Mastodon, Lemmy, Misskey, Pixelfed, PeerTube'**
  String get fediversePostsMastodonLemmyMisskeyPixelfed;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Links to posts on Mastodon, Lemmy, PieFed, Misskey, Pixelfed and servers like them, and to PeerTube videos, show the post, its pictures and video. Miscord asks the post\'s server about each link itself, so it sees your device\'s address and the link.'**
  String get linksToPostsOnMastodonLemmy;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Streamable videos'**
  String get streamableVideos;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Links to Streamable videos play in the message. Miscord asks Streamable about each link itself, so it sees your device\'s address and the link.'**
  String get linksToStreamableVideosPlayIn;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'YouTube, Vimeo, TikTok, Twitch, Medal, Spotify, SoundCloud and Bandcamp'**
  String get youtubeVimeoTiktokTwitchMedalSpotify;

  /// Above a row of chips, one per site (YouTube, Vimeo…), in Settings → Privacy
  ///
  /// In en, this message translates to:
  /// **'Each site can be turned off by itself: its links then get an ordinary preview, and nothing is asked of it.'**
  String get embedSitesEach;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Links show the video or song\'s picture, title and who made it; play opens it on the site. Miscord asks the site about each link itself, so it sees your device\'s address and the link.'**
  String get linksShowTheVideoOrSongs;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Play them in Miscord'**
  String get playThemInMiscord;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Play starts the site\'s own player in the message instead of opening the site. The site sees your device\'s address, as it would in a browser; nothing it stores is kept from one play to the next.'**
  String get playStartsTheSitesOwnPlayer;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'X (Twitter) posts'**
  String get xTwitterPosts;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Links to X posts show who wrote them and what they say. Miscord asks about each link itself, so whoever it asks sees your device\'s address and the link.'**
  String get linksToXPostsShowWho;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Pictures and video through FxTwitter'**
  String get picturesAndVideoThroughFxtwitter;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'X only shares a post\'s text for free. FxTwitter, a third-party service, has its pictures, video and counts, so Miscord asks it first; off, only X is asked.'**
  String get xOnlySharesAPostsText;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Instagram posts'**
  String get instagramPosts;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Links to Instagram posts and reels show who posted them, the caption, pictures and video, from the page Instagram makes for other sites to show a post on. Miscord asks Instagram about each link itself, so Instagram sees your device\'s address and the link.'**
  String get linksToInstagramPostsAndReels;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Tumblr posts'**
  String get tumblrPosts;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Links to Tumblr posts show the post, its pictures and video. Miscord asks Tumblr about each link itself, so it sees your device\'s address and the link.'**
  String get linksToTumblrPostsShowThe;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Pinterest, DeviantArt and pixiv'**
  String get pinterestDeviantartAndPixiv;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Links to pins and artwork show the picture, its title and who made it. Miscord asks the site about each link itself, so it sees your device\'s address and the link.'**
  String get linksToPinsAndArtworkShow;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'pixiv only shows its pictures on its own pages. pixiv.re, a third-party service, fetches them for other apps, so it sees your device\'s address and the picture; off, pixiv cards have no pictures.'**
  String get pixivOnlyShowsItsPicturesOn;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Game stores'**
  String get gameStores;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Links to games on Steam, Epic, GOG, Xbox, PlayStation, Nintendo, Humble, itch.io and GamersGate show the price where you are, a sale and when it ends, the reviews and where it plays. Miscord asks the store about each link itself, so it sees your device\'s address and the link.'**
  String get linksToGamesOnSteamEpic;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'App stores'**
  String get appStores;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Links to apps on the App Store, Flathub, the Snap Store, F-Droid, IzzyOnDroid, Homebrew, the AUR, Open VSX and JetBrains Marketplace show the app\'s icon, who makes it, its version, rating and screenshots, and how to install it. Miscord asks the store about each link itself, so it sees your device\'s address and the link. Microsoft Store apps come with the game stores.'**
  String get linksToAppsOnTheApp;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Reddit and Imgur only answer apps with a key of their own. Bring yours and their posts show as cards too, asked from your device with your key; without one, their links get the ordinary preview.'**
  String get redditAndImgurOnlyAnswerApps;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Who can invite you'**
  String get whoCanInviteYou;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Blocked people'**
  String get blockedPeople;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Nobody. Block someone from their profile, the member list or one of their messages.'**
  String get nobodyBlockSomeoneFromTheirProfile;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'History for newcomers'**
  String get historyForNewcomers;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Someone who joins a channel after you can\'t read what was said before. Their Miscord asks the people who were there for it, and yours can send it: only for channels that share history with new members, and only to a device its owner has verified.'**
  String get someoneWhoJoinsAChannelAfter;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Open Miscord when you log in'**
  String get openMiscordWhenYouLogIn;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'So messages and calls reach you without opening it.'**
  String get soMessagesAndCallsReachYou;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Start in the tray'**
  String get startInTheTray;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'When it opens at login, Miscord waits in the system tray instead of opening a window.'**
  String get whenItOpensAtLoginMiscord;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'When it opens at login, Miscord waits in the system tray instead of opening a window, once there\'s a tray.'**
  String get whenItOpensAtLoginMiscord2;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'System tray'**
  String get systemTray;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Close to the tray'**
  String get closeToTheTray;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Closing the window keeps Miscord running in the system tray, for notifications and calls. Quit from the tray\'s menu.'**
  String get closingTheWindowKeepsMiscordRunning;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'In your Downloads, where your file manager finds them'**
  String get inYourDownloadsWhereYourFile;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'A folder you pick'**
  String get aFolderYouPick;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Every download goes there'**
  String get everyDownloadGoesThere;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'The folder is gone, or Miscord may no longer use it: pick another'**
  String get theFolderIsGoneOrMiscord;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Ask each time'**
  String get askEachTime;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Choose the place for every file'**
  String get chooseThePlaceForEveryFile;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Check spelling'**
  String get checkSpelling;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Misspelled words are underlined as you type, by your keyboard\'s spell checker.'**
  String get misspelledWordsAreUnderlinedAsYou;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'No dictionaries are installed. Install Hunspell dictionaries for your language (often a package called hunspell-en or similar), then restart Miscord.'**
  String get noDictionariesAreInstalledInstallHunspell;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Misspelled words are underlined in red as you type; right-click one for suggestions.'**
  String get misspelledWordsAreUnderlinedInRed;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Check grammar'**
  String get checkGrammar;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Grammar and style are underlined in blue, by Harper, in English. It runs on this computer; nothing is sent anywhere.'**
  String get grammarAndStyleAreUnderlinedIn;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Install Harper (harper-ls) to have grammar checked too, in English. It runs on this computer; nothing is sent anywhere.'**
  String get installHarperHarperLsToHave;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Not set: {site} links get the ordinary preview'**
  String notSetLinksGetTheOrdinary(Object site);

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Set: {site} posts show as cards'**
  String setPostsShowAsCards(Object site);

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Change'**
  String get change2;

  /// In lib/src/screens/voice_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Mic test'**
  String get micTest;

  /// In lib/src/screens/voice_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Miscord isn\'t allowed to use the microphone. Allow it in Android\'s settings for the app.'**
  String get miscordIsntAllowedToUseThe;

  /// In lib/src/screens/voice_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'You\'re hearing yourself as others will, filters and all.'**
  String get youreHearingYourselfAsOthersWill;

  /// In lib/src/screens/voice_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Say something: the bar lights up when you\'d be heard.'**
  String get saySomethingTheBarLightsUp;

  /// In lib/src/screens/voice_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Stop hearing myself'**
  String get stopHearingMyself;

  /// In lib/src/screens/voice_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Hear myself'**
  String get hearMyself;

  /// In lib/src/screens/voice_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Input mode'**
  String get inputMode;

  /// In lib/src/screens/voice_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Voice activity'**
  String get voiceActivity;

  /// In lib/src/screens/voice_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Push to talk'**
  String get pushToTalk;

  /// In lib/src/screens/voice_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Input sensitivity'**
  String get inputSensitivity;

  /// In lib/src/screens/voice_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Voice processing'**
  String get voiceProcessing;

  /// In lib/src/screens/voice_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Shortcut anywhere'**
  String get shortcutAnywhere;

  /// In lib/src/screens/voice_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Not set: your desktop asks for the keys, or set them in its shortcut settings.'**
  String get notSetYourDesktopAsksFor;

  /// In lib/src/screens/voice_settings.dart: push to talk's key on Windows, heard whichever app is focused.
  ///
  /// In en, this message translates to:
  /// **'Key, in any app'**
  String get keyInAnyApp;

  /// In lib/src/screens/voice_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Key while Miscord is focused'**
  String get keyWhileMiscordIsFocused;

  /// In lib/src/screens/voice_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Press a key… (Esc to cancel)'**
  String get pressAKeyEscToCancel;

  /// In lib/src/screens/voice_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t use the camera: {errorText}'**
  String couldntUseTheCamera(Object errorText);

  /// In lib/src/screens/voice_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'See how you look before you turn it on.'**
  String get seeHowYouLookBeforeYou;

  /// In lib/src/screens/voice_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Stop video test'**
  String get stopVideoTest;

  /// In lib/src/screens/voice_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Test video'**
  String get testVideo;

  /// In lib/src/screens/voice_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Default'**
  String get defaultLabel;

  /// In lib/src/screens/voice_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Microphone: speaking'**
  String get microphoneSpeaking;

  /// In lib/src/screens/voice_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Microphone: quiet'**
  String get microphoneQuiet;

  /// In lib/src/widgets/active_now.dart.
  ///
  /// In en, this message translates to:
  /// **'A voice channel'**
  String get aVoiceChannel;

  /// In lib/src/widgets/activity_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Share what you\'re playing'**
  String get shareWhatYourePlaying;

  /// In lib/src/widgets/activity_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Your computers say what music or game is on, beside your status, on your profile and in other apps that show rich presence. Each device says only what it sees: a song paused on one doesn\'t hide one playing on another.'**
  String get yourComputersSayWhatMusicOr;

  /// In lib/src/widgets/activity_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'From the players on your computer (Linux and Windows): Spotify, Elisa, foobar2000 and the like'**
  String get fromThePlayersOnYourComputer;

  /// In lib/src/widgets/activity_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Music in web browsers'**
  String get musicInWebBrowsers;

  /// In lib/src/widgets/activity_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'A browser\'s tab may be a video or a call rather than music, so it\'s off unless you want it'**
  String get aBrowsersTabMayBeA;

  /// In lib/src/widgets/activity_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Started from Steam (Linux and Windows), Lutris or Heroic on Linux, or one you\'ve added below. Games that tell Discord what they\'re doing are heard too, while no Discord is open'**
  String get startedFromSteamLinuxAndWindows;

  /// In lib/src/widgets/activity_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Hear games while Discord is open too'**
  String get hearGamesWhileDiscordIsOpen;

  /// In lib/src/widgets/activity_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Miscord keeps listening when Discord (or Vesktop and the like) starts, and passes each game on to it just as the game said it, so both show what you\'re doing. Miscord has to start before Discord: when Discord was there first, games go to it alone.'**
  String get miscordKeepsListeningWhenDiscordOr;

  /// In lib/src/widgets/activity_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'On your messages too'**
  String get onYourMessagesToo;

  /// In lib/src/widgets/activity_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Each message you send keeps what was on as you sent it, for those who show it beside your name. It stays on the message after the song or game ends'**
  String get eachMessageYouSendKeepsWhat;

  /// In lib/src/widgets/activity_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Where it\'s shown'**
  String get whereItsShown;

  /// In lib/src/widgets/activity_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Servers you choose'**
  String get serversYouChoose;

  /// In lib/src/widgets/activity_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Each server turned on below sees it, in Miscord. Other apps, such as Element, see only your profile.'**
  String get eachServerTurnedOnBelowSees;

  /// In lib/src/widgets/activity_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'On your profile, which everyone in a server or DM with you can see, in Miscord and in other apps such as Element.'**
  String get onYourProfileWhichEveryoneIn;

  /// In lib/src/widgets/activity_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Your profile'**
  String get yourProfile;

  /// In lib/src/widgets/activity_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'For DMs, and anyone who looks you up, in any app. Off, other apps don\'t see it at all'**
  String get forDmsAndAnyoneWhoLooks;

  /// In lib/src/widgets/activity_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Servers you join later'**
  String get serversYouJoinLater;

  /// In lib/src/widgets/activity_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Whether a server you join is shown it until you choose'**
  String get whetherAServerYouJoinIs;

  /// In lib/src/widgets/activity_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Its admins haven\'t let members show this there yet: it\'s in its server settings'**
  String get itsAdminsHaventLetMembersShow;

  /// In lib/src/widgets/activity_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Never show'**
  String get neverShow;

  /// In lib/src/widgets/activity_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Games and players by name, such as \"Firefox\" or a game you\'d rather keep to yourself.'**
  String get gamesAndPlayersByNameSuch;

  /// In lib/src/widgets/activity_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Show {name} again'**
  String showAgain(Object name);

  /// In lib/src/widgets/activity_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Games you add'**
  String get gamesYouAdd;

  /// In lib/src/widgets/activity_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'A game no launcher tells us about, known by its program. While it runs, it\'s shown by the name you give it, on each of your computers.'**
  String get aGameNoLauncherTellsUs;

  /// In lib/src/widgets/activity_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Name it'**
  String get nameIt;

  /// In lib/src/widgets/activity_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'You don\'t share what you\'re playing: that\'s in Settings → Activity'**
  String get youDontShareWhatYourePlaying;

  /// In lib/src/widgets/activity_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Its admins haven\'t let members show this here yet: it\'s in its server settings'**
  String get itsAdminsHaventLetMembersShow2;

  /// In lib/src/widgets/activity_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Music and games, to this server\'s members, in Miscord'**
  String get musicAndGamesToThisServers;

  /// In lib/src/widgets/activity_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Turning it off here shows it only in the servers you choose, from Settings → Activity'**
  String get turningItOffHereShowsIt;

  /// In lib/src/widgets/app_lock_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Turn the lock off'**
  String get turnTheLockOff;

  /// In lib/src/widgets/app_lock_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Change your PIN'**
  String get changeYourPin;

  /// In lib/src/widgets/app_lock_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'As soon as I leave'**
  String get asSoonAsILeave;

  /// In lib/src/widgets/app_lock_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'After an hour away'**
  String get afterAnHourAway;

  /// In lib/src/widgets/app_lock_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'After a minute away'**
  String get afterAMinuteAway;

  /// In lib/src/widgets/app_lock_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'After {m} minutes away'**
  String afterMinutesAway(Object m);

  /// In lib/src/widgets/app_lock_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Use your fingerprint or face for Miscord'**
  String get useYourFingerprintOrFaceFor;

  /// In lib/src/widgets/app_lock_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'At least {min} digits'**
  String atLeastDigits(Object min);

  /// In lib/src/widgets/app_lock_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'That\'s not it'**
  String get thatsNotIt;

  /// In lib/src/widgets/automod.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t agree: {errorText}'**
  String couldntAgree(Object errorText);

  /// In lib/src/widgets/automod.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load AutoMod: {errorText}'**
  String couldntLoadAutomod(Object errorText);

  /// In lib/src/widgets/automod.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t add AutoMod: {errorText}'**
  String couldntAddAutomod(Object errorText);

  /// In lib/src/widgets/automod.dart.
  ///
  /// In en, this message translates to:
  /// **'Write the rules newcomers agree to, or turn the join gate off.'**
  String get writeTheRulesNewcomersAgreeTo;

  /// In lib/src/widgets/automod.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save: {errorText}'**
  String couldntSave(Object errorText);

  /// In lib/src/widgets/automod.dart.
  ///
  /// In en, this message translates to:
  /// **'Your homeserver doesn\'t offer AutoMod\'s bot, so these rules are kept but nothing enforces them.'**
  String get yourHomeserverDoesntOfferAutomodsBot;

  /// In lib/src/widgets/automod.dart.
  ///
  /// In en, this message translates to:
  /// **'AutoMod isn\'t in this server yet.'**
  String get automodIsntInThisServerYet;

  /// In lib/src/widgets/automod.dart.
  ///
  /// In en, this message translates to:
  /// **'AutoMod is in {channelsLength} of this server\'s rooms.'**
  String automodIsInOfThisServers(Object channelsLength);

  /// In lib/src/widgets/automod.dart.
  ///
  /// In en, this message translates to:
  /// **'Add AutoMod'**
  String get addAutomod;

  /// In lib/src/widgets/automod.dart.
  ///
  /// In en, this message translates to:
  /// **'Add to every channel'**
  String get addToEveryChannel;

  /// In lib/src/widgets/automod.dart.
  ///
  /// In en, this message translates to:
  /// **'No wait'**
  String get noWait;

  /// In lib/src/widgets/automod.dart.
  ///
  /// In en, this message translates to:
  /// **'Not a pattern: {p}'**
  String notAPattern(Object p);

  /// In lib/src/widgets/automod.dart.
  ///
  /// In en, this message translates to:
  /// **'Add at least one.'**
  String get addAtLeastOne;

  /// In lib/src/widgets/automod.dart.
  ///
  /// In en, this message translates to:
  /// **'Name (optional)'**
  String get nameOptional;

  /// In lib/src/widgets/automod.dart.
  ///
  /// In en, this message translates to:
  /// **'One a line: badword, scam*, free nitro'**
  String get oneALineBadwordScamFree;

  /// In lib/src/widgets/automod.dart.
  ///
  /// In en, this message translates to:
  /// **'Allowed domains, one a line: example.org'**
  String get allowedDomainsOneALineExample;

  /// In lib/src/widgets/automod.dart.
  ///
  /// In en, this message translates to:
  /// **'Their subdomains are allowed too'**
  String get theirSubdomainsAreAllowedToo;

  /// In lib/src/widgets/automod.dart.
  ///
  /// In en, this message translates to:
  /// **'Mentions allowed in one message (@room counts as one)'**
  String get mentionsAllowedInOneMessageRoom;

  /// In lib/src/widgets/bots.dart.
  ///
  /// In en, this message translates to:
  /// **'Not in any channel'**
  String get notInAnyChannel;

  /// In lib/src/widgets/bots.dart.
  ///
  /// In en, this message translates to:
  /// **'Add {botName}'**
  String add5(Object botName);

  /// In lib/src/widgets/bots.dart.
  ///
  /// In en, this message translates to:
  /// **'Pick the channels it\'s in. Unticking one takes it out.'**
  String get pickTheChannelsItsInUnticking;

  /// In lib/src/widgets/calendar_feed.dart.
  ///
  /// In en, this message translates to:
  /// **'Nothing on this device opens that kind of link. Copy it instead.'**
  String get nothingOnThisDeviceOpensThat;

  /// In lib/src/widgets/calendar_feed.dart.
  ///
  /// In en, this message translates to:
  /// **'The feed is stopped. Calendars subscribed to it stop getting {name}\'s events.'**
  String theFeedIsStoppedCalendarsSubscribed(Object name);

  /// In lib/src/widgets/calendar_feed.dart.
  ///
  /// In en, this message translates to:
  /// **'Your calendar app shows {name}\'s events and keeps them up to date: new ones, changes and cancellations show up there by themselves, within a few hours.'**
  String yourCalendarAppShowsSEvents(Object name);

  /// In lib/src/widgets/calendar_feed.dart.
  ///
  /// In en, this message translates to:
  /// **'Start again'**
  String get startAgain;

  /// In lib/src/widgets/call_link_dialog.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t end it: {errorText}'**
  String couldntEndIt(Object errorText);

  /// In lib/src/widgets/call_link_dialog.dart.
  ///
  /// In en, this message translates to:
  /// **'Make a link'**
  String get makeALink;

  /// In lib/src/widgets/call_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Speakers'**
  String get speakers;

  /// In lib/src/widgets/call_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Sound'**
  String get sound;

  /// In lib/src/widgets/call_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Takes out fans, keyboards and hum'**
  String get takesOutFansKeyboardsAndHum;

  /// In lib/src/widgets/call_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Desk knocks and breathing on the mic'**
  String get deskKnocksAndBreathingOnThe;

  /// In lib/src/widgets/call_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Others don\'t hear themselves through your speakers'**
  String get othersDontHearThemselvesThroughYour;

  /// In lib/src/widgets/call_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Automatic gain'**
  String get automaticGain;

  /// No description provided for @goLiveQuality.
  ///
  /// In en, this message translates to:
  /// **'Quality'**
  String get goLiveQuality;

  /// No description provided for @goLiveQualityIs.
  ///
  /// In en, this message translates to:
  /// **'Quality: {quality}'**
  String goLiveQualityIs(String quality);

  /// No description provided for @goLiveResolution.
  ///
  /// In en, this message translates to:
  /// **'{height}p, {fps} fps'**
  String goLiveResolution(int height, int fps);

  /// No description provided for @goLiveSource.
  ///
  /// In en, this message translates to:
  /// **'Source, {fps} fps'**
  String goLiveSource(int fps);

  /// No description provided for @musicMode.
  ///
  /// In en, this message translates to:
  /// **'Music mode'**
  String get musicMode;

  /// No description provided for @musicModeHint.
  ///
  /// In en, this message translates to:
  /// **'For an instrument or a game\'s sound: your microphone as it is, in stereo, without the processing below, at 128 kbps or better. Wear headphones'**
  String get musicModeHint;

  /// In lib/src/widgets/call_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Evens out a quiet or loud voice'**
  String get evensOutAQuietOrLoud;

  /// In lib/src/widgets/call_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Unmute {name}'**
  String unmute(Object name);

  /// In lib/src/widgets/call_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Mute {name} for you'**
  String muteForYou(Object name);

  /// In lib/src/widgets/call_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Everyone in the call hears it.'**
  String get everyoneInTheCallHearsIt;

  /// In lib/src/widgets/call_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Undeafen to play sounds.'**
  String get undeafenToPlaySounds;

  /// In lib/src/widgets/call_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Unmute to play sounds: the others wouldn\'t hear them.'**
  String get unmuteToPlaySoundsTheOthers;

  /// In lib/src/widgets/call_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Join a call to play sounds.'**
  String get joinACallToPlaySounds;

  /// In lib/src/widgets/call_stage.dart.
  ///
  /// In en, this message translates to:
  /// **'Screen\'s sound: {errorText}'**
  String screensSound(Object errorText);

  /// In lib/src/widgets/call_stage.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t open a window for the call: {errorText}'**
  String couldntOpenAWindowForThe(Object errorText);

  /// In lib/src/widgets/call_stage.dart.
  ///
  /// In en, this message translates to:
  /// **'Your stream'**
  String get yourStream;

  /// In lib/src/widgets/call_stage.dart.
  ///
  /// In en, this message translates to:
  /// **'Your screen'**
  String get yourScreen;

  /// In lib/src/widgets/call_stage.dart.
  ///
  /// In en, this message translates to:
  /// **'Your camera'**
  String get yourCamera;

  /// In lib/src/widgets/call_stage.dart.
  ///
  /// In en, this message translates to:
  /// **'Stream volume'**
  String get streamVolume;

  /// In lib/src/widgets/call_stage.dart.
  ///
  /// In en, this message translates to:
  /// **'Unmute'**
  String get unmute2;

  /// In lib/src/widgets/call_stage.dart.
  ///
  /// In en, this message translates to:
  /// **'Mute'**
  String get mute;

  /// In lib/src/widgets/call_stage.dart.
  ///
  /// In en, this message translates to:
  /// **'Undeafen'**
  String get undeafen;

  /// In lib/src/widgets/call_stage.dart.
  ///
  /// In en, this message translates to:
  /// **'Deafen'**
  String get deafen;

  /// In lib/src/widgets/catch_up.dart.
  ///
  /// In en, this message translates to:
  /// **'Everywhere'**
  String get everywhere;

  /// In lib/src/widgets/catch_up.dart.
  ///
  /// In en, this message translates to:
  /// **'Nothing new here'**
  String get nothingNewHere;

  /// In lib/src/widgets/catch_up.dart.
  ///
  /// In en, this message translates to:
  /// **'You\'re all caught up'**
  String get youreAllCaughtUp;

  /// In lib/src/widgets/catch_up.dart.
  ///
  /// In en, this message translates to:
  /// **'Pick All to see the rest.'**
  String get pickAllToSeeTheRest;

  /// In lib/src/widgets/catch_up.dart.
  ///
  /// In en, this message translates to:
  /// **'New messages in your channels and DMs show up here until you\'ve read them. Muted ones stay out.'**
  String get newMessagesInYourChannelsAnd;

  /// In lib/src/widgets/catch_up.dart.
  ///
  /// In en, this message translates to:
  /// **'Message {placeName}'**
  String message3(Object placeName);

  /// In lib/src/widgets/channel_list.dart.
  ///
  /// In en, this message translates to:
  /// **'Live'**
  String get live2;

  /// In lib/src/widgets/channel_list.dart.
  ///
  /// In en, this message translates to:
  /// **'Unnamed'**
  String get unnamed;

  /// In lib/src/widgets/channel_list.dart.
  ///
  /// In en, this message translates to:
  /// **'Edit category'**
  String get editCategory;

  /// In lib/src/widgets/channel_list.dart.
  ///
  /// In en, this message translates to:
  /// **'As the server'**
  String get asTheServer;

  /// In lib/src/widgets/channel_list.dart.
  ///
  /// In en, this message translates to:
  /// **'Get a call link'**
  String get getACallLink;

  /// In lib/src/widgets/channel_list.dart.
  ///
  /// In en, this message translates to:
  /// **'Unknown channel'**
  String get unknownChannel;

  /// In lib/src/widgets/channel_list.dart.
  ///
  /// In en, this message translates to:
  /// **'Share server'**
  String get shareServer;

  /// In lib/src/widgets/channel_list.dart.
  ///
  /// In en, this message translates to:
  /// **'Copy server link'**
  String get copyServerLink;

  /// In lib/src/widgets/channel_list.dart.
  ///
  /// In en, this message translates to:
  /// **'Arrange channels'**
  String get arrangeChannels;

  /// In lib/src/widgets/channel_list.dart.
  ///
  /// In en, this message translates to:
  /// **'Server activity'**
  String get serverActivity;

  /// In lib/src/widgets/channel_list.dart.
  ///
  /// In en, this message translates to:
  /// **'Copy server ID'**
  String get copyServerId;

  /// In lib/src/widgets/chat_folders.dart.
  ///
  /// In en, this message translates to:
  /// **'New folder'**
  String get newFolder;

  /// In lib/src/widgets/chat_folders.dart.
  ///
  /// In en, this message translates to:
  /// **'Change folder'**
  String get changeFolder;

  /// In lib/src/widgets/chat_folders.dart.
  ///
  /// In en, this message translates to:
  /// **'EVERY ONE OF THESE'**
  String get everyOneOfThese;

  /// In lib/src/widgets/chat_folders.dart.
  ///
  /// In en, this message translates to:
  /// **'One-to-one messages'**
  String get oneToOneMessages;

  /// In lib/src/widgets/chat_folders.dart.
  ///
  /// In en, this message translates to:
  /// **'Group messages'**
  String get groupMessages;

  /// In lib/src/widgets/chat_folders.dart.
  ///
  /// In en, this message translates to:
  /// **'Rooms in no server'**
  String get roomsInNoServer;

  /// In lib/src/widgets/chat_folders.dart.
  ///
  /// In en, this message translates to:
  /// **'LEAVE OUT'**
  String get leaveOut;

  /// In lib/src/widgets/chat_folders.dart.
  ///
  /// In en, this message translates to:
  /// **'Make it'**
  String get makeIt;

  /// In lib/src/widgets/chat_preview.dart.
  ///
  /// In en, this message translates to:
  /// **'Is anyone up for a game tonight?'**
  String get isAnyoneUpForAGame;

  /// In lib/src/widgets/chat_preview.dart.
  ///
  /// In en, this message translates to:
  /// **'Thinking around eight.'**
  String get thinkingAroundEight;

  /// In lib/src/widgets/chat_preview.dart.
  ///
  /// In en, this message translates to:
  /// **'Count me in! I\'ll bring snacks 🍿'**
  String get countMeInIllBringSnacks;

  /// In lib/src/widgets/chat_preview.dart.
  ///
  /// In en, this message translates to:
  /// **'The Crunch'**
  String get theCrunch;

  /// In lib/src/widgets/delete_account.dart.
  ///
  /// In en, this message translates to:
  /// **'Enter your password to delete your account. This is the last step.'**
  String get enterYourPasswordToDeleteYour;

  /// In lib/src/widgets/delete_account.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t delete it: {errorText}'**
  String couldntDeleteIt(Object errorText);

  /// In lib/src/widgets/delete_account.dart.
  ///
  /// In en, this message translates to:
  /// **'What goes'**
  String get whatGoes;

  /// In lib/src/widgets/delete_account.dart.
  ///
  /// In en, this message translates to:
  /// **'You\'re signed out on every device, and Miscord forgets the account here.'**
  String get youreSignedOutOnEveryDevice;

  /// In lib/src/widgets/delete_account.dart.
  ///
  /// In en, this message translates to:
  /// **'You leave every server, channel, group and DM.'**
  String get youLeaveEveryServerChannelGroup;

  /// In lib/src/widgets/delete_account.dart.
  ///
  /// In en, this message translates to:
  /// **'Nobody can take {userId} again, you included.'**
  String nobodyCanTakeAgainYouIncluded(Object userId);

  /// In lib/src/widgets/delete_account.dart.
  ///
  /// In en, this message translates to:
  /// **'What stays'**
  String get whatStays;

  /// In lib/src/widgets/delete_account.dart.
  ///
  /// In en, this message translates to:
  /// **'Messages, pictures and files you sent stay with everyone who has them, under your name. Deleting them one by one first is the only way to take them back.'**
  String get messagesPicturesAndFilesYouSent;

  /// In lib/src/widgets/delete_account.dart.
  ///
  /// In en, this message translates to:
  /// **'Servers carry on without you. Where you\'re the only admin, make someone else one first, or nobody can manage it afterwards.'**
  String get serversCarryOnWithoutYouWhere;

  /// In lib/src/widgets/delete_account.dart.
  ///
  /// In en, this message translates to:
  /// **'Continue on your account page'**
  String get continueOnYourAccountPage;

  /// In lib/src/widgets/desktop_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Scripts and shortcuts'**
  String get scriptsAndShortcuts;

  /// In lib/src/widgets/desktop_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Your own programs on this computer can mute and deafen, push to talk, leave the call, set your status and what you\'re playing, and open rooms; and see unread counts and whether you\'re in a call. Never your messages. For desktop shortcuts, Stream Deck and scripts.'**
  String get yourOwnProgramsOnThisComputer;

  /// In lib/src/widgets/desktop_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Programs can also use D-Bus: app.miscord.miscord.Api on the session bus.'**
  String get programsCanAlsoUseDBus;

  /// In lib/src/widgets/desktop_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Do Not Disturb'**
  String get doNotDisturb;

  /// In lib/src/widgets/desktop_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Your channels, DMs and rooms come up in KRunner by name, and open here when picked.'**
  String get yourChannelsDmsAndRoomsCome;

  /// In lib/src/widgets/desktop_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'The screen doesn\'t dim, lock or sleep while you\'re in a call.'**
  String get theScreenDoesntDimLockOr;

  /// In lib/src/widgets/desktop_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Your phone\'s calls'**
  String get yourPhonesCalls;

  /// In lib/src/widgets/desktop_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Voice messages and videos playing here answer media keys and the desktop\'s media controls. So does your call: pausing it deafens you, playing it hears again, and KDE Connect pauses it while your phone rings.'**
  String get voiceMessagesAndVideosPlayingHere;

  /// In lib/src/widgets/desktop_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Follow Windows\' quiet times'**
  String get followWindowsQuietTimes;

  /// In lib/src/widgets/desktop_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Follow the desktop\'s Do Not Disturb'**
  String get followTheDesktopsDoNotDisturb;

  /// In lib/src/widgets/desktop_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Your status turns to Do Not Disturb while you present, or in Windows\' quiet hours, and back after.'**
  String get yourStatusTurnsToDoNot;

  /// In lib/src/widgets/desktop_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Your status turns to Do Not Disturb while Plasma\'s or GNOME\'s is on, and back after.'**
  String get yourStatusTurnsToDoNot2;

  /// In lib/src/widgets/desktop_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'While you\'re on Do Not Disturb in Miscord, Plasma keeps its notifications quiet too.'**
  String get whileYoureOnDoNotDisturb;

  /// In lib/src/widgets/desktop_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Others see you as idle as soon as you lock the screen, not ten minutes later.'**
  String get othersSeeYouAsIdleAs;

  /// In lib/src/widgets/discord_bring_over.dart.
  ///
  /// In en, this message translates to:
  /// **'Server Members Intent'**
  String get serverMembersIntent;

  /// In lib/src/widgets/discord_bring_over.dart.
  ///
  /// In en, this message translates to:
  /// **'Message Content Intent'**
  String get messageContentIntent;

  /// In lib/src/widgets/discord_bring_over.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t reach the Discord bridge: {errorText}'**
  String couldntReachTheDiscordBridge(Object errorText);

  /// In lib/src/widgets/discord_bring_over.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t take the bot back: {errorText}'**
  String couldntTakeTheBotBack(Object errorText);

  /// In lib/src/widgets/discord_bring_over.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t bring {guildName} over: {errorText}'**
  String couldntBringOver(Object guildName, Object errorText);

  /// In lib/src/widgets/discord_bring_over.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t open {url}'**
  String couldntOpen2(Object url);

  /// In lib/src/widgets/discord_bring_over.dart.
  ///
  /// In en, this message translates to:
  /// **'Pick the server'**
  String get pickTheServer;

  /// In lib/src/widgets/discord_bring_over.dart.
  ///
  /// In en, this message translates to:
  /// **'It arrives with its channels and recent messages, and Discord\'s side keeps talking with this one while people move. First, the server needs a bot of its own: whoever owns it on Discord makes one, once.'**
  String get itArrivesWithItsChannelsAnd;

  /// In lib/src/widgets/discord_bring_over.dart.
  ///
  /// In en, this message translates to:
  /// **'Open it'**
  String get openIt;

  /// In lib/src/widgets/discord_bring_over.dart.
  ///
  /// In en, this message translates to:
  /// **'Bring over'**
  String get bringOver;

  /// Part of a sentence, with the rest in bold beside it: Followed by "New Application", in bold, as Discord's site says it.
  ///
  /// In en, this message translates to:
  /// **'In Discord\'s Developer Portal, make a '**
  String get inDiscordsDeveloperPortalMakeA;

  /// In lib/src/widgets/discord_bring_over.dart.
  ///
  /// In en, this message translates to:
  /// **'New Application'**
  String get newApplication;

  /// In lib/src/widgets/discord_bring_over.dart.
  ///
  /// In en, this message translates to:
  /// **', named for your community.'**
  String get namedForYourCommunity;

  /// In lib/src/widgets/discord_bring_over.dart.
  ///
  /// In en, this message translates to:
  /// **', and save.'**
  String get andSave;

  /// Part of a sentence, with the rest in bold beside it: "Bot" is the name of a page in Discord's Developer Portal; followed by a setting's name in bold.
  ///
  /// In en, this message translates to:
  /// **'Still under Bot, '**
  String get stillUnderBot;

  /// In lib/src/widgets/discord_bring_over.dart.
  ///
  /// In en, this message translates to:
  /// **'Reset Token'**
  String get resetToken;

  /// In lib/src/widgets/discord_bring_over.dart.
  ///
  /// In en, this message translates to:
  /// **', copy it, and paste it here.'**
  String get copyItAndPasteItHere;

  /// In lib/src/widgets/discord_bring_over.dart.
  ///
  /// In en, this message translates to:
  /// **'Bot token'**
  String get botToken;

  /// In lib/src/widgets/discord_bring_over.dart.
  ///
  /// In en, this message translates to:
  /// **'Servers the bot is in'**
  String get serversTheBotIsIn;

  /// In lib/src/widgets/discord_bring_over.dart.
  ///
  /// In en, this message translates to:
  /// **'Waiting for the bot to join one: open the link above, pick your server in Discord and authorize it.'**
  String get waitingForTheBotToJoin;

  /// In lib/src/widgets/discord_bring_over.dart.
  ///
  /// In en, this message translates to:
  /// **'Waiting for the bot to join one. Add it to your Discord server from its page in the Developer Portal (OAuth2, then URL Generator, with the bot scope), and it shows here.'**
  String get waitingForTheBotToJoin2;

  /// In lib/src/widgets/discord_moving.dart.
  ///
  /// In en, this message translates to:
  /// **'Posted in Discord.'**
  String get postedInDiscord;

  /// In lib/src/widgets/discord_moving.dart.
  ///
  /// In en, this message translates to:
  /// **'Everyone on Discord has their link already.'**
  String get everyoneOnDiscordHasTheirLink;

  /// In lib/src/widgets/discord_moving.dart.
  ///
  /// In en, this message translates to:
  /// **'Nobody has asked for their link yet.'**
  String get nobodyHasAskedForTheirLink;

  /// In lib/src/widgets/discord_moving.dart.
  ///
  /// In en, this message translates to:
  /// **'TELL EVERYONE'**
  String get tellEveryone;

  /// In lib/src/widgets/discord_moving.dart.
  ///
  /// In en, this message translates to:
  /// **'DMs go to everyone who hasn\'t moved or had one yet, a second apart.'**
  String get dmsGoToEveryoneWhoHasnt;

  /// In lib/src/widgets/discord_moving.dart.
  ///
  /// In en, this message translates to:
  /// **'DISCORD\'S SIDE'**
  String get discordsSide;

  /// In lib/src/widgets/discord_moving.dart.
  ///
  /// In en, this message translates to:
  /// **'This link has been used'**
  String get thisLinkHasBeenUsed;

  /// In lib/src/widgets/discord_moving.dart.
  ///
  /// In en, this message translates to:
  /// **'Joining {guild} as {infoName}'**
  String joiningAs(Object guild, Object infoName);

  /// In lib/src/widgets/discord_moving.dart.
  ///
  /// In en, this message translates to:
  /// **'Sign in with the account that used it, and {guild} is there.'**
  String signInWithTheAccountThat(Object guild);

  /// In lib/src/widgets/discord_moving.dart.
  ///
  /// In en, this message translates to:
  /// **'Sign in, or make an account, and you\'ll be in {guild} with your roles.'**
  String signInOrMakeAnAccount(Object guild);

  /// In lib/src/widgets/dm_actions.dart.
  ///
  /// In en, this message translates to:
  /// **'Accept friend request'**
  String get acceptFriendRequest;

  /// In lib/src/widgets/dm_actions.dart.
  ///
  /// In en, this message translates to:
  /// **'Ignore friend request'**
  String get ignoreFriendRequest;

  /// In lib/src/widgets/dm_actions.dart.
  ///
  /// In en, this message translates to:
  /// **'Cancel friend request'**
  String get cancelFriendRequest;

  /// In lib/src/widgets/dm_actions.dart.
  ///
  /// In en, this message translates to:
  /// **'Unpin from sidebar'**
  String get unpinFromSidebar;

  /// In lib/src/widgets/dm_actions.dart.
  ///
  /// In en, this message translates to:
  /// **'Pin to sidebar'**
  String get pinToSidebar;

  /// In lib/src/widgets/dm_actions.dart.
  ///
  /// In en, this message translates to:
  /// **'Close DM'**
  String get closeDm;

  /// In lib/src/widgets/emoji_picker.dart.
  ///
  /// In en, this message translates to:
  /// **'Frequently Used'**
  String get frequentlyUsed;

  /// In lib/src/widgets/emoji_verification.dart.
  ///
  /// In en, this message translates to:
  /// **'Waiting for {other} to accept. The request is in your DM with them.'**
  String waitingForToAcceptTheRequest(Object other);

  /// In lib/src/widgets/emoji_verification.dart.
  ///
  /// In en, this message translates to:
  /// **'Open Miscord, or Element, on {other} and accept the request there. It\'s waiting for you.'**
  String openMiscordOrElementOnAnd(Object other);

  /// In lib/src/widgets/emoji_verification.dart.
  ///
  /// In en, this message translates to:
  /// **'Another of your sessions asks to be verified, but this one can\'t vouch for it: it doesn\'t hold your account\'s keys, so matching emoji here wouldn\'t verify it. Accept on a session verified with your recovery key instead, or verify this one with the key first (Element calls it the Security Key).'**
  String get anotherOfYourSessionsAsksTo;

  /// In lib/src/widgets/emoji_verification.dart.
  ///
  /// In en, this message translates to:
  /// **'{other} wants to verify you. Compare the emoji together, in person or on a call, so you know nobody\'s in between.'**
  String wantsToVerifyYouCompareThe(Object other);

  /// In lib/src/widgets/emoji_verification.dart.
  ///
  /// In en, this message translates to:
  /// **'Another of your sessions asks to be verified. Accept on this device only if you just asked for it.'**
  String get anotherOfYourSessionsAsksTo2;

  /// In lib/src/widgets/emoji_verification.dart.
  ///
  /// In en, this message translates to:
  /// **'Getting the emoji…'**
  String get gettingTheEmoji;

  /// In lib/src/widgets/emoji_verification.dart.
  ///
  /// In en, this message translates to:
  /// **'Check that {other} sees these emoji, in this order.'**
  String checkThatSeesTheseEmojiIn(Object other);

  /// In lib/src/widgets/emoji_verification.dart.
  ///
  /// In en, this message translates to:
  /// **'Check that {other} shows these emoji, in this order.'**
  String checkThatShowsTheseEmojiIn(Object other);

  /// In lib/src/widgets/emoji_verification.dart.
  ///
  /// In en, this message translates to:
  /// **'Waiting for {other} to say they match too…'**
  String waitingForToSayTheyMatch(Object other);

  /// In lib/src/widgets/emoji_verification.dart.
  ///
  /// In en, this message translates to:
  /// **'They match. Waiting for your other session to vouch for this one…'**
  String get theyMatchWaitingForYourOther;

  /// In lib/src/widgets/emoji_verification.dart.
  ///
  /// In en, this message translates to:
  /// **'The emoji matched, but this session still isn\'t trusted. Your other session vouches for it only if it holds your account\'s keys: a session verified with the recovery key does, one verified by matching emoji doesn\'t. If yours was verified with the key, make sure both are on the latest Miscord and try again, and send the logs from both (Settings → Troubleshooting) if it still fails. Verifying here with your recovery key (Element calls it the Security Key) always works.'**
  String get theEmojiMatchedButThisSession;

  /// In lib/src/widgets/emoji_verification.dart.
  ///
  /// In en, this message translates to:
  /// **'{other} is verified. Their sessions are trusted, and you\'ll be told if that changes.'**
  String isVerifiedTheirSessionsAreTrusted(Object other);

  /// In lib/src/widgets/emoji_verification.dart.
  ///
  /// In en, this message translates to:
  /// **'Verified. Your sessions trust each other, and encrypted messages will decrypt here.'**
  String get verifiedYourSessionsTrustEachOther;

  /// In lib/src/widgets/event_repeat.dart.
  ///
  /// In en, this message translates to:
  /// **'Last'**
  String get last;

  /// In lib/src/widgets/folder_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Folder name'**
  String get folderName;

  /// In lib/src/widgets/folder_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Folder colour'**
  String get folderColour;

  /// In lib/src/widgets/forward_dialog.dart.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Forwarded.} other{Forwarded to {count} places.}}'**
  String forwardedToPlaces(int count);

  /// In lib/src/widgets/forward_dialog.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t forward it: {errorText}'**
  String couldntForwardIt(Object errorText);

  /// In lib/src/widgets/forward_dialog.dart.
  ///
  /// In en, this message translates to:
  /// **'Pick up to {maxTargets}'**
  String pickUpTo(Object maxTargets);

  /// In lib/src/widgets/friends_view.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t accept'**
  String get couldntAccept;

  /// In lib/src/widgets/friends_view.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t cancel it'**
  String get couldntCancelIt;

  /// In lib/src/widgets/friends_view.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t ignore it'**
  String get couldntIgnoreIt;

  /// In lib/src/widgets/friends_view.dart.
  ///
  /// In en, this message translates to:
  /// **'All friends — {listLength}'**
  String allFriends(Object listLength);

  /// In lib/src/widgets/friends_view.dart.
  ///
  /// In en, this message translates to:
  /// **'Pending'**
  String get pending;

  /// In lib/src/widgets/friends_view.dart.
  ///
  /// In en, this message translates to:
  /// **'Wants to be friends'**
  String get wantsToBeFriends;

  /// In lib/src/widgets/friends_view.dart.
  ///
  /// In en, this message translates to:
  /// **'Friend request sent'**
  String get friendRequestSent;

  /// In lib/src/widgets/friends_view.dart.
  ///
  /// In en, this message translates to:
  /// **'Ignore'**
  String get ignore;

  /// In lib/src/widgets/friends_view.dart.
  ///
  /// In en, this message translates to:
  /// **'Nobody\'s around'**
  String get nobodysAround;

  /// In lib/src/widgets/friends_view.dart.
  ///
  /// In en, this message translates to:
  /// **'Friends who are online show up here.'**
  String get friendsWhoAreOnlineShowUp;

  /// In lib/src/widgets/friends_view.dart.
  ///
  /// In en, this message translates to:
  /// **'No friend requests'**
  String get noFriendRequests;

  /// In lib/src/widgets/friends_view.dart.
  ///
  /// In en, this message translates to:
  /// **'Requests you send or get wait here until they\'re answered.'**
  String get requestsYouSendOrGetWait;

  /// In lib/src/widgets/friends_view.dart.
  ///
  /// In en, this message translates to:
  /// **'No friends yet'**
  String get noFriendsYet;

  /// In lib/src/widgets/friends_view.dart.
  ///
  /// In en, this message translates to:
  /// **'Add someone by their Matrix ID, or from their profile or your DM with them.'**
  String get addSomeoneByTheirMatrixId;

  /// In lib/src/widgets/gif_picker.dart.
  ///
  /// In en, this message translates to:
  /// **'Trending GIFs'**
  String get trendingGifs;

  /// In lib/src/widgets/gif_picker.dart.
  ///
  /// In en, this message translates to:
  /// **'Trending stickers'**
  String get trendingStickers;

  /// In lib/src/widgets/gif_picker.dart.
  ///
  /// In en, this message translates to:
  /// **'No {what} for “{query}”'**
  String noFor(Object what, Object query);

  /// In lib/src/widgets/gif_picker.dart.
  ///
  /// In en, this message translates to:
  /// **'Remove from favourites'**
  String get removeFromFavourites;

  /// In lib/src/widgets/gif_picker.dart.
  ///
  /// In en, this message translates to:
  /// **'Add to favourites'**
  String get addToFavourites;

  /// In lib/src/widgets/home_list.dart.
  ///
  /// In en, this message translates to:
  /// **'No conversations yet. Start one with +.'**
  String get noConversationsYetStartOneWith;

  /// In lib/src/widgets/home_list.dart.
  ///
  /// In en, this message translates to:
  /// **'Nothing in {openName} now. Put conversations in it from their menu, or change it with a right click on its name.'**
  String nothingInNowPutConversationsIn(Object openName);

  /// In lib/src/widgets/home_list.dart.
  ///
  /// In en, this message translates to:
  /// **'In {fName}'**
  String inLabel(Object fName);

  /// In lib/src/widgets/home_list.dart.
  ///
  /// In en, this message translates to:
  /// **'Put in {fName}'**
  String putIn(Object fName);

  /// In lib/src/widgets/identity_warnings.dart.
  ///
  /// In en, this message translates to:
  /// **'Withdraw verification'**
  String get withdrawVerification;

  /// In lib/src/widgets/identity_warnings.dart.
  ///
  /// In en, this message translates to:
  /// **'Encrypted messages go only to sessions their owner verified, and ones from unverified sessions aren\'t opened, so a session someone else added to an account can\'t read along. Accounts that never set up verification, as some bots and bridges, can\'t read what you send.'**
  String get encryptedMessagesGoOnlyToSessions;

  /// In lib/src/widgets/identity_warnings.dart.
  ///
  /// In en, this message translates to:
  /// **'Takes effect when Miscord next starts.'**
  String get takesEffectWhenMiscordNextStarts;

  /// In lib/src/widgets/invite_rules.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load it: {errorText}'**
  String couldntLoadIt(Object errorText);

  /// In lib/src/widgets/invite_rules.dart.
  ///
  /// In en, this message translates to:
  /// **'Kept with your account, where your homeserver can turn other invites away before they reach you. Any it still lets through wait with your message requests, without a notification.'**
  String get keptWithYourAccountWhereYour;

  /// In lib/src/widgets/invite_rules.dart.
  ///
  /// In en, this message translates to:
  /// **'Strangers\' invites still wait apart, as message requests.'**
  String get strangersInvitesStillWaitApartAs;

  /// In lib/src/widgets/invite_rules.dart.
  ///
  /// In en, this message translates to:
  /// **'Only people and servers I choose'**
  String get onlyPeopleAndServersIChoose;

  /// In lib/src/widgets/invite_rules.dart.
  ///
  /// In en, this message translates to:
  /// **'Turned away by homeservers that have it (MSC4155); on others Miscord holds the rest back.'**
  String get turnedAwayByHomeserversThatHave;

  /// In lib/src/widgets/invite_rules.dart.
  ///
  /// In en, this message translates to:
  /// **'No new DMs, servers or friend requests by invite. Your homeserver\'s admins still can.'**
  String get noNewDmsServersOrFriend;

  /// In lib/src/widgets/invite_rules.dart.
  ///
  /// In en, this message translates to:
  /// **'Everyone on {s}'**
  String everyoneOn2(Object s);

  /// In lib/src/widgets/invite_rules.dart.
  ///
  /// In en, this message translates to:
  /// **'Nobody yet: add someone below.'**
  String get nobodyYetAddSomeoneBelow;

  /// In lib/src/widgets/link_device_dialog.dart.
  ///
  /// In en, this message translates to:
  /// **'On the new device, choose to sign in with a QR code, and scan this.'**
  String get onTheNewDeviceChooseTo;

  /// Link a new device: for when the new device shows a QR code of its own to be scanned. In lib/src/widgets/link_device_dialog.dart.
  ///
  /// In en, this message translates to:
  /// **'Scan the new device\'s code instead'**
  String get scanTheNewDevicesCodeInstead;

  /// Link a new device, scanning its code. In lib/src/widgets/link_device_dialog.dart.
  ///
  /// In en, this message translates to:
  /// **'On the new device, choose to sign in with a QR code, and point the camera at the code it shows.'**
  String get onTheNewDeviceSignInWith;

  /// Link a new device: back from scanning to showing our own code. In lib/src/widgets/link_device_dialog.dart.
  ///
  /// In en, this message translates to:
  /// **'Show a code instead'**
  String get showACodeInstead;

  /// Link a new device, after scanning its code: the check code it asks for. In lib/src/widgets/link_device_dialog.dart.
  ///
  /// In en, this message translates to:
  /// **'On the new device, enter these two digits.'**
  String get onTheNewDeviceEnterThese;

  /// In lib/src/widgets/link_device_dialog.dart.
  ///
  /// In en, this message translates to:
  /// **'Type the two digits the new device shows.'**
  String get typeTheTwoDigitsTheNew;

  /// In lib/src/widgets/link_device_dialog.dart.
  ///
  /// In en, this message translates to:
  /// **'Approve the new device on the page that opened in your browser.'**
  String get approveTheNewDeviceOnThe;

  /// In lib/src/widgets/link_device_dialog.dart.
  ///
  /// In en, this message translates to:
  /// **'Handing over your keys and verification…'**
  String get handingOverYourKeysAndVerification;

  /// In lib/src/widgets/lockdown.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t lock it down: {errorText}'**
  String couldntLockItDown(Object errorText);

  /// In lib/src/widgets/lockdown.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t lift it: {errorText}'**
  String couldntLiftIt(Object errorText);

  /// In lib/src/widgets/lockdown.dart.
  ///
  /// In en, this message translates to:
  /// **'For a raid: nobody new can join, by the server\'s link or by asking, and only moderators can invite. Those who joined just before it can\'t post until it\'s lifted. When it ends, who could join and invite goes back to how it was.'**
  String get forARaidNobodyNewCan;

  /// In lib/src/widgets/lockdown.dart.
  ///
  /// In en, this message translates to:
  /// **'Change it'**
  String get changeIt;

  /// In lib/src/widgets/lockdown.dart.
  ///
  /// In en, this message translates to:
  /// **'How long'**
  String get howLong;

  /// In lib/src/widgets/lockdown.dart.
  ///
  /// In en, this message translates to:
  /// **'Moderators can always post. Members who were already here aren\'t affected.'**
  String get moderatorsCanAlwaysPostMembersWho;

  /// In lib/src/widgets/lockdown.dart.
  ///
  /// In en, this message translates to:
  /// **'Only those who can change who joins the server and its roles can lock it down.'**
  String get onlyThoseWhoCanChangeWho;

  /// In lib/src/widgets/lockdown.dart.
  ///
  /// In en, this message translates to:
  /// **'Lock it down'**
  String get lockItDown;

  /// In lib/src/widgets/lock_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Too many tries. Try again in {seconds}s.'**
  String tooManyTriesTryAgainIn(Object seconds);

  /// In lib/src/widgets/lock_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'That\'s not it.'**
  String get thatsNotIt2;

  /// In lib/src/widgets/lock_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Enter your PIN'**
  String get enterYourPin;

  /// In lib/src/widgets/mentions_inbox.dart.
  ///
  /// In en, this message translates to:
  /// **'Clear 1 mention?'**
  String get clear1Mention;

  /// In lib/src/widgets/mentions_inbox.dart.
  ///
  /// In en, this message translates to:
  /// **'Clear {count} mentions?'**
  String clearMentions(Object count);

  /// In lib/src/widgets/mentions_inbox.dart.
  ///
  /// In en, this message translates to:
  /// **'Show all mentions'**
  String get showAllMentions;

  /// In lib/src/widgets/mentions_inbox.dart.
  ///
  /// In en, this message translates to:
  /// **'Show unread only'**
  String get showUnreadOnly;

  /// In lib/src/widgets/mentions_inbox.dart.
  ///
  /// In en, this message translates to:
  /// **'No mentions yet'**
  String get noMentionsYet;

  /// In lib/src/widgets/mentions_inbox.dart.
  ///
  /// In en, this message translates to:
  /// **'Every mention here has been read.'**
  String get everyMentionHereHasBeenRead;

  /// In lib/src/widgets/mentions_inbox.dart.
  ///
  /// In en, this message translates to:
  /// **'When someone @mentions you, it shows up here, even in encrypted channels.'**
  String get whenSomeoneMentionsYouItShows;

  /// In lib/src/widgets/moderation.dart.
  ///
  /// In en, this message translates to:
  /// **'They\'re taken out of {server} and every channel in it, and can\'t come back until the ban is lifted.'**
  String theyreTakenOutOfAndEvery(Object server);

  /// In lib/src/widgets/moderation.dart.
  ///
  /// In en, this message translates to:
  /// **'They\'re taken out of {server} and every channel in it. They can come back if invited, or by its link.'**
  String theyreTakenOutOfAndEvery2(Object server);

  /// In lib/src/widgets/moderation.dart.
  ///
  /// In en, this message translates to:
  /// **'Ban'**
  String get ban;

  /// In lib/src/widgets/moderation.dart.
  ///
  /// In en, this message translates to:
  /// **'Kick'**
  String get kick;

  /// In lib/src/widgets/moderation.dart.
  ///
  /// In en, this message translates to:
  /// **'Only the admins see it'**
  String get onlyTheAdminsSeeIt;

  /// In lib/src/widgets/moved_banner.dart.
  ///
  /// In en, this message translates to:
  /// **'What\'s said now is said there.'**
  String get whatsSaidNowIsSaidThere;

  /// In lib/src/widgets/moved_banner.dart.
  ///
  /// In en, this message translates to:
  /// **'Its admins upgraded it; join the new one to carry on.'**
  String get itsAdminsUpgradedItJoinThe;

  /// In lib/src/widgets/moved_banner.dart.
  ///
  /// In en, this message translates to:
  /// **'Go there'**
  String get goThere;

  /// In lib/src/widgets/moved_banner.dart.
  ///
  /// In en, this message translates to:
  /// **'Join the new version'**
  String get joinTheNewVersion;

  /// In lib/src/widgets/new_message_dialog.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t start the conversation: {errorText}'**
  String couldntStartTheConversation(Object errorText);

  /// In lib/src/widgets/new_message_dialog.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t open your note to self: {errorText}'**
  String couldntOpenYourNoteToSelf(Object errorText);

  /// In lib/src/widgets/new_message_dialog.dart.
  ///
  /// In en, this message translates to:
  /// **'Create group DM'**
  String get createGroupDm;

  /// In lib/src/widgets/new_message_dialog.dart.
  ///
  /// In en, this message translates to:
  /// **'Search people you share a room with, or type someone\'s full Matrix ID.'**
  String get searchPeopleYouShareARoom;

  /// In lib/src/widgets/new_message_dialog.dart.
  ///
  /// In en, this message translates to:
  /// **'Nobody found. Try their full Matrix ID, like @name:example.org.'**
  String get nobodyFoundTryTheirFullMatrix;

  /// In lib/src/widgets/notify_menu.dart.
  ///
  /// In en, this message translates to:
  /// **'Mark as unread'**
  String get markAsUnread;

  /// In lib/src/widgets/notify_menu.dart.
  ///
  /// In en, this message translates to:
  /// **'Mark as read'**
  String get markAsRead;

  /// In lib/src/widgets/notify_menu.dart.
  ///
  /// In en, this message translates to:
  /// **'Unmute {noun}'**
  String unmute3(Object noun);

  /// In lib/src/widgets/notify_menu.dart.
  ///
  /// In en, this message translates to:
  /// **'Mute {noun}'**
  String mute2(Object noun);

  /// In lib/src/widgets/notify_menu.dart.
  ///
  /// In en, this message translates to:
  /// **'Link previews…'**
  String get linkPreviews2;

  /// In lib/src/widgets/ownership.dart.
  ///
  /// In en, this message translates to:
  /// **'{chosenName} becomes an owner, with every power over the server, its channels and roles. You created it, so Matrix keeps you an owner too.'**
  String becomesAnOwnerWithEveryPower(Object chosenName);

  /// In lib/src/widgets/ownership.dart.
  ///
  /// In en, this message translates to:
  /// **'{chosenName} becomes an owner, with every power over the server, its channels and roles, including deleting it.'**
  String becomesAnOwnerWithEveryPower2(Object chosenName);

  /// In lib/src/widgets/ownership.dart.
  ///
  /// In en, this message translates to:
  /// **'Nobody else is in the server yet.'**
  String get nobodyElseIsInTheServer;

  /// In lib/src/widgets/playing_now.dart.
  ///
  /// In en, this message translates to:
  /// **'YouTube Music'**
  String get youtubeMusic;

  /// In lib/src/widgets/profile_card.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t give {roleName}: {errorText}'**
  String couldntGive(Object roleName, Object errorText);

  /// In lib/src/widgets/profile_card.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t take {roleName} away: {errorText}'**
  String couldntTakeAway(Object roleName, Object errorText);

  /// In lib/src/widgets/profile_card.dart.
  ///
  /// In en, this message translates to:
  /// **'LOCAL TIME'**
  String get localTime;

  /// In lib/src/widgets/profile_card.dart.
  ///
  /// In en, this message translates to:
  /// **'MEMBER SINCE'**
  String get memberSince;

  /// In lib/src/widgets/profile_card.dart.
  ///
  /// In en, this message translates to:
  /// **'ALSO THEM'**
  String get alsoThem;

  /// In lib/src/widgets/profile_card.dart: on the card of someone brought over from Discord, the account they moved to.
  ///
  /// In en, this message translates to:
  /// **'NOW ON MISCORD'**
  String get nowOnMiscord;

  /// In lib/src/widgets/profile_card.dart.
  ///
  /// In en, this message translates to:
  /// **'Open {name}\'s profile'**
  String openProfileOf(Object name);

  /// In lib/src/timeline/message_tile.dart: beside the name of someone brought over from Discord, who they are on Miscord now.
  ///
  /// In en, this message translates to:
  /// **'now {name}'**
  String nowKnownAs(Object name);

  /// In lib/src/timeline/message_tile.dart.
  ///
  /// In en, this message translates to:
  /// **'Moved over from Discord: this is who they are here now'**
  String get movedOverFromDiscord;

  /// In lib/src/widgets/profile_card.dart.
  ///
  /// In en, this message translates to:
  /// **'TAGS (ONLY YOU CAN SEE THEM)'**
  String get tagsOnlyYouCanSeeThem;

  /// In lib/src/widgets/profile_card.dart.
  ///
  /// In en, this message translates to:
  /// **'NOTE (ONLY YOU CAN SEE IT)'**
  String get noteOnlyYouCanSeeIt;

  /// In lib/src/widgets/profile_card.dart.
  ///
  /// In en, this message translates to:
  /// **'Edit custom status'**
  String get editCustomStatus;

  /// In lib/src/widgets/profile_card.dart.
  ///
  /// In en, this message translates to:
  /// **'Make VIP'**
  String get makeVip;

  /// In lib/src/widgets/proxy_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Saved. Restart Miscord to use it: the connection to your homeserver was made without it.'**
  String get savedRestartMiscordToUseIt;

  /// In lib/src/widgets/proxy_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Everything Miscord sends can go through a proxy: for networks that block Matrix, or to use Tor. Your homeserver then sees the proxy\'s address instead of yours.'**
  String get everythingMiscordSendsCanGoThrough;

  /// In lib/src/widgets/proxy_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Connect directly.'**
  String get connectDirectly;

  /// In lib/src/widgets/proxy_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Through Tor running on this device: the Tor service, or Orbot on Android. Tor Browser\'s port is 9150.'**
  String get throughTorRunningOnThisDevice;

  /// In lib/src/widgets/proxy_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Another proxy'**
  String get anotherProxy;

  /// In lib/src/widgets/proxy_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'A SOCKS5 or HTTP proxy.'**
  String get aSocks5OrHttpProxy;

  /// In lib/src/widgets/proxy_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Tor\'s port'**
  String get torsPort;

  /// In lib/src/widgets/proxy_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Username (if it asks for one)'**
  String get usernameIfItAsksForOne;

  /// In lib/src/widgets/proxy_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Let calls connect directly'**
  String get letCallsConnectDirectly;

  /// In lib/src/widgets/proxy_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Calls can\'t go through a proxy. Off, they don\'t connect while it\'s on; on, the call server sees your device\'s address.'**
  String get callsCantGoThroughAProxy;

  /// In lib/src/widgets/proxy_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'While it\'s on, the sites\' own players don\'t play in messages (play opens the site), and pages that open in your browser, such as signing in, go the browser\'s own way.'**
  String get whileItsOnTheSitesOwn;

  /// In lib/src/widgets/quick_switcher.dart.
  ///
  /// In en, this message translates to:
  /// **'Type part of a channel, person or server name.'**
  String get typePartOfAChannelPerson;

  /// In lib/src/widgets/quick_switcher.dart.
  ///
  /// In en, this message translates to:
  /// **'Nowhere called that.'**
  String get nowhereCalledThat;

  /// In lib/src/widgets/roles.dart.
  ///
  /// In en, this message translates to:
  /// **'Remove timeout'**
  String get removeTimeout;

  /// In lib/src/widgets/roles.dart.
  ///
  /// In en, this message translates to:
  /// **'Not a VIP'**
  String get notAVip;

  /// In lib/src/widgets/roles.dart.
  ///
  /// In en, this message translates to:
  /// **'Make VIP: always notify'**
  String get makeVipAlwaysNotify;

  /// In lib/src/widgets/saved_view.dart.
  ///
  /// In en, this message translates to:
  /// **'This message can\'t be found: deleted, or in a room you left.'**
  String get thisMessageCantBeFoundDeleted;

  /// In lib/src/widgets/saved_view.dart.
  ///
  /// In en, this message translates to:
  /// **'Change the reminder'**
  String get changeTheReminder;

  /// In lib/src/widgets/scrobble_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'What this computer plays, told to ListenBrainz or Last.fm as you listen, whether or not it\'s shared. Each of your devices tells what it plays itself, so nothing counts twice. A track counts once it\'s played for half its length or four minutes; ones under 30 seconds don\'t. What you connect is kept encrypted in your account, for your other devices.'**
  String get whatThisComputerPlaysToldTo;

  /// In lib/src/widgets/scrobble_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Your computers tell ListenBrainz or Last.fm what they play. This phone can\'t see what other apps play, so it doesn\'t scrobble, but it can show what your scrobbler says you\'re playing. What you connect is kept encrypted in your account, for your other devices.'**
  String get yourComputersTellListenbrainzOrLast;

  /// In lib/src/widgets/scrobble_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'This device doesn\'t have the key to your scrobbling yet: open Miscord on another of your devices, or enter your recovery key, and it gets it.'**
  String get thisDeviceDoesntHaveTheKey;

  /// In lib/src/widgets/scrobble_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'The token stopped working: connect again'**
  String get theTokenStoppedWorkingConnectAgain;

  /// In lib/src/widgets/scrobble_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Last.fm stopped taking it: connect again'**
  String get lastFmStoppedTakingItConnect;

  /// In lib/src/widgets/scrobble_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Left to the player'**
  String get leftToThePlayer;

  /// In lib/src/widgets/scrobble_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Players that scrobble on their own, such as Amarok or Spotify when they\'re connected themselves.'**
  String get playersThatScrobbleOnTheirOwn;

  /// In lib/src/widgets/scrobble_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Scrobble {name} here'**
  String scrobbleHere(Object name);

  /// In lib/src/widgets/scrobble_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Server (if not ListenBrainz)'**
  String get serverIfNotListenbrainz;

  /// In lib/src/widgets/scrobble_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'With an API key of your own'**
  String get withAnApiKeyOfYour;

  /// In lib/src/widgets/scrobble_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Approve Miscord on Last.fm'**
  String get approveMiscordOnLastFm;

  /// In lib/src/widgets/scrobble_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Last.fm\'s page is open in your browser: choose \"Yes, allow access\" there, and this finishes by itself.'**
  String get lastFmsPageIsOpenIn;

  /// In lib/src/widgets/scrobble_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Waiting for Last.fm'**
  String get waitingForLastFm;

  /// In lib/src/widgets/scrobble_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'API key'**
  String get apiKey;

  /// In lib/src/widgets/scrobble_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Shared secret'**
  String get sharedSecret;

  /// In lib/src/widgets/scrobble_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Server (if not Last.fm)'**
  String get serverIfNotLastFm;

  /// In lib/src/widgets/scrobble_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'For Libre.fm or another server that speaks Last.fm\'s API, its API\'s address.'**
  String get forLibreFmOrAnotherServer;

  /// In lib/src/widgets/server_events.dart.
  ///
  /// In en, this message translates to:
  /// **'Plan a game night, a watch party or a meetup: everyone sees it here, and can say they\'re going.'**
  String get planAGameNightAWatch;

  /// In lib/src/widgets/server_events.dart.
  ///
  /// In en, this message translates to:
  /// **'When something\'s planned it shows here, and you can say you\'re going.'**
  String get whenSomethingsPlannedItShowsHere;

  /// In lib/src/widgets/server_events.dart.
  ///
  /// In en, this message translates to:
  /// **'Voice channel'**
  String get voiceChannel;

  /// In lib/src/widgets/server_events.dart.
  ///
  /// In en, this message translates to:
  /// **'Doesn\'t repeat'**
  String get doesntRepeat;

  /// In lib/src/widgets/server_events.dart.
  ///
  /// In en, this message translates to:
  /// **'Give it a name.'**
  String get giveItAName;

  /// In lib/src/widgets/server_events.dart.
  ///
  /// In en, this message translates to:
  /// **'It has to end after it starts.'**
  String get itHasToEndAfterIt;

  /// In lib/src/widgets/server_events.dart.
  ///
  /// In en, this message translates to:
  /// **'Ends (optional)'**
  String get endsOptional;

  /// In lib/src/widgets/server_events.dart.
  ///
  /// In en, this message translates to:
  /// **'Announce in'**
  String get announceIn;

  /// In lib/src/widgets/server_events.dart.
  ///
  /// In en, this message translates to:
  /// **'New event'**
  String get newEvent;

  /// In lib/src/widgets/server_events.dart.
  ///
  /// In en, this message translates to:
  /// **'Events planned in your servers show here, soonest first.'**
  String get eventsPlannedInYourServersShow;

  /// In lib/src/widgets/server_profile.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load your server profile: {errorText}'**
  String couldntLoadYourServerProfile(Object errorText);

  /// In lib/src/widgets/server_profile.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save your server profile: {errorText}'**
  String couldntSaveYourServerProfile(Object errorText);

  /// In lib/src/widgets/server_profile.dart.
  ///
  /// In en, this message translates to:
  /// **'About me'**
  String get aboutMe2;

  /// In lib/src/widgets/server_profile.dart.
  ///
  /// In en, this message translates to:
  /// **'What people in this server should know about you'**
  String get whatPeopleInThisServerShould;

  /// In lib/src/widgets/server_profile.dart.
  ///
  /// In en, this message translates to:
  /// **'Name colour'**
  String get nameColour2;

  /// In lib/src/widgets/server_profile.dart.
  ///
  /// In en, this message translates to:
  /// **'Your profile\'s colour'**
  String get yourProfilesColour;

  /// In lib/src/widgets/server_profile.dart.
  ///
  /// In en, this message translates to:
  /// **'Beside your name everywhere, in place of the tag you wear now.'**
  String get besideYourNameEverywhereInPlace;

  /// In lib/src/widgets/server_profile.dart.
  ///
  /// In en, this message translates to:
  /// **'Beside your name everywhere, for everyone to see.'**
  String get besideYourNameEverywhereForEveryone;

  /// In lib/src/widgets/server_rail.dart.
  ///
  /// In en, this message translates to:
  /// **'Arrange servers'**
  String get arrangeServers;

  /// In lib/src/widgets/server_rail.dart.
  ///
  /// In en, this message translates to:
  /// **'Remove from folder'**
  String get removeFromFolder;

  /// In lib/src/widgets/server_rail.dart.
  ///
  /// In en, this message translates to:
  /// **'Ungroup folder'**
  String get ungroupFolder;

  /// In lib/src/widgets/server_rail.dart.
  ///
  /// In en, this message translates to:
  /// **'Direct message'**
  String get directMessage;

  /// In lib/src/widgets/server_setup.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t create the server'**
  String get couldntCreateTheServer;

  /// In lib/src/widgets/server_setup.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t join'**
  String get couldntJoin4;

  /// In lib/src/widgets/server_setup.dart.
  ///
  /// In en, this message translates to:
  /// **'Customize your server'**
  String get customizeYourServer;

  /// In lib/src/widgets/server_setup.dart.
  ///
  /// In en, this message translates to:
  /// **'Your server is where you and your friends hang out. Make your own, or join one you\'ve been sent.'**
  String get yourServerIsWhereYouAnd;

  /// In lib/src/widgets/server_setup.dart.
  ///
  /// In en, this message translates to:
  /// **'{title}: {channels}. Give it a name and an icon.'**
  String giveItANameAndAn(Object title, Object channels);

  /// In lib/src/widgets/server_setup.dart.
  ///
  /// In en, this message translates to:
  /// **'Give your new server a personality with a name and an icon.'**
  String get giveYourNewServerAPersonality;

  /// In lib/src/widgets/server_setup.dart.
  ///
  /// In en, this message translates to:
  /// **'Enter an invite link or a server\'s address.'**
  String get enterAnInviteLinkOrA;

  /// In lib/src/widgets/server_setup.dart.
  ///
  /// In en, this message translates to:
  /// **'Choose an icon'**
  String get chooseAnIcon;

  /// In lib/src/widgets/server_setup.dart.
  ///
  /// In en, this message translates to:
  /// **'Change the icon'**
  String get changeTheIcon;

  /// In lib/src/widgets/server_setup.dart.
  ///
  /// In en, this message translates to:
  /// **'Invite link or address'**
  String get inviteLinkOrAddress;

  /// In lib/src/widgets/server_setup.dart.
  ///
  /// In en, this message translates to:
  /// **'They look like'**
  String get theyLookLike;

  /// In lib/src/widgets/server_setup.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t create the channel: {errorText}'**
  String couldntCreateTheChannel(Object errorText);

  /// In lib/src/widgets/server_setup.dart.
  ///
  /// In en, this message translates to:
  /// **'Channel type'**
  String get channelType;

  /// In lib/src/widgets/server_setup.dart.
  ///
  /// In en, this message translates to:
  /// **'New Channel'**
  String get newChannel;

  /// In lib/src/widgets/server_setup.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t create the category: {errorText}'**
  String couldntCreateTheCategory(Object errorText);

  /// In lib/src/widgets/server_setup.dart.
  ///
  /// In en, this message translates to:
  /// **'Only people who are invited can join {name}.'**
  String onlyPeopleWhoAreInvitedCan(Object name);

  /// In lib/src/widgets/server_setup.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t get its link: {errorText}'**
  String couldntGetItsLink(Object errorText);

  /// In lib/src/widgets/server_setup.dart.
  ///
  /// In en, this message translates to:
  /// **'Add members to {name}'**
  String addMembersTo2(Object name);

  /// In lib/src/widgets/server_setup.dart.
  ///
  /// In en, this message translates to:
  /// **'Invite friends to {name}'**
  String inviteFriendsTo(Object name);

  /// In lib/src/widgets/server_setup.dart.
  ///
  /// In en, this message translates to:
  /// **'Only people you add can see {name}.'**
  String onlyPeopleYouAddCanSee(Object name);

  /// In lib/src/widgets/server_setup.dart.
  ///
  /// In en, this message translates to:
  /// **'Only people you invite can join {name}.'**
  String onlyPeopleYouInviteCanJoin(Object name);

  /// In lib/src/widgets/server_setup.dart.
  ///
  /// In en, this message translates to:
  /// **'Or send its link'**
  String get orSendItsLink;

  /// In lib/src/widgets/server_setup.dart.
  ///
  /// In en, this message translates to:
  /// **'Or send a link to {name}'**
  String orSendALinkTo(Object name);

  /// In lib/src/widgets/server_setup.dart.
  ///
  /// In en, this message translates to:
  /// **'Or send a server invite link'**
  String get orSendAServerInviteLink;

  /// In lib/src/widgets/server_setup.dart.
  ///
  /// In en, this message translates to:
  /// **'Find people you share a room with, or type someone\'s full Matrix ID.'**
  String get findPeopleYouShareARoom;

  /// In lib/src/widgets/server_setup.dart.
  ///
  /// In en, this message translates to:
  /// **'Added'**
  String get added;

  /// In lib/src/widgets/server_setup.dart.
  ///
  /// In en, this message translates to:
  /// **'Invited'**
  String get invited;

  /// In lib/src/widgets/server_setup.dart.
  ///
  /// In en, this message translates to:
  /// **'Invite'**
  String get invite;

  /// In lib/src/widgets/server_tags.dart.
  ///
  /// In en, this message translates to:
  /// **'No badge'**
  String get noBadge;

  /// In lib/src/widgets/server_tags.dart.
  ///
  /// In en, this message translates to:
  /// **'App accent'**
  String get appAccent;

  /// In lib/src/widgets/share_picker.dart.
  ///
  /// In en, this message translates to:
  /// **'Recent'**
  String get recent;

  /// In lib/src/widgets/status_dialog.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t set your status: {errorText}'**
  String couldntSetYourStatus(Object errorText);

  /// In lib/src/widgets/stream_key_dialog.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t get a stream key: {errorText}'**
  String couldntGetAStreamKey(Object errorText);

  /// In lib/src/widgets/stream_key_dialog.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t remove it: {errorText}'**
  String couldntRemoveIt(Object errorText);

  /// In lib/src/widgets/stream_key_dialog.dart.
  ///
  /// In en, this message translates to:
  /// **'Hide'**
  String get hideLabel;

  /// In lib/src/widgets/stream_key_dialog.dart.
  ///
  /// In en, this message translates to:
  /// **'Show'**
  String get showLabel;

  /// In lib/src/widgets/stream_key_dialog.dart.
  ///
  /// In en, this message translates to:
  /// **'Stream key'**
  String get streamKey;

  /// In lib/src/widgets/user_panel.dart.
  ///
  /// In en, this message translates to:
  /// **'Session not verified'**
  String get sessionNotVerified;

  /// In lib/src/widgets/user_panel.dart.
  ///
  /// In en, this message translates to:
  /// **'Paused until {formatSendAt}'**
  String pausedUntil(Object formatSendAt);

  /// In lib/src/widgets/user_panel.dart.
  ///
  /// In en, this message translates to:
  /// **'Log out'**
  String get logOut;

  /// In lib/src/widgets/user_panel.dart.
  ///
  /// In en, this message translates to:
  /// **'Resume now'**
  String get resumeNow;

  /// In lib/src/widgets/user_panel.dart.
  ///
  /// In en, this message translates to:
  /// **'Pick a time…'**
  String get pickATime;

  /// In lib/src/widgets/user_panel.dart.
  ///
  /// In en, this message translates to:
  /// **'Pause notifications'**
  String get pauseNotifications;

  /// In lib/src/widgets/user_panel.dart.
  ///
  /// In en, this message translates to:
  /// **'Notifications paused'**
  String get notificationsPaused;

  /// In lib/src/widgets/verification_card.dart.
  ///
  /// In en, this message translates to:
  /// **'You asked {name} to verify'**
  String youAskedToVerify(Object name);

  /// In lib/src/widgets/verification_card.dart.
  ///
  /// In en, this message translates to:
  /// **'Compare emoji together, in person or on a call, so you know nobody\'s in between.'**
  String get compareEmojiTogetherInPersonOr;

  /// In lib/src/widgets/verification_card.dart.
  ///
  /// In en, this message translates to:
  /// **'By comparing emoji, so they know nobody\'s in between.'**
  String get byComparingEmojiSoTheyKnow;

  /// In lib/src/widgets/verification_dock.dart.
  ///
  /// In en, this message translates to:
  /// **'Wants to verify you'**
  String get wantsToVerifyYou;

  /// In lib/src/widgets/verification_dock.dart.
  ///
  /// In en, this message translates to:
  /// **'Compare the emoji'**
  String get compareTheEmoji;

  /// In lib/src/widgets/verification_dock.dart.
  ///
  /// In en, this message translates to:
  /// **'Waiting for them…'**
  String get waitingForThem;

  /// In lib/src/widgets/verification_dock.dart.
  ///
  /// In en, this message translates to:
  /// **'Waiting to accept…'**
  String get waitingToAccept;

  /// In lib/src/widgets/verify_session.dart.
  ///
  /// In en, this message translates to:
  /// **'Your account has no secure backup, so older encrypted messages can\'t be recovered here.'**
  String get yourAccountHasNoSecureBackup;

  /// In lib/src/widgets/verify_session.dart.
  ///
  /// In en, this message translates to:
  /// **'Verify this session to read your encrypted messages.'**
  String get verifyThisSessionToReadYour;

  /// In lib/src/widgets/verify_session.dart.
  ///
  /// In en, this message translates to:
  /// **'Show the key'**
  String get showTheKey;

  /// In lib/src/widgets/verify_session.dart.
  ///
  /// In en, this message translates to:
  /// **'Hide the key'**
  String get hideTheKey;

  /// In lib/src/widgets/verify_session.dart.
  ///
  /// In en, this message translates to:
  /// **'That password didn\'t work. ({errorText})'**
  String thatPasswordDidntWork(Object errorText);

  /// In lib/src/widgets/verify_session.dart.
  ///
  /// In en, this message translates to:
  /// **'Only do this if you have no other signed-in session and no recovery key or passphrase. You\'ll get a new identity and a new recovery key:'**
  String get onlyDoThisIfYouHave;

  /// In lib/src/widgets/verify_session.dart.
  ///
  /// In en, this message translates to:
  /// **'• Encrypted messages from before can\'t be read again, here or on new sessions.\n• People who verified you will see your identity changed, and can verify you again.\n• Your other sessions, if any turn up, will need verifying again.'**
  String get encryptedMessagesFromBeforeCantBe;

  /// In lib/src/widgets/verify_session.dart.
  ///
  /// In en, this message translates to:
  /// **'Enter your account\'s password to confirm it\'s you.'**
  String get enterYourAccountsPasswordToConfirm;

  /// In lib/src/widgets/verify_session.dart.
  ///
  /// In en, this message translates to:
  /// **'Your homeserver wants you to approve this on your account\'s page. Open it, approve the reset, and come back: Miscord carries on by itself.'**
  String get yourHomeserverWantsYouToApprove;

  /// In lib/src/widgets/verify_session.dart.
  ///
  /// In en, this message translates to:
  /// **'Your homeserver confirms it\'s you in a way Miscord can\'t offer here. Your old backup is gone already; reset your identity from another Matrix app, then verify this session with its new recovery key.'**
  String get yourHomeserverConfirmsItsYouIn;

  /// In lib/src/widgets/verify_session.dart.
  ///
  /// In en, this message translates to:
  /// **'Waiting for you to approve it on your account\'s page…'**
  String get waitingForYouToApproveIt;

  /// In lib/src/widgets/verify_session.dart.
  ///
  /// In en, this message translates to:
  /// **'Making your new identity…'**
  String get makingYourNewIdentity;

  /// In lib/src/widgets/verify_session.dart.
  ///
  /// In en, this message translates to:
  /// **'Save your recovery key'**
  String get saveYourRecoveryKey;

  /// In lib/src/widgets/verify_session.dart.
  ///
  /// In en, this message translates to:
  /// **'Make a new recovery key'**
  String get makeANewRecoveryKey;

  /// In lib/src/widgets/verify_session.dart.
  ///
  /// In en, this message translates to:
  /// **'Your identity is new: set up backup'**
  String get yourIdentityIsNewSetUp;

  /// In lib/src/widgets/verify_session.dart.
  ///
  /// In en, this message translates to:
  /// **'Set up secure backup'**
  String get setUpSecureBackup;

  /// In lib/src/widgets/verify_session.dart.
  ///
  /// In en, this message translates to:
  /// **'Your current recovery key and passphrase will stop working. Sessions already signed in keep their messages.'**
  String get yourCurrentRecoveryKeyAndPassphrase;

  /// In lib/src/widgets/verify_session.dart.
  ///
  /// In en, this message translates to:
  /// **'Your message keys are stored on your homeserver, encrypted, so you can read your history when you sign in somewhere new. You\'ll get a recovery key to unlock them.'**
  String get yourMessageKeysAreStoredOn;

  /// In lib/src/widgets/verify_session.dart.
  ///
  /// In en, this message translates to:
  /// **'Make new key'**
  String get makeNewKey;

  /// In lib/src/widgets/verify_session.dart.
  ///
  /// In en, this message translates to:
  /// **'Set up'**
  String get setUp;

  /// In lib/src/widgets/voice_widgets.dart.
  ///
  /// In en, this message translates to:
  /// **'User volume'**
  String get userVolume;

  /// In lib/src/widgets/voice_widgets.dart.
  ///
  /// In en, this message translates to:
  /// **'Reset volume'**
  String get resetVolume;

  /// In lib/src/widgets/voice_widgets.dart.
  ///
  /// In en, this message translates to:
  /// **'Reset stream volume'**
  String get resetStreamVolume;

  /// In lib/src/widgets/voice_widgets.dart.
  ///
  /// In en, this message translates to:
  /// **'Connected, no microphone'**
  String get connectedNoMicrophone;

  /// In lib/src/widgets/voice_widgets.dart.
  ///
  /// In en, this message translates to:
  /// **'Connected, no sound'**
  String get connectedNoSound;

  /// In lib/src/widgets/voice_widgets.dart.
  ///
  /// In en, this message translates to:
  /// **'Voice connected'**
  String get voiceConnected;

  /// In lib/src/widgets/voice_widgets.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t connect'**
  String get couldntConnect;

  /// In lib/src/widgets/voice_widgets.dart.
  ///
  /// In en, this message translates to:
  /// **'Turn off camera'**
  String get turnOffCamera;

  /// In lib/src/widgets/voice_widgets.dart.
  ///
  /// In en, this message translates to:
  /// **'Turn on camera'**
  String get turnOnCamera;

  /// In lib/src/widgets/voice_widgets.dart.
  ///
  /// In en, this message translates to:
  /// **'Without sound'**
  String get withoutSound;

  /// In lib/src/widgets/voice_widgets.dart.
  ///
  /// In en, this message translates to:
  /// **'With the phone\'s sound'**
  String get withThePhonesSound;

  /// In lib/src/widgets/voice_widgets.dart.
  ///
  /// In en, this message translates to:
  /// **'With all sound'**
  String get withAllSound;

  /// In lib/src/widgets/voice_widgets.dart.
  ///
  /// In en, this message translates to:
  /// **'Stop sharing your screen (its sound couldn\'t be shared: {soundError})'**
  String stopSharingYourScreenItsSound(Object soundError);

  /// In lib/src/widgets/voice_widgets.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t share your screen: {errorText}'**
  String couldntShareYourScreen(Object errorText);

  /// In lib/src/widgets/voice_widgets.dart.
  ///
  /// In en, this message translates to:
  /// **'Share your screen'**
  String get shareYourScreen2;

  /// In lib/src/widgets/voice_widgets.dart.
  ///
  /// In en, this message translates to:
  /// **'You\'re in the call'**
  String get youreInTheCall;

  /// In lib/src/widgets/voice_widgets.dart.
  ///
  /// In en, this message translates to:
  /// **'You\'re in voice'**
  String get youreInVoice;

  /// In lib/src/widgets/voice_widgets.dart.
  ///
  /// In en, this message translates to:
  /// **'In a call'**
  String get inACall;

  /// In lib/src/widgets/voice_widgets.dart.
  ///
  /// In en, this message translates to:
  /// **'No one\'s in voice'**
  String get noOnesInVoice;

  /// In lib/src/widgets/voice_widgets.dart.
  ///
  /// In en, this message translates to:
  /// **'Switch here'**
  String get switchHere;

  /// In lib/src/widgets/voice_widgets.dart.
  ///
  /// In en, this message translates to:
  /// **'Join call'**
  String get joinCall;

  /// In lib/src/widgets/voice_widgets.dart.
  ///
  /// In en, this message translates to:
  /// **'In this call'**
  String get inThisCall;

  /// In lib/src/widgets/voice_widgets.dart.
  ///
  /// In en, this message translates to:
  /// **'Join the call'**
  String get joinTheCall;

  /// In lib/src/widgets/voice_widgets.dart.
  ///
  /// In en, this message translates to:
  /// **'Start a call'**
  String get startACall;

  /// In lib/src/widgets/voice_widgets.dart.
  ///
  /// In en, this message translates to:
  /// **'Incoming call…'**
  String get incomingCall;

  /// In lib/src/widgets/voice_widgets.dart.
  ///
  /// In en, this message translates to:
  /// **'Incoming call in {where}…'**
  String incomingCallIn(Object where);

  /// In lib/src/timeline/attachments.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t play {filename}: {errorText}'**
  String couldntPlay(Object filename, Object errorText);

  /// In lib/src/timeline/attachments.dart.
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get pause;

  /// In lib/src/timeline/attachments.dart.
  ///
  /// In en, this message translates to:
  /// **'Play'**
  String get play;

  /// In lib/src/timeline/attachments.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t play it'**
  String get couldntPlayIt;

  /// In lib/src/timeline/autocomplete.dart.
  ///
  /// In en, this message translates to:
  /// **'Notify the 1 person with this role'**
  String get notifyThe1PersonWithThis;

  /// In lib/src/timeline/autocomplete.dart.
  ///
  /// In en, this message translates to:
  /// **'Notify the {membersLength} people with this role'**
  String notifyThePeopleWithThisRole(Object membersLength);

  /// In lib/src/timeline/autocomplete.dart.
  ///
  /// In en, this message translates to:
  /// **'Notify everyone in this room'**
  String get notifyEveryoneInThisRoom;

  /// In lib/src/timeline/code_cards.dart.
  ///
  /// In en, this message translates to:
  /// **'Merge request'**
  String get mergeRequest;

  /// In lib/src/timeline/code_cards.dart.
  ///
  /// In en, this message translates to:
  /// **'Pull request'**
  String get pullRequest;

  /// In lib/src/timeline/composer.dart.
  ///
  /// In en, this message translates to:
  /// **'Your homeserver can\'t send it later, so this device will, {formatSendAt}: keep Miscord running until then.'**
  String yourHomeserverCantSendItLater(Object formatSendAt);

  /// In lib/src/timeline/composer.dart.
  ///
  /// In en, this message translates to:
  /// **'Message {roomPrefix}{roomName}'**
  String message4(Object roomPrefix, Object roomName);

  /// In lib/src/timeline/composer.dart.
  ///
  /// In en, this message translates to:
  /// **'Editing message'**
  String get editingMessage;

  /// In lib/src/timeline/composer.dart.
  ///
  /// In en, this message translates to:
  /// **'Upload a file or make a poll'**
  String get uploadAFileOrMakeA;

  /// In lib/src/timeline/composer.dart.
  ///
  /// In en, this message translates to:
  /// **'Keyboard'**
  String get keyboard;

  /// In lib/src/timeline/composer.dart.
  ///
  /// In en, this message translates to:
  /// **'Send (right-click to send later)'**
  String get sendRightClickToSendLater;

  /// In lib/src/timeline/composer.dart.
  ///
  /// In en, this message translates to:
  /// **'Editing message · Escape to cancel · Enter to save'**
  String get editingMessageEscapeToCancelEnter;

  /// In lib/src/timeline/composer.dart.
  ///
  /// In en, this message translates to:
  /// **'This server is locked down for now. Newcomers can post once a moderator lifts it.'**
  String get thisServerIsLockedDownFor;

  /// In lib/src/timeline/composer.dart.
  ///
  /// In en, this message translates to:
  /// **'This server is locked down until {lockdownEnd}. Newcomers can post once it\'s lifted.'**
  String thisServerIsLockedDownUntil(Object lockdownEnd);

  /// In lib/src/timeline/composer.dart.
  ///
  /// In en, this message translates to:
  /// **'This server asks you to agree to its rules before you post.'**
  String get thisServerAsksYouToAgree;

  /// In lib/src/timeline/composer.dart.
  ///
  /// In en, this message translates to:
  /// **'You\'re timed out until {formatStamp}. You can still read.'**
  String youreTimedOutUntilYouCan(Object formatStamp);

  /// In lib/src/timeline/composer.dart.
  ///
  /// In en, this message translates to:
  /// **'You can\'t post in {roomPrefix}{roomName}. Only some roles can.'**
  String youCantPostInOnlySome(Object roomPrefix, Object roomName);

  /// In lib/src/timeline/location_card.dart.
  ///
  /// In en, this message translates to:
  /// **'Live until {formatSendAt}'**
  String liveUntil(Object formatSendAt);

  /// In lib/src/timeline/location_card.dart.
  ///
  /// In en, this message translates to:
  /// **'Live location ended'**
  String get liveLocationEnded;

  /// In lib/src/timeline/location_card.dart.
  ///
  /// In en, this message translates to:
  /// **'No place sent yet'**
  String get noPlaceSentYet;

  /// In lib/src/timeline/location_card.dart.
  ///
  /// In en, this message translates to:
  /// **'Last sent {formatSendAt}'**
  String lastSent(Object formatSendAt);

  /// In lib/src/timeline/location_card.dart.
  ///
  /// In en, this message translates to:
  /// **'Open in maps'**
  String get openInMaps;

  /// In lib/src/timeline/location_card.dart.
  ///
  /// In en, this message translates to:
  /// **'Open map'**
  String get openMap;

  /// In lib/src/timeline/message_list.dart.
  ///
  /// In en, this message translates to:
  /// **'Welcome to {name}!'**
  String welcomeTo(Object name);

  /// In lib/src/timeline/message_list.dart.
  ///
  /// In en, this message translates to:
  /// **'Welcome to #{name}!'**
  String welcomeTo2(Object name);

  /// In lib/src/timeline/message_list.dart.
  ///
  /// In en, this message translates to:
  /// **'This is the start of {name}\'s chat.'**
  String thisIsTheStartOfS(Object name);

  /// In lib/src/timeline/message_list.dart.
  ///
  /// In en, this message translates to:
  /// **'This is the start of the #{name} channel.'**
  String thisIsTheStartOfThe(Object name);

  /// In lib/src/timeline/message_tile.dart.
  ///
  /// In en, this message translates to:
  /// **'Create thread'**
  String get createThread;

  /// In lib/src/timeline/message_tile.dart.
  ///
  /// In en, this message translates to:
  /// **'Open thread'**
  String get openThread;

  /// In lib/src/timeline/message_tile.dart.
  ///
  /// In en, this message translates to:
  /// **'Unpin message'**
  String get unpinMessage;

  /// In lib/src/timeline/message_tile.dart.
  ///
  /// In en, this message translates to:
  /// **'Pin message'**
  String get pinMessage;

  /// In lib/src/timeline/message_tile.dart.
  ///
  /// In en, this message translates to:
  /// **'Save for later'**
  String get saveForLater;

  /// In lib/src/timeline/message_tile.dart.
  ///
  /// In en, this message translates to:
  /// **'Remind me…'**
  String get remindMe2;

  /// In lib/src/timeline/message_tile.dart.
  ///
  /// In en, this message translates to:
  /// **'Copy text'**
  String get copyText;

  /// In lib/src/timeline/message_tile.dart.
  ///
  /// In en, this message translates to:
  /// **'Copy message link'**
  String get copyMessageLink;

  /// In lib/src/timeline/message_tile.dart.
  ///
  /// In en, this message translates to:
  /// **'Report message'**
  String get reportMessage2;

  /// In lib/src/timeline/message_tile.dart.
  ///
  /// In en, this message translates to:
  /// **'Unblock {displayName}'**
  String unblock3(Object displayName);

  /// In lib/src/timeline/message_tile.dart.
  ///
  /// In en, this message translates to:
  /// **'Waiting for the key to decrypt this message'**
  String get waitingForTheKeyToDecrypt;

  /// In lib/src/timeline/message_tile.dart.
  ///
  /// In en, this message translates to:
  /// **'Sent before you joined. Waiting for someone who was here to share it'**
  String get sentBeforeYouJoinedWaitingFor;

  /// In lib/src/timeline/message_tile.dart.
  ///
  /// In en, this message translates to:
  /// **'Sent before you joined, and not marked as history for newcomers, so nobody can share it'**
  String get sentBeforeYouJoinedAndNot;

  /// In lib/src/timeline/message_tile.dart.
  ///
  /// In en, this message translates to:
  /// **'Sent before you joined. History here isn\'t shared with newcomers'**
  String get sentBeforeYouJoinedHistoryHere;

  /// In lib/src/timeline/message_tile.dart.
  ///
  /// In en, this message translates to:
  /// **'Sent before you joined. Those who were here no longer have the keys to share it'**
  String get sentBeforeYouJoinedThoseWho;

  /// In lib/src/timeline/message_tile.dart.
  ///
  /// In en, this message translates to:
  /// **'Sent before you joined. Nobody who was here is around to share it yet'**
  String get sentBeforeYouJoinedNobodyWho;

  /// In lib/src/timeline/message_tile.dart.
  ///
  /// In en, this message translates to:
  /// **'Verify this session to read messages from before it signed in'**
  String get verifyThisSessionToReadMessages;

  /// In lib/src/timeline/message_tile.dart.
  ///
  /// In en, this message translates to:
  /// **'From before this session signed in. Set up key backup on another session to read history here'**
  String get fromBeforeThisSessionSignedIn;

  /// In lib/src/timeline/message_tile.dart.
  ///
  /// In en, this message translates to:
  /// **'The sender only shares keys with verified sessions: verify this one to read new messages'**
  String get theSenderOnlySharesKeysWith;

  /// In lib/src/timeline/message_tile.dart.
  ///
  /// In en, this message translates to:
  /// **'The sender didn\'t share this message with you'**
  String get theSenderDidntShareThisMessage;

  /// In lib/src/timeline/message_tile.dart.
  ///
  /// In en, this message translates to:
  /// **'Hidden: sent from a device its owner hasn\'t verified'**
  String get hiddenSentFromADeviceIts;

  /// In lib/src/timeline/message_tile.dart. A message encrypted with a key that belongs to someone other than its sender (or damaged).
  ///
  /// In en, this message translates to:
  /// **'Hidden: its key isn\'t its sender\'s, so it may not be from them'**
  String get hiddenNotFromItsSender;

  /// In lib/src/timeline/message_tile.dart.
  ///
  /// In en, this message translates to:
  /// **'Loading message…'**
  String get loadingMessage;

  /// In lib/src/timeline/message_tile.dart.
  ///
  /// In en, this message translates to:
  /// **'Sticker'**
  String get sticker3;

  /// In lib/src/timeline/message_tile.dart.
  ///
  /// In en, this message translates to:
  /// **'Forwarded from {who}'**
  String forwardedFrom(Object who);

  /// In lib/src/timeline/message_tile.dart.
  ///
  /// In en, this message translates to:
  /// **'Forwarded from {who} in #{room}'**
  String forwardedFromIn(Object who, Object room);

  /// In lib/src/timeline/message_tile.dart.
  ///
  /// In en, this message translates to:
  /// **'Playing'**
  String get playing2;

  /// In lib/src/timeline/message_tile.dart.
  ///
  /// In en, this message translates to:
  /// **'Listening to'**
  String get listeningTo2;

  /// In lib/src/timeline/open_link.dart.
  ///
  /// In en, this message translates to:
  /// **'That link isn\'t a valid address.'**
  String get thatLinkIsntAValidAddress;

  /// In lib/src/timeline/open_link.dart.
  ///
  /// In en, this message translates to:
  /// **'Nothing on this device opens {scheme}: links.'**
  String nothingOnThisDeviceOpensLinks(Object scheme);

  /// In lib/src/timeline/polls.dart.
  ///
  /// In en, this message translates to:
  /// **'Pick one'**
  String get pickOne;

  /// In lib/src/timeline/polls.dart.
  ///
  /// In en, this message translates to:
  /// **'Pick up to {maxSelections}'**
  String pickUpTo2(Object maxSelections);

  /// In lib/src/timeline/polls.dart.
  ///
  /// In en, this message translates to:
  /// **'Final results'**
  String get finalResults;

  /// In lib/src/timeline/polls.dart.
  ///
  /// In en, this message translates to:
  /// **'Ends {formatSendAt}'**
  String ends(Object formatSendAt);

  /// In lib/src/timeline/polls.dart.
  ///
  /// In en, this message translates to:
  /// **'Ending'**
  String get ending;

  /// In lib/src/timeline/polls.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t send the poll: {errorText}'**
  String couldntSendThePoll(Object errorText);

  /// In lib/src/timeline/polls.dart.
  ///
  /// In en, this message translates to:
  /// **'What do you want to ask?'**
  String get whatDoYouWantToAsk;

  /// In lib/src/timeline/polls.dart.
  ///
  /// In en, this message translates to:
  /// **'Post'**
  String get post;

  /// In lib/src/timeline/post_cards.dart.
  ///
  /// In en, this message translates to:
  /// **'Coming {release}'**
  String coming(Object release);

  /// In lib/src/timeline/post_cards.dart.
  ///
  /// In en, this message translates to:
  /// **'Early Access'**
  String get earlyAccess;

  /// In lib/src/timeline/post_cards.dart.
  ///
  /// In en, this message translates to:
  /// **'Audio'**
  String get audio;

  /// In lib/src/timeline/post_cards.dart.
  ///
  /// In en, this message translates to:
  /// **'Video'**
  String get video;

  /// In lib/src/timeline/post_cards.dart.
  ///
  /// In en, this message translates to:
  /// **'Picture'**
  String get picture3;

  /// In lib/src/timeline/post_cards.dart.
  ///
  /// In en, this message translates to:
  /// **'Play on {site}'**
  String playOn(Object site);

  /// In lib/src/timeline/receipts.dart.
  ///
  /// In en, this message translates to:
  /// **'Read by {readersSummary}'**
  String readBy2(Object readersSummary);

  /// In lib/src/timeline/room_view.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load new messages: {errorText}'**
  String couldntLoadNewMessages(Object errorText);

  /// In lib/src/timeline/room_view.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load that message: {errorText}'**
  String couldntLoadThatMessage(Object errorText);

  /// In lib/src/timeline/room_view.dart.
  ///
  /// In en, this message translates to:
  /// **'Message pinned'**
  String get messagePinned;

  /// In lib/src/timeline/room_view.dart.
  ///
  /// In en, this message translates to:
  /// **'Message unpinned'**
  String get messageUnpinned;

  /// In lib/src/timeline/room_view.dart.
  ///
  /// In en, this message translates to:
  /// **'Joins, renames and server changes, once instead of in every channel'**
  String get joinsRenamesAndServerChangesOnce;

  /// In lib/src/timeline/room_view.dart.
  ///
  /// In en, this message translates to:
  /// **'Only you can see this: notes, links and drafts, on all your devices'**
  String get onlyYouCanSeeThisNotes;

  /// In lib/src/timeline/room_view.dart.
  ///
  /// In en, this message translates to:
  /// **'Hide user profile'**
  String get hideUserProfile;

  /// In lib/src/timeline/room_view.dart.
  ///
  /// In en, this message translates to:
  /// **'Show user profile'**
  String get showUserProfile;

  /// In lib/src/timeline/room_view.dart.
  ///
  /// In en, this message translates to:
  /// **'Hide member list'**
  String get hideMemberList;

  /// In lib/src/timeline/room_view.dart.
  ///
  /// In en, this message translates to:
  /// **'Show member list'**
  String get showMemberList;

  /// In lib/src/timeline/search.dart.
  ///
  /// In en, this message translates to:
  /// **'Can\'t search that'**
  String get cantSearchThat;

  /// In lib/src/timeline/search.dart.
  ///
  /// In en, this message translates to:
  /// **'Narrow it down with from:, in:, has:, before:, after: or during:. Encrypted channels are searched on this device, as far back as it has loaded.'**
  String get narrowItDownWithFromIn;

  /// In lib/src/timeline/search.dart.
  ///
  /// In en, this message translates to:
  /// **'Search didn\'t work'**
  String get searchDidntWork;

  /// In lib/src/timeline/search.dart.
  ///
  /// In en, this message translates to:
  /// **'Nothing found'**
  String get nothingFound;

  /// In lib/src/timeline/search.dart.
  ///
  /// In en, this message translates to:
  /// **'Try other words, or a wider search.'**
  String get tryOtherWordsOrAWider;

  /// In lib/src/timeline/send_later.dart.
  ///
  /// In en, this message translates to:
  /// **'Pick a day and time…'**
  String get pickADayAndTime;

  /// In lib/src/timeline/send_later.dart.
  ///
  /// In en, this message translates to:
  /// **'This device can\'t read it, but it will still be sent.'**
  String get thisDeviceCantReadItBut;

  /// In lib/src/timeline/send_later.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t send it'**
  String get couldntSendIt2;

  /// In lib/src/timeline/threads.dart.
  ///
  /// In en, this message translates to:
  /// **'Reply in thread'**
  String get replyInThread;

  /// In lib/src/timeline/threads.dart.
  ///
  /// In en, this message translates to:
  /// **'Unfollow thread'**
  String get unfollowThread;

  /// In lib/src/timeline/threads.dart.
  ///
  /// In en, this message translates to:
  /// **'Follow thread: every reply notifies'**
  String get followThreadEveryReplyNotifies;

  /// Part of a sentence, with the rest in bold beside it: After the name of one person, in bold.
  ///
  /// In en, this message translates to:
  /// **' is typing…'**
  String get isTyping;

  /// In lib/src/timeline/uploads.dart.
  ///
  /// In en, this message translates to:
  /// **'Edit: crop, draw, hide a part'**
  String get editCropDrawHideAPart;

  /// In lib/src/timeline/uploads.dart.
  ///
  /// In en, this message translates to:
  /// **'Describe it (alt text)'**
  String get describeItAltText;

  /// In lib/src/timeline/uploads.dart.
  ///
  /// In en, this message translates to:
  /// **'Change its description'**
  String get changeItsDescription;

  /// In lib/src/timeline/uploads.dart.
  ///
  /// In en, this message translates to:
  /// **'Remove attachment'**
  String get removeAttachment;

  /// In lib/src/about.dart.
  ///
  /// In en, this message translates to:
  /// **'Version {label}'**
  String version(Object label);

  /// In lib/src/about.dart.
  ///
  /// In en, this message translates to:
  /// **'What\'s new in each version'**
  String get whatsNewInEachVersion;

  /// In lib/src/about.dart.
  ///
  /// In en, this message translates to:
  /// **'What\'s new in {version}, and each version before'**
  String whatsNewInAndEachVersion(Object version);

  /// In lib/src/about.dart.
  ///
  /// In en, this message translates to:
  /// **'Copyright © 2026 Aaron Nixon and contributors. MIT licence.'**
  String get copyright2026AaronNixonAndContributors;

  /// In lib/src/channel_backgrounds.dart.
  ///
  /// In en, this message translates to:
  /// **'Background for everyone'**
  String get backgroundForEveryone;

  /// In lib/src/channel_backgrounds.dart.
  ///
  /// In en, this message translates to:
  /// **'Your background'**
  String get yourBackground;

  /// In lib/src/channel_backgrounds.dart.
  ///
  /// In en, this message translates to:
  /// **'Shown behind {roomName}\'s messages for everyone in Miscord, unless they set their own or turn backgrounds off.'**
  String shownBehindSMessagesForEveryone(Object roomName);

  /// In lib/src/channel_backgrounds.dart.
  ///
  /// In en, this message translates to:
  /// **'Shown behind {roomName}\'s messages for you, over the server\'s, on each of your devices.'**
  String shownBehindSMessagesForYou(Object roomName);

  /// In lib/src/channel_backgrounds.dart.
  ///
  /// In en, this message translates to:
  /// **'Choose a picture'**
  String get chooseAPicture;

  /// In lib/src/channel_backgrounds.dart.
  ///
  /// In en, this message translates to:
  /// **'Change picture'**
  String get changePicture;

  /// In lib/src/downloads.dart.
  ///
  /// In en, this message translates to:
  /// **'In your Downloads, where your file manager and other apps find them'**
  String get inYourDownloadsWhereYourFile2;

  /// In lib/src/message_header.dart.
  ///
  /// In en, this message translates to:
  /// **'Yesterday at {at}'**
  String yesterdayAt(Object at);

  /// In lib/src/message_header.dart.
  ///
  /// In en, this message translates to:
  /// **'Just now'**
  String get justNow;

  /// In lib/src/message_header.dart.
  ///
  /// In en, this message translates to:
  /// **'A minute ago'**
  String get aMinuteAgo;

  /// In lib/src/message_header.dart.
  ///
  /// In en, this message translates to:
  /// **'An hour ago'**
  String get anHourAgo;

  /// In lib/src/updates.dart.
  ///
  /// In en, this message translates to:
  /// **'Restart to update'**
  String get restartToUpdate;

  /// In lib/src/updates.dart.
  ///
  /// In en, this message translates to:
  /// **'Update'**
  String get update;

  /// In lib/src/user_tags.dart.
  ///
  /// In en, this message translates to:
  /// **'Your tags: only you see them'**
  String get yourTagsOnlyYouSeeThem;

  /// In lib/src/user_tags.dart.
  ///
  /// In en, this message translates to:
  /// **'Add a tag'**
  String get addATag;

  /// In lib/src/user_tags.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save your tags: {errorText}'**
  String couldntSaveYourTags(Object errorText);

  /// In lib/src/user_tags.dart.
  ///
  /// In en, this message translates to:
  /// **'Only in another server'**
  String get onlyInAnotherServer;

  /// In lib/src/user_tags.dart.
  ///
  /// In en, this message translates to:
  /// **'That\'s as many as one person can have'**
  String get thatsAsManyAsOnePerson;

  /// In lib/src/user_tags.dart.
  ///
  /// In en, this message translates to:
  /// **'A new tag, such as \"Knows Rust\"'**
  String get aNewTagSuchAsKnows;

  /// In lib/src/about.dart.
  ///
  /// In en, this message translates to:
  /// **'Inter (font)'**
  String get interFont;

  /// In lib/src/app_icon.dart.
  ///
  /// In en, this message translates to:
  /// **'Some launchers move or remove Miscord\'s home screen shortcut when it changes.'**
  String get someLaunchersMoveOrRemoveMiscords;

  /// In lib/src/app_icon.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t change the icon: {errorText}'**
  String couldntChangeTheIcon(Object errorText);

  /// In lib/src/app_lock.dart.
  ///
  /// In en, this message translates to:
  /// **'Unlock Miscord'**
  String get unlockMiscord;

  /// In lib/src/background.dart.
  ///
  /// In en, this message translates to:
  /// **'Miscord on Android'**
  String get miscordOnAndroid;

  /// In lib/src/blocking.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t unblock {name}: {errorText}'**
  String couldntUnblock(Object name, Object errorText);

  /// In lib/src/blocking.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t block {name}: {errorText}'**
  String couldntBlock(Object name, Object errorText);

  /// In lib/src/desktop.dart.
  ///
  /// In en, this message translates to:
  /// **'Room'**
  String get room;

  /// In lib/src/emoji_font.dart.
  ///
  /// In en, this message translates to:
  /// **'Noto Color Emoji'**
  String get notoColorEmoji;

  /// In lib/src/emoji_style.dart.
  ///
  /// In en, this message translates to:
  /// **'Miscord Emoji {name}'**
  String miscordEmoji(Object name);

  /// In lib/src/emoji_style.dart.
  ///
  /// In en, this message translates to:
  /// **'Segoe UI Emoji'**
  String get segoeUiEmoji;

  /// In lib/src/emoji_style.dart.
  ///
  /// In en, this message translates to:
  /// **'Apple Color Emoji'**
  String get appleColorEmoji;

  /// In lib/src/errors.dart.
  ///
  /// In en, this message translates to:
  /// **'That was still loading. Try again.'**
  String get thatWasStillLoadingTryAgain;

  /// In lib/src/errors.dart.
  ///
  /// In en, this message translates to:
  /// **'That took too long. Try again.'**
  String get thatTookTooLongTryAgain;

  /// In lib/src/errors.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t reach your server. Check your connection and try again.'**
  String get couldntReachYourServerCheckYour;

  /// In lib/src/errors.dart.
  ///
  /// In en, this message translates to:
  /// **'You\'re doing that too fast. Wait a moment and try again.'**
  String get youreDoingThatTooFastWait;

  /// In lib/src/errors.dart.
  ///
  /// In en, this message translates to:
  /// **'That\'s too large for this server.'**
  String get thatsTooLargeForThisServer;

  /// In lib/src/errors.dart.
  ///
  /// In en, this message translates to:
  /// **'That couldn\'t be found. It may have been deleted.'**
  String get thatCouldntBeFoundItMay;

  /// In lib/src/errors.dart.
  ///
  /// In en, this message translates to:
  /// **'You\'ve been signed out. Sign in again.'**
  String get youveBeenSignedOutSignIn;

  /// In lib/src/errors.dart.
  ///
  /// In en, this message translates to:
  /// **'This account has been deactivated.'**
  String get thisAccountHasBeenDeactivated;

  /// In lib/src/errors.dart.
  ///
  /// In en, this message translates to:
  /// **'Your server has reached a limit. Try again later, or ask its admin.'**
  String get yourServerHasReachedALimit;

  /// In lib/src/errors.dart.
  ///
  /// In en, this message translates to:
  /// **'That username is taken.'**
  String get thatUsernameIsTaken;

  /// In lib/src/errors.dart.
  ///
  /// In en, this message translates to:
  /// **'That username isn\'t allowed.'**
  String get thatUsernameIsntAllowed;

  /// In lib/src/errors.dart.
  ///
  /// In en, this message translates to:
  /// **'That address is taken.'**
  String get thatAddressIsTaken;

  /// In lib/src/errors.dart.
  ///
  /// In en, this message translates to:
  /// **'That email address is already in use.'**
  String get thatEmailAddressIsAlreadyIn;

  /// In lib/src/errors.dart.
  ///
  /// In en, this message translates to:
  /// **'That password is too weak.'**
  String get thatPasswordIsTooWeak;

  /// In lib/src/errors.dart.
  ///
  /// In en, this message translates to:
  /// **'That name is reserved on this server.'**
  String get thatNameIsReservedOnThis;

  /// In lib/src/errors.dart.
  ///
  /// In en, this message translates to:
  /// **'Guests can\'t do that here.'**
  String get guestsCantDoThatHere;

  /// In lib/src/errors.dart.
  ///
  /// In en, this message translates to:
  /// **'You aren\'t allowed to do that.'**
  String get youArentAllowedToDoThat;

  /// In lib/src/errors.dart.
  ///
  /// In en, this message translates to:
  /// **'Your server had a problem. Try again in a moment.'**
  String get yourServerHadAProblemTry;

  /// In lib/src/errors.dart.
  ///
  /// In en, this message translates to:
  /// **'Your server refused that.'**
  String get yourServerRefusedThat;

  /// In lib/src/errors.dart.
  ///
  /// In en, this message translates to:
  /// **'This server doesn\'t support that.'**
  String get thisServerDoesntSupportThat;

  /// In lib/src/errors.dart.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong.'**
  String get somethingWentWrong;

  /// In lib/src/gifs.dart.
  ///
  /// In en, this message translates to:
  /// **'Powered by KLIPY'**
  String get poweredByKlipy;

  /// In lib/src/gifs.dart.
  ///
  /// In en, this message translates to:
  /// **'Powered By GIPHY'**
  String get poweredByGiphy;

  /// In lib/src/gifs.dart.
  ///
  /// In en, this message translates to:
  /// **'Powered by Gifbox'**
  String get poweredByGifbox;

  /// In lib/src/global_shortcut.dart.
  ///
  /// In en, this message translates to:
  /// **'Your desktop doesn\'t offer global shortcuts'**
  String get yourDesktopDoesntOfferGlobalShortcuts;

  /// In lib/src/notifications.dart.
  ///
  /// In en, this message translates to:
  /// **'New invite'**
  String get newInvite;

  /// In lib/src/notifications.dart.
  ///
  /// In en, this message translates to:
  /// **'Reminder'**
  String get reminder;

  /// In lib/src/notifications.dart.
  ///
  /// In en, this message translates to:
  /// **'Reply'**
  String get reply;

  /// In lib/src/notifications.dart.
  ///
  /// In en, this message translates to:
  /// **'Reply to {senderName}'**
  String replyTo(Object senderName);

  /// In lib/src/notifications.dart.
  ///
  /// In en, this message translates to:
  /// **'Incoming call'**
  String get incomingCall2;

  /// In lib/src/notifications.dart.
  ///
  /// In en, this message translates to:
  /// **'Incoming call in {place}'**
  String incomingCallIn2(Object place);

  /// In lib/src/notifications.dart.
  ///
  /// In en, this message translates to:
  /// **'Messages sent just to you'**
  String get messagesSentJustToYou;

  /// In lib/src/notifications.dart.
  ///
  /// In en, this message translates to:
  /// **'Messages that mention you or your keywords'**
  String get messagesThatMentionYouOrYour;

  /// In lib/src/notifications.dart.
  ///
  /// In en, this message translates to:
  /// **'People and conversations you made VIPs. To let them through Do Not Disturb too, allow this category to override it'**
  String get peopleAndConversationsYouMadeVips;

  /// In lib/src/notifications.dart.
  ///
  /// In en, this message translates to:
  /// **'Other messages in channels set to notify for everything'**
  String get otherMessagesInChannelsSetTo;

  /// In lib/src/notifications.dart.
  ///
  /// In en, this message translates to:
  /// **'Events you\'re going to or interested in, a little before they start'**
  String get eventsYoureGoingToOrInterested;

  /// In lib/src/notifications.dart.
  ///
  /// In en, this message translates to:
  /// **'Someone calling you while Miscord is closed'**
  String get someoneCallingYouWhileMiscordIs;

  /// In lib/src/notifications.dart.
  ///
  /// In en, this message translates to:
  /// **'Invitations to servers, channels and conversations'**
  String get invitationsToServersChannelsAndConversations;

  /// In lib/src/presence.dart.
  ///
  /// In en, this message translates to:
  /// **'Until tomorrow'**
  String get untilTomorrow;

  /// In lib/src/presence.dart.
  ///
  /// In en, this message translates to:
  /// **'Last seen {ago}'**
  String lastSeen(Object ago);

  /// In lib/src/proxy.dart.
  ///
  /// In en, this message translates to:
  /// **'Tor\'s port is a number up to 65535.'**
  String get torsPortIsANumberUp;

  /// In lib/src/proxy.dart.
  ///
  /// In en, this message translates to:
  /// **'Fill in the proxy\'s address.'**
  String get fillInTheProxysAddress;

  /// In lib/src/proxy.dart.
  ///
  /// In en, this message translates to:
  /// **'Fill in the proxy\'s port.'**
  String get fillInTheProxysPort;

  /// In lib/src/proxy.dart.
  ///
  /// In en, this message translates to:
  /// **'Calls can\'t go through your proxy. To connect them directly, allow it in Settings → Proxy.'**
  String get callsCantGoThroughYourProxy;

  /// In lib/src/screens/account_data.dart.
  ///
  /// In en, this message translates to:
  /// **'Your account export is ready. Save it from Settings → Account data.'**
  String get yourAccountExportIsReadySave;

  /// In lib/src/screens/account_data.dart.
  ///
  /// In en, this message translates to:
  /// **'Saved to {where}'**
  String savedTo(Object where);

  /// In lib/src/screens/account_data.dart.
  ///
  /// In en, this message translates to:
  /// **'Nothing to set'**
  String get nothingToSet;

  /// In lib/src/screens/account_data.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t: this device already has a linking key of its own'**
  String get couldntThisDeviceAlreadyHasA;

  /// In lib/src/screens/account_data.dart.
  ///
  /// In en, this message translates to:
  /// **'Linked with {userId}'**
  String linkedWith(Object userId);

  /// In lib/src/screens/account_data.dart.
  ///
  /// In en, this message translates to:
  /// **'Ready, but {userId} doesn\'t show the link: link it from its own Your data'**
  String readyButDoesntShowTheLink(Object userId);

  /// In lib/src/screens/emoji_manager.dart.
  ///
  /// In en, this message translates to:
  /// **'Pictures and emoji packs'**
  String get picturesAndEmojiPacks;

  /// In lib/src/screens/emoji_manager.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t add :{shortcode}:: {errorText}'**
  String couldntAdd(Object shortcode, Object errorText);

  /// In lib/src/screens/emoji_manager.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t read {filename}: {errorText}'**
  String couldntRead(Object filename, Object errorText);

  /// In lib/src/screens/emoji_manager.dart.
  ///
  /// In en, this message translates to:
  /// **'You have all of them already'**
  String get youHaveAllOfThemAlready;

  /// In lib/src/screens/emoji_manager.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t add {packName}: {errorText}'**
  String couldntAdd2(Object packName, Object errorText);

  /// In lib/src/screens/emoji_manager.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t add :{shortcode}:: {error}'**
  String couldntAdd3(Object shortcode, Object error);

  /// In lib/src/screens/emoji_manager.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t add them: {errorText}'**
  String couldntAddThem(Object errorText);

  /// In lib/src/screens/emoji_manager.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t rename :{shortcode}:: {errorText}'**
  String couldntRename(Object shortcode, Object errorText);

  /// In lib/src/screens/emoji_manager.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t rename the pack: {errorText}'**
  String couldntRenameThePack(Object errorText);

  /// In lib/src/screens/emoji_manager.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t change the pack\'s icon: {errorText}'**
  String couldntChangeThePacksIcon(Object errorText);

  /// In lib/src/screens/emoji_manager.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t change where you use it: {errorText}'**
  String couldntChangeWhereYouUseIt(Object errorText);

  /// In lib/src/screens/emoji_manager.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t remove :{shortcode}:: {errorText}'**
  String couldntRemove(Object shortcode, Object errorText);

  /// In lib/src/screens/home_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'A message you saved'**
  String get aMessageYouSaved;

  /// In lib/src/screens/home_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'You\'ve been let into {inviteName}'**
  String youveBeenLetInto(Object inviteName);

  /// In lib/src/screens/home_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t join {inviteName}: {errorText}'**
  String couldntJoin(Object inviteName, Object errorText);

  /// In lib/src/screens/home_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t accept the invite: {errorText}'**
  String couldntAcceptTheInvite(Object errorText);

  /// In lib/src/screens/home_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t decline the invite: {errorText}'**
  String couldntDeclineTheInvite(Object errorText);

  /// In lib/src/screens/home_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t report it: {errorText}'**
  String couldntReportIt(Object errorText);

  /// In lib/src/screens/home_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Reported, and its sender blocked.'**
  String get reportedAndItsSenderBlocked;

  /// In lib/src/screens/home_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t leave: {errorText}'**
  String couldntLeave(Object errorText);

  /// In lib/src/screens/home_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Left {name}. It\'s still in the list to join again.'**
  String leftItsStillInTheList(Object name);

  /// In lib/src/screens/home_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Joining in your game'**
  String get joiningInYourGame;

  /// In lib/src/screens/home_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Starting the game to join them'**
  String get startingTheGameToJoinThem;

  /// In lib/src/screens/home_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Start the game to join them: it\'s waiting for it'**
  String get startTheGameToJoinThem;

  /// In lib/src/screens/home_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t join: {errorText}'**
  String couldntJoin2(Object errorText);

  /// In lib/src/screens/home_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t message {memberName}: {errorText}'**
  String couldntMessage(Object memberName, Object errorText);

  /// In lib/src/screens/home_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'On the phone'**
  String get onThePhone;

  /// In lib/src/screens/home_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t message {userId}: {errorText}'**
  String couldntMessage2(Object userId, Object errorText);

  /// In lib/src/screens/home_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t find {id}'**
  String couldntFind(Object id);

  /// In lib/src/screens/home_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Asked to join {id}'**
  String askedToJoin(Object id);

  /// In lib/src/screens/home_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t join {id}: {errorText}'**
  String couldntJoin3(Object id, Object errorText);

  /// In lib/src/screens/message_header_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Always shown. In their role\'s colour, or the one they picked'**
  String get alwaysShownInTheirRolesColour;

  /// In lib/src/screens/message_header_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'The tag of a server they chose to wear'**
  String get theTagOfAServerThey2;

  /// In lib/src/screens/message_header_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'From their profile'**
  String get fromTheirProfile;

  /// In lib/src/screens/message_header_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Their highest role in the server'**
  String get theirHighestRoleInTheServer;

  /// In lib/src/screens/message_header_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'The labels you gave them; only you see them'**
  String get theLabelsYouGaveThemOnly;

  /// In lib/src/screens/message_header_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'When they sent it, written as you choose below'**
  String get whenTheySentItWrittenAs;

  /// In lib/src/screens/message_header_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'The time where they were, if they show their time zone on their profile; left out when it was the same as yours'**
  String get theTimeWhereTheyWereIf;

  /// In lib/src/screens/message_header_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'The status they had when they sent it, if they send it with their messages'**
  String get theStatusTheyHadWhenThey;

  /// In lib/src/screens/message_header_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'The game or music they had on when they sent it, if they share that with their messages'**
  String get theGameOrMusicTheyHad;

  /// In lib/src/screens/pack_browser.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t change that: {errorText}'**
  String couldntChangeThat(Object errorText);

  /// In lib/src/screens/pack_browser.dart.
  ///
  /// In en, this message translates to:
  /// **'You have all of these already'**
  String get youHaveAllOfTheseAlready;

  /// In lib/src/screens/pack_browser.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t copy the pack: {errorText}'**
  String couldntCopyThePack(Object errorText);

  /// In lib/src/screens/pack_browser.dart.
  ///
  /// In en, this message translates to:
  /// **'Added :{shortcode}: to {place}'**
  String addedTo(Object shortcode, Object place);

  /// In lib/src/screens/pack_browser.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t add it: {errorText}'**
  String couldntAddIt(Object errorText);

  /// In lib/src/screens/profile_editor.dart.
  ///
  /// In en, this message translates to:
  /// **'Avatar'**
  String get avatar;

  /// In lib/src/screens/profile_editor.dart.
  ///
  /// In en, this message translates to:
  /// **'Banner'**
  String get banner;

  /// In lib/src/screens/roles_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t create the role: {errorText}'**
  String couldntCreateTheRole(Object errorText);

  /// In lib/src/screens/roles_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t reorder the roles: {errorText}'**
  String couldntReorderTheRoles(Object errorText);

  /// In lib/src/screens/roles_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t change who has the role: {errorText}'**
  String couldntChangeWhoHasTheRole(Object errorText);

  /// In lib/src/screens/roles_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t delete the role: {errorText}'**
  String couldntDeleteTheRole(Object errorText);

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'The {what} is upgraded. Its new version is in its place.'**
  String theIsUpgradedItsNewVersion(Object what);

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t upgrade the {what}: {errorText}'**
  String couldntUpgradeThe(Object what, Object errorText);

  /// In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Channel list'**
  String get channelList;

  /// In lib/src/screens/sessions_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t open your account page: {url}'**
  String couldntOpenYourAccountPage(Object url);

  /// In lib/src/screens/sessions_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t change its notifications: {errorText}'**
  String couldntChangeItsNotifications(Object errorText);

  /// In lib/src/screens/sessions_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t rename it: {errorText}'**
  String couldntRenameIt(Object errorText);

  /// In lib/src/screens/sessions_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t sign out: {errorText}'**
  String couldntSignOut(Object errorText);

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'That isn\'t a theme Miscord can read: it needs a background (or a gradient), foreground and accent.'**
  String get thatIsntAThemeMiscordCan;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Like Element'**
  String get likeElement;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Like Discord'**
  String get likeDiscord;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Smooth corners'**
  String get smoothCorners;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Like Armada'**
  String get likeArmada;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Square cut'**
  String get squareCut;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Links show as plain links.'**
  String get linksShowAsPlainLinks;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'In rooms that aren\'t encrypted'**
  String get inRoomsThatArentEncrypted;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Your homeserver fetches the page for you, so it sees the link; it could read those messages anyway.'**
  String get yourHomeserverFetchesThePageFor;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Encrypted rooms too. Your homeserver then sees links sent there, which it otherwise couldn\'t read.'**
  String get encryptedRoomsTooYourHomeserverThen;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Send it automatically'**
  String get sendItAutomatically;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'The earlier messages open for them by themselves.'**
  String get theEarlierMessagesOpenForThem;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Ask me first'**
  String get askMeFirst;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'You\'re asked who wants which channel\'s history.'**
  String get youreAskedWhoWantsWhichChannels;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'They\'ll have to ask someone else who was there.'**
  String get theyllHaveToAskSomeoneElse;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Miscord log'**
  String get miscordLog;

  /// In lib/src/screens/settings_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'FCM distributor'**
  String get fcmDistributor;

  /// In lib/src/self_update.dart.
  ///
  /// In en, this message translates to:
  /// **'Miscord\'s folder can\'t be written to'**
  String get miscordsFolderCantBeWrittenTo;

  /// In lib/src/self_update.dart.
  ///
  /// In en, this message translates to:
  /// **'Miscord (update)'**
  String get miscordUpdate;

  /// In lib/src/shortcuts.dart.
  ///
  /// In en, this message translates to:
  /// **'Ctrl'**
  String get ctrl;

  /// In lib/src/shortcuts.dart.
  ///
  /// In en, this message translates to:
  /// **'Alt'**
  String get alt2;

  /// In lib/src/shortcuts.dart.
  ///
  /// In en, this message translates to:
  /// **'Getting around'**
  String get gettingAround;

  /// In lib/src/shortcuts.dart.
  ///
  /// In en, this message translates to:
  /// **'Previous or next channel'**
  String get previousOrNextChannel;

  /// In lib/src/shortcuts.dart.
  ///
  /// In en, this message translates to:
  /// **'Previous or next unread channel'**
  String get previousOrNextUnreadChannel;

  /// In lib/src/shortcuts.dart.
  ///
  /// In en, this message translates to:
  /// **'Previous or next channel with a mention'**
  String get previousOrNextChannelWithA;

  /// In lib/src/shortcuts.dart.
  ///
  /// In en, this message translates to:
  /// **'Previous or next server'**
  String get previousOrNextServer;

  /// In lib/src/shortcuts.dart.
  ///
  /// In en, this message translates to:
  /// **'Show these shortcuts'**
  String get showTheseShortcuts;

  /// In lib/src/shortcuts.dart.
  ///
  /// In en, this message translates to:
  /// **'Mark the channel read'**
  String get markTheChannelRead;

  /// In lib/src/shortcuts.dart.
  ///
  /// In en, this message translates to:
  /// **'Mark the server read'**
  String get markTheServerRead;

  /// In lib/src/shortcuts.dart.
  ///
  /// In en, this message translates to:
  /// **'Edit your last message, in an empty box'**
  String get editYourLastMessageInAn;

  /// In lib/src/shortcuts.dart.
  ///
  /// In en, this message translates to:
  /// **'New line'**
  String get newLine;

  /// In lib/src/shortcuts.dart.
  ///
  /// In en, this message translates to:
  /// **'Stop replying or editing'**
  String get stopReplyingOrEditing;

  /// In lib/src/shortcuts.dart.
  ///
  /// In en, this message translates to:
  /// **'Any letter'**
  String get anyLetter;

  /// In lib/src/shortcuts.dart.
  ///
  /// In en, this message translates to:
  /// **'Start typing a message'**
  String get startTypingAMessage;

  /// In lib/src/shortcuts.dart.
  ///
  /// In en, this message translates to:
  /// **'Mute or unmute'**
  String get muteOrUnmute;

  /// In lib/src/shortcuts.dart.
  ///
  /// In en, this message translates to:
  /// **'Deafen or undeafen'**
  String get deafenOrUndeafen;

  /// In lib/src/spelling.dart.
  ///
  /// In en, this message translates to:
  /// **'Add to dictionary'**
  String get addToDictionary;

  /// In lib/src/taskbar_buttons.dart.
  ///
  /// In en, this message translates to:
  /// **'Leave the call'**
  String get leaveTheCall;

  /// In lib/src/timeline/attachments.dart.
  ///
  /// In en, this message translates to:
  /// **'Saved {filename}'**
  String saved2(Object filename);

  /// In lib/src/timeline/attachments.dart.
  ///
  /// In en, this message translates to:
  /// **'Saved {filename} to {where}'**
  String savedTo2(Object filename, Object where);

  /// In lib/src/timeline/attachments.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save {filename}: {code}'**
  String couldntSave2(Object filename, Object code);

  /// In lib/src/timeline/attachments.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save {filename}: {errorText}'**
  String couldntSave3(Object filename, Object errorText);

  /// In lib/src/timeline/attachments.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t open {filename}: {message}'**
  String couldntOpen3(Object filename, Object message);

  /// In lib/src/timeline/attachments.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t open {filename}: {errorText}'**
  String couldntOpen4(Object filename, Object errorText);

  /// In lib/src/timeline/attachments.dart.
  ///
  /// In en, this message translates to:
  /// **'Open link'**
  String get openLink;

  /// In lib/src/timeline/autocomplete.dart.
  ///
  /// In en, this message translates to:
  /// **'Emoji matching :{query}'**
  String emojiMatching(Object query);

  /// In lib/src/timeline/code_cards.dart.
  ///
  /// In en, this message translates to:
  /// **'Not planned'**
  String get notPlanned;

  /// In lib/src/timeline/location_card.dart.
  ///
  /// In en, this message translates to:
  /// **'{sender}\'s live location'**
  String sLiveLocation(Object sender);

  /// In lib/src/timeline/location_card.dart.
  ///
  /// In en, this message translates to:
  /// **'A live pin from {sender}'**
  String aLivePinFrom(Object sender);

  /// In lib/src/timeline/location_card.dart.
  ///
  /// In en, this message translates to:
  /// **'A place {sender} pinned'**
  String aPlacePinned(Object sender);

  /// In lib/src/timeline/message_tile.dart.
  ///
  /// In en, this message translates to:
  /// **'Its key came from a backup or was shared later, so who sent it can\'t be proven on this device.'**
  String get itsKeyCameFromABackup;

  /// In lib/src/timeline/message_tile.dart.
  ///
  /// In en, this message translates to:
  /// **'Encrypted by a device Miscord doesn\'t know; it may have been signed out.'**
  String get encryptedByADeviceMiscordDoesnt;

  /// In lib/src/timeline/message_tile.dart.
  ///
  /// In en, this message translates to:
  /// **'Encrypted by a device its owner hasn\'t verified.'**
  String get encryptedByADeviceItsOwner;

  /// In lib/src/timeline/message_tile.dart.
  ///
  /// In en, this message translates to:
  /// **'From someone you haven\'t verified.'**
  String get fromSomeoneYouHaventVerified;

  /// In lib/src/timeline/message_tile.dart.
  ///
  /// In en, this message translates to:
  /// **'Their identity has changed since you verified them.'**
  String get theirIdentityHasChangedSinceYou;

  /// In lib/src/timeline/message_tile.dart.
  ///
  /// In en, this message translates to:
  /// **'The sender doesn\'t match the device that encrypted it.'**
  String get theSenderDoesntMatchTheDevice;

  /// In lib/src/timeline/message_tile.dart.
  ///
  /// In en, this message translates to:
  /// **'Sent without encryption, in an encrypted room.'**
  String get sentWithoutEncryptionInAnEncrypted;

  /// In lib/src/timeline/room_view.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t pin that message: {errorText}'**
  String couldntPinThatMessage(Object errorText);

  /// In lib/src/timeline/room_view.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t unpin that message: {errorText}'**
  String couldntUnpinThatMessage(Object errorText);

  /// In lib/src/timeline/room_view.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t undo: {errorText}'**
  String couldntUndo(Object errorText);

  /// In lib/src/timeline/room_view.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t wave: {errorText}'**
  String couldntWave(Object errorText);

  /// In lib/src/timeline/room_view.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t ban {memberName}: {errorText}'**
  String couldntBan(Object memberName, Object errorText);

  /// In lib/src/timeline/room_view.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t kick {memberName}: {errorText}'**
  String couldntKick(Object memberName, Object errorText);

  /// In lib/src/timeline/room_view.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t delete {memberName}\'s messages: {errorText}'**
  String couldntDeleteSMessages(Object memberName, Object errorText);

  /// In lib/src/timeline/room_view.dart.
  ///
  /// In en, this message translates to:
  /// **'Lifted {memberName}\'s timeout.'**
  String liftedSTimeout(Object memberName);

  /// In lib/src/timeline/room_view.dart.
  ///
  /// In en, this message translates to:
  /// **'Timed out {memberName}.'**
  String timedOut2(Object memberName);

  /// In lib/src/timeline/room_view.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t lift the timeout: {errorText}'**
  String couldntLiftTheTimeout(Object errorText);

  /// In lib/src/timeline/room_view.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t time out {memberName}: {errorText}'**
  String couldntTimeOut(Object memberName, Object errorText);

  /// In lib/src/timeline/search_query.dart.
  ///
  /// In en, this message translates to:
  /// **'No one here is called \"{name}\".'**
  String noOneHereIsCalled(Object name);

  /// In lib/src/timeline/search_query.dart.
  ///
  /// In en, this message translates to:
  /// **'There\'s no channel called \"{name}\" here.'**
  String theresNoChannelCalledHere(Object name);

  /// In lib/src/timeline/search_query.dart.
  ///
  /// In en, this message translates to:
  /// **'{key}: takes a day like 2026-11-28, today or yesterday.'**
  String takesADayLike202611(Object key);

  /// In lib/src/timeline/send_later.dart.
  ///
  /// In en, this message translates to:
  /// **'In 1 hour'**
  String get in1Hour;

  /// In lib/src/timeline/send_later.dart.
  ///
  /// In en, this message translates to:
  /// **'In 3 hours'**
  String get in3Hours;

  /// In lib/src/timeline/send_later.dart.
  ///
  /// In en, this message translates to:
  /// **'This evening'**
  String get thisEvening;

  /// In lib/src/timeline/send_later.dart.
  ///
  /// In en, this message translates to:
  /// **'Tomorrow morning'**
  String get tomorrowMorning;

  /// In lib/src/timeline/send_later.dart.
  ///
  /// In en, this message translates to:
  /// **'Monday morning'**
  String get mondayMorning;

  /// In lib/src/timeline/send_later.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t change it'**
  String get couldntChangeIt3;

  /// In lib/src/timeline/threads.dart.
  ///
  /// In en, this message translates to:
  /// **'Asked to verify'**
  String get askedToVerify2;

  /// In lib/src/timeline/threads.dart.
  ///
  /// In en, this message translates to:
  /// **'Thread'**
  String get thread;

  /// In lib/src/timeline/timeline_controller.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t send {fileName}: {errorText}'**
  String couldntSend(Object fileName, Object errorText);

  /// In lib/src/tray.dart.
  ///
  /// In en, this message translates to:
  /// **'Open Miscord'**
  String get openMiscord;

  /// In lib/src/tray.dart.
  ///
  /// In en, this message translates to:
  /// **'Quit Miscord'**
  String get quitMiscord;

  /// In lib/src/updates.dart.
  ///
  /// In en, this message translates to:
  /// **'Miscord (update check)'**
  String get miscordUpdateCheck;

  /// In lib/src/updates.dart.
  ///
  /// In en, this message translates to:
  /// **'You have the latest version.'**
  String get youHaveTheLatestVersion;

  /// In lib/src/updates.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t check: {errorText}'**
  String couldntCheck(Object errorText);

  /// In lib/src/vip.dart.
  ///
  /// In en, this message translates to:
  /// **'{name} always gets through now, even muted or paused.'**
  String alwaysGetsThroughNowEvenMuted(Object name);

  /// In lib/src/vip.dart.
  ///
  /// In en, this message translates to:
  /// **'{name} is no longer a VIP.'**
  String isNoLongerAVip(Object name);

  /// In lib/src/vip.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t change {name}: {errorText}'**
  String couldntChange(Object name, Object errorText);

  /// In lib/src/widgets/automod.dart.
  ///
  /// In en, this message translates to:
  /// **'Blocked words'**
  String get blockedWords;

  /// In lib/src/widgets/automod.dart.
  ///
  /// In en, this message translates to:
  /// **'Whole words, or with * for any letters (scam*), or phrases'**
  String get wholeWordsOrWithForAny;

  /// In lib/src/widgets/automod.dart.
  ///
  /// In en, this message translates to:
  /// **'Blocked phrases (patterns)'**
  String get blockedPhrasesPatterns;

  /// In lib/src/widgets/automod.dart.
  ///
  /// In en, this message translates to:
  /// **'Regular expressions, one a line'**
  String get regularExpressionsOneALine;

  /// In lib/src/widgets/automod.dart.
  ///
  /// In en, this message translates to:
  /// **'Links to anywhere but the domains allowed'**
  String get linksToAnywhereButTheDomains;

  /// In lib/src/widgets/automod.dart.
  ///
  /// In en, this message translates to:
  /// **'Invites to other servers, Matrix rooms, Discord, Telegram, WhatsApp'**
  String get invitesToOtherServersMatrixRooms;

  /// In lib/src/widgets/automod.dart.
  ///
  /// In en, this message translates to:
  /// **'Mass mentions'**
  String get massMentions;

  /// In lib/src/widgets/automod.dart.
  ///
  /// In en, this message translates to:
  /// **'More than so many people mentioned in a message'**
  String get moreThanSoManyPeopleMentioned;

  /// In lib/src/widgets/automod.dart.
  ///
  /// In en, this message translates to:
  /// **'No words yet'**
  String get noWordsYet;

  /// In lib/src/widgets/automod.dart.
  ///
  /// In en, this message translates to:
  /// **'No patterns yet'**
  String get noPatternsYet;

  /// In lib/src/widgets/automod.dart.
  ///
  /// In en, this message translates to:
  /// **'Every link'**
  String get everyLink;

  /// In lib/src/widgets/automod.dart.
  ///
  /// In en, this message translates to:
  /// **'Invites to elsewhere'**
  String get invitesToElsewhere;

  /// In lib/src/widgets/automod.dart.
  ///
  /// In en, this message translates to:
  /// **'More than {max} mentions'**
  String moreThanMentions(Object max);

  /// In lib/src/widgets/bots.dart.
  ///
  /// In en, this message translates to:
  /// **'Gets admin rights in the channels it\'s in.'**
  String get getsAdminRightsInTheChannels;

  /// In lib/src/widgets/bots.dart.
  ///
  /// In en, this message translates to:
  /// **'Gets moderator rights in the channels it\'s in, which it needs to work.'**
  String get getsModeratorRightsInTheChannels;

  /// In lib/src/widgets/bots.dart.
  ///
  /// In en, this message translates to:
  /// **'Gets a little more than everyone\'s level in the channels it\'s in.'**
  String get getsALittleMoreThanEveryones;

  /// In lib/src/widgets/call_stage.dart.
  ///
  /// In en, this message translates to:
  /// **'Call · Miscord'**
  String get callMiscord;

  /// In lib/src/widgets/catch_up.dart.
  ///
  /// In en, this message translates to:
  /// **'Threads you follow'**
  String get threadsYouFollow;

  /// In lib/src/widgets/catch_up.dart.
  ///
  /// In en, this message translates to:
  /// **'Other conversations'**
  String get otherConversations;

  /// In lib/src/widgets/catch_up.dart.
  ///
  /// In en, this message translates to:
  /// **'You were away {awayFor}: {what}{mentions}.'**
  String youWereAway(Object awayFor, Object what, Object mentions);

  /// In lib/src/widgets/chat_preview.dart.
  ///
  /// In en, this message translates to:
  /// **'Brings snacks'**
  String get bringsSnacks;

  /// In lib/src/widgets/chat_preview.dart.
  ///
  /// In en, this message translates to:
  /// **'Snack Attack'**
  String get snackAttack;

  /// In lib/src/widgets/desktop_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Mute me in a voice call'**
  String get muteMeInAVoiceCall;

  /// In lib/src/widgets/desktop_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Mute and deafen me in a voice call'**
  String get muteAndDeafenMeInA;

  /// In lib/src/widgets/desktop_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Say \"On the phone\" as my status'**
  String get sayOnThePhoneAsMy;

  /// In lib/src/widgets/event_repeat.dart.
  ///
  /// In en, this message translates to:
  /// **'Every weekday'**
  String get everyWeekday;

  /// In lib/src/widgets/event_repeat.dart.
  ///
  /// In en, this message translates to:
  /// **'Every day'**
  String get everyDay;

  /// In lib/src/widgets/event_repeat.dart.
  ///
  /// In en, this message translates to:
  /// **'Every {n} days'**
  String everyDays(Object n);

  /// In lib/src/widgets/event_repeat.dart.
  ///
  /// In en, this message translates to:
  /// **'Every other {days}'**
  String everyOther(Object days);

  /// In lib/src/widgets/event_repeat.dart.
  ///
  /// In en, this message translates to:
  /// **'Every {n} weeks on {days}'**
  String everyWeeksOn(Object n, Object days);

  /// In lib/src/widgets/event_repeat.dart.
  ///
  /// In en, this message translates to:
  /// **'Every other month'**
  String get everyOtherMonth;

  /// In lib/src/widgets/event_repeat.dart.
  ///
  /// In en, this message translates to:
  /// **'Every {n} months'**
  String everyMonths(Object n);

  /// In lib/src/widgets/event_repeat.dart.
  ///
  /// In en, this message translates to:
  /// **'Every year'**
  String get everyYear;

  /// In lib/src/widgets/event_repeat.dart.
  ///
  /// In en, this message translates to:
  /// **'Every {n} years'**
  String everyYears(Object n);

  /// In lib/src/widgets/friends_view.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t remove them'**
  String get couldntRemoveThem;

  /// In lib/src/widgets/friends_view.dart.
  ///
  /// In en, this message translates to:
  /// **'Friend request sent to {name}.'**
  String friendRequestSentTo(Object name);

  /// In lib/src/widgets/friends_view.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t send it: {errorText}'**
  String couldntSendIt(Object errorText);

  /// In lib/src/widgets/home_list.dart.
  ///
  /// In en, this message translates to:
  /// **'Wants to message you'**
  String get wantsToMessageYou;

  /// In lib/src/widgets/home_list.dart.
  ///
  /// In en, this message translates to:
  /// **'Server invite'**
  String get serverInvite;

  /// In lib/src/widgets/home_list.dart.
  ///
  /// In en, this message translates to:
  /// **'Server invite from {from}'**
  String serverInviteFrom(Object from);

  /// In lib/src/widgets/home_list.dart.
  ///
  /// In en, this message translates to:
  /// **'Room invite'**
  String get roomInvite;

  /// In lib/src/widgets/home_list.dart.
  ///
  /// In en, this message translates to:
  /// **'Invited by {from}'**
  String invitedBy(Object from);

  /// In lib/src/widgets/identity_warnings.dart.
  ///
  /// In en, this message translates to:
  /// **'{who}\'s identity changed. They may have signed in again without their old keys, or it may be someone else. Check with them another way if it matters.'**
  String sIdentityChangedTheyMayHave(Object who);

  /// In lib/src/widgets/identity_warnings.dart.
  ///
  /// In en, this message translates to:
  /// **'{who}\'s identity changed since you verified them. Until you withdraw that verification, messages to them may not send.'**
  String sIdentityChangedSinceYouVerified(Object who);

  /// In lib/src/widgets/lockdown.dart.
  ///
  /// In en, this message translates to:
  /// **'Locked down {end}, {held}.'**
  String lockedDown(Object end, Object held);

  /// In lib/src/widgets/playing_now.dart.
  ///
  /// In en, this message translates to:
  /// **'Playing {pName}'**
  String playing(Object pName);

  /// In lib/src/widgets/playing_now.dart.
  ///
  /// In en, this message translates to:
  /// **'Listening to {pName}'**
  String listeningTo(Object pName);

  /// In lib/src/widgets/playing_now.dart.
  ///
  /// In en, this message translates to:
  /// **'LISTENING ON {toUpperCase}'**
  String listeningOn(Object toUpperCase);

  /// In lib/src/widgets/playing_now.dart.
  ///
  /// In en, this message translates to:
  /// **'LISTENING TO MUSIC'**
  String get listeningToMusic;

  /// In lib/src/widgets/proxy_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Reached {server} through it in {inMilliseconds} ms.'**
  String reachedThroughItInMs(Object server, Object inMilliseconds);

  /// In lib/src/widgets/proxy_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t reach {server} through it: {errorText}'**
  String couldntReachThroughIt(Object server, Object errorText);

  /// In lib/src/widgets/server_events.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t cancel it: {errorText}'**
  String couldntCancelIt2(Object errorText);

  /// In lib/src/widgets/server_events.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t skip it: {errorText}'**
  String couldntSkipIt(Object errorText);

  /// In lib/src/widgets/server_events.dart.
  ///
  /// In en, this message translates to:
  /// **'In {serverName} on Miscord'**
  String inOnMiscord(Object serverName);

  /// In lib/src/widgets/server_events.dart.
  ///
  /// In en, this message translates to:
  /// **'No calendar app here takes events.'**
  String get noCalendarAppHereTakesEvents;

  /// In lib/src/widgets/server_events.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t add it to your calendar: {errorText}'**
  String couldntAddItToYourCalendar(Object errorText);

  /// In lib/src/widgets/user_panel.dart.
  ///
  /// In en, this message translates to:
  /// **'Shown as away'**
  String get shownAsAway;

  /// In lib/src/widgets/user_panel.dart.
  ///
  /// In en, this message translates to:
  /// **'You won\'t get notifications on any device'**
  String get youWontGetNotificationsOnAny;

  /// In lib/src/widgets/user_panel.dart, atop the status menu when the account's homeserver has presence turned off.
  ///
  /// In en, this message translates to:
  /// **'Your server doesn\'t share status, so others see you as offline whatever you pick here'**
  String get serverDoesntShareStatus;

  /// In lib/src/widgets/user_panel.dart.
  ///
  /// In en, this message translates to:
  /// **'You won\'t appear online, but can still use Miscord'**
  String get youWontAppearOnlineButCan;

  /// In lib/src/screens/roles_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Send messages'**
  String get sendMessages;

  /// In lib/src/screens/roles_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Post in text channels.'**
  String get postInTextChannels;

  /// In lib/src/screens/roles_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Add reactions'**
  String get addReactions;

  /// In lib/src/screens/roles_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'React to messages with emoji.'**
  String get reactToMessagesWithEmoji;

  /// In lib/src/screens/roles_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Join voice channels.'**
  String get joinVoiceChannels;

  /// In lib/src/screens/roles_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Priority speaker'**
  String get prioritySpeaker;

  /// In lib/src/screens/roles_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Everyone else in a call is turned down while they talk. Administrator doesn\'t bring it.'**
  String get everyoneElseInACallIs;

  /// In lib/src/screens/roles_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Create invite'**
  String get createInvite;

  /// In lib/src/screens/roles_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Invite new people to the server.'**
  String get inviteNewPeopleToTheServer;

  /// In lib/src/screens/roles_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Mention @room'**
  String get mentionRoom;

  /// In lib/src/screens/roles_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Notify everyone in a channel at once.'**
  String get notifyEveryoneInAChannelAt;

  /// In lib/src/screens/roles_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Manage messages'**
  String get manageMessages;

  /// In lib/src/screens/roles_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Delete other people\'s messages.'**
  String get deleteOtherPeoplesMessages;

  /// In lib/src/screens/roles_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Manage channels'**
  String get manageChannels;

  /// In lib/src/screens/roles_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Create, rename and delete channels and categories.'**
  String get createRenameAndDeleteChannelsAnd;

  /// In lib/src/screens/roles_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Manage events'**
  String get manageEvents;

  /// In lib/src/screens/roles_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Schedule the server\'s events, and change or cancel them.'**
  String get scheduleTheServersEventsAndChange;

  /// In lib/src/screens/roles_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Kick members'**
  String get kickMembers;

  /// In lib/src/screens/roles_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Remove people from channels and the server. They can come back if invited.'**
  String get removePeopleFromChannelsAndThe;

  /// In lib/src/screens/roles_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Ban members'**
  String get banMembers;

  /// In lib/src/screens/roles_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Remove people for good.'**
  String get removePeopleForGood;

  /// In lib/src/screens/roles_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Manage roles'**
  String get manageRoles;

  /// In lib/src/screens/roles_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Create and change roles, and hand them out.'**
  String get createAndChangeRolesAndHand;

  /// In lib/src/screens/roles_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Administrator'**
  String get administrator;

  /// In lib/src/screens/roles_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Every permission, and power over everything in the server. Give it carefully.'**
  String get everyPermissionAndPowerOverEverything;

  /// In lib/src/screens/roles_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Permissions'**
  String get permissions2;

  /// In lib/src/soundboard.dart.
  ///
  /// In en, this message translates to:
  /// **'Air horn'**
  String get airHorn;

  /// In lib/src/soundboard.dart.
  ///
  /// In en, this message translates to:
  /// **'Ba-dum-tss'**
  String get baDumTss;

  /// In lib/src/soundboard.dart.
  ///
  /// In en, this message translates to:
  /// **'Sad trombone'**
  String get sadTrombone;

  /// In lib/src/soundboard.dart.
  ///
  /// In en, this message translates to:
  /// **'Ta-da'**
  String get taDa;

  /// In lib/src/soundboard.dart.
  ///
  /// In en, this message translates to:
  /// **'Applause'**
  String get applause;

  /// In lib/src/soundboard.dart.
  ///
  /// In en, this message translates to:
  /// **'Drum roll'**
  String get drumRoll;

  /// In lib/src/soundboard.dart.
  ///
  /// In en, this message translates to:
  /// **'Crickets'**
  String get crickets;

  /// In lib/src/soundboard.dart.
  ///
  /// In en, this message translates to:
  /// **'Boing'**
  String get boing;

  /// In lib/src/soundboard.dart.
  ///
  /// In en, this message translates to:
  /// **'Whoosh'**
  String get whoosh;

  /// In lib/src/soundboard.dart.
  ///
  /// In en, this message translates to:
  /// **'Pew pew'**
  String get pewPew;

  /// In lib/src/soundboard.dart.
  ///
  /// In en, this message translates to:
  /// **'Ding'**
  String get ding;

  /// In lib/src/soundboard.dart.
  ///
  /// In en, this message translates to:
  /// **'Wrong'**
  String get wrong;

  /// In lib/src/soundboard.dart.
  ///
  /// In en, this message translates to:
  /// **'Gong'**
  String get gong;

  /// In lib/src/timeline/autocomplete.dart.
  ///
  /// In en, this message translates to:
  /// **'Say what you\'re doing: \"* Sam waves\"'**
  String get sayWhatYoureDoingSamWaves;

  /// In lib/src/timeline/autocomplete.dart.
  ///
  /// In en, this message translates to:
  /// **'Hides the whole message until it\'s tapped'**
  String get hidesTheWholeMessageUntilIts;

  /// In lib/src/timeline/autocomplete.dart.
  ///
  /// In en, this message translates to:
  /// **'Sends it with confetti 🎉'**
  String get sendsItWithConfetti;

  /// In lib/src/timeline/autocomplete.dart.
  ///
  /// In en, this message translates to:
  /// **'Sends it with fireworks 🎆'**
  String get sendsItWithFireworks;

  /// In lib/src/timeline/autocomplete.dart.
  ///
  /// In en, this message translates to:
  /// **'Sends it with love 💝'**
  String get sendsItWithLove;

  /// In lib/src/timeline/autocomplete.dart.
  ///
  /// In en, this message translates to:
  /// **'Sends it with snow falling ❄️'**
  String get sendsItWithSnowFalling;

  /// In lib/src/timeline/autocomplete.dart.
  ///
  /// In en, this message translates to:
  /// **'Sends it with rain falling 🌧️'**
  String get sendsItWithRainFalling;

  /// In lib/src/timeline/autocomplete.dart.
  ///
  /// In en, this message translates to:
  /// **'Sends it with space invaders 👾'**
  String get sendsItWithSpaceInvaders;

  /// In lib/src/timeline/autocomplete.dart.
  ///
  /// In en, this message translates to:
  /// **'Members'**
  String get members;

  /// In lib/src/timeline/autocomplete.dart.
  ///
  /// In en, this message translates to:
  /// **'Commands'**
  String get commands;

  /// In lib/src/timeline/polls.dart.
  ///
  /// In en, this message translates to:
  /// **'Until I end it'**
  String get untilIEndIt;

  /// In lib/src/timeline/polls.dart.
  ///
  /// In en, this message translates to:
  /// **'Answer {i}'**
  String answer(Object i);

  /// In lib/src/widgets/automod.dart.
  ///
  /// In en, this message translates to:
  /// **'Links'**
  String get links;

  /// In lib/src/widgets/automod.dart.
  ///
  /// In en, this message translates to:
  /// **'Invites'**
  String get invites;

  /// In lib/src/widgets/automod.dart.
  ///
  /// In en, this message translates to:
  /// **'Delete it'**
  String get deleteIt;

  /// In lib/src/widgets/automod.dart.
  ///
  /// In en, this message translates to:
  /// **'Only tell moderators'**
  String get onlyTellModerators;

  /// In lib/src/widgets/discord_bring_over.dart.
  ///
  /// In en, this message translates to:
  /// **'Under '**
  String get under;

  /// In lib/src/widgets/discord_bring_over.dart.
  ///
  /// In en, this message translates to:
  /// **'Bot'**
  String get bot;

  /// In lib/src/widgets/emoji_picker.dart.
  ///
  /// In en, this message translates to:
  /// **'Smileys & Emotion'**
  String get smileysEmotion;

  /// In lib/src/widgets/emoji_picker.dart.
  ///
  /// In en, this message translates to:
  /// **'People & Body'**
  String get peopleBody;

  /// In lib/src/widgets/emoji_picker.dart.
  ///
  /// In en, this message translates to:
  /// **'Animals & Nature'**
  String get animalsNature;

  /// In lib/src/widgets/emoji_picker.dart.
  ///
  /// In en, this message translates to:
  /// **'Food & Drink'**
  String get foodDrink;

  /// In lib/src/widgets/emoji_picker.dart.
  ///
  /// In en, this message translates to:
  /// **'Travel & Places'**
  String get travelPlaces;

  /// In lib/src/widgets/emoji_picker.dart.
  ///
  /// In en, this message translates to:
  /// **'Activities'**
  String get activities;

  /// In lib/src/widgets/emoji_picker.dart.
  ///
  /// In en, this message translates to:
  /// **'Objects'**
  String get objects;

  /// In lib/src/widgets/emoji_picker.dart.
  ///
  /// In en, this message translates to:
  /// **'Symbols'**
  String get symbols;

  /// In lib/src/widgets/emoji_picker.dart.
  ///
  /// In en, this message translates to:
  /// **'Flags'**
  String get flags;

  /// In lib/src/widgets/lockdown.dart.
  ///
  /// In en, this message translates to:
  /// **'Until I lift it'**
  String get untilILiftIt;

  /// In lib/src/widgets/lockdown.dart.
  ///
  /// In en, this message translates to:
  /// **'Nobody: only stop new people joining'**
  String get nobodyOnlyStopNewPeopleJoining;

  /// In lib/src/widgets/lockdown.dart.
  ///
  /// In en, this message translates to:
  /// **'Joined in the last 10 minutes'**
  String get joinedInTheLast10Minutes;

  /// In lib/src/widgets/lockdown.dart.
  ///
  /// In en, this message translates to:
  /// **'Joined in the last hour'**
  String get joinedInTheLastHour;

  /// In lib/src/widgets/lockdown.dart.
  ///
  /// In en, this message translates to:
  /// **'Joined in the last day'**
  String get joinedInTheLastDay;

  /// In lib/src/widgets/lockdown.dart.
  ///
  /// In en, this message translates to:
  /// **'Joined in the last week'**
  String get joinedInTheLastWeek;

  /// In lib/src/widgets/moderation.dart.
  ///
  /// In en, this message translates to:
  /// **'Don\'t delete any'**
  String get dontDeleteAny;

  /// In lib/src/widgets/moderation.dart.
  ///
  /// In en, this message translates to:
  /// **'The last hour'**
  String get theLastHour;

  /// In lib/src/widgets/moderation.dart.
  ///
  /// In en, this message translates to:
  /// **'The last 24 hours'**
  String get theLast24Hours;

  /// In lib/src/widgets/moderation.dart.
  ///
  /// In en, this message translates to:
  /// **'The last 7 days'**
  String get theLast7Days;

  /// In lib/src/widgets/nameplates.dart.
  ///
  /// In en, this message translates to:
  /// **'Glow'**
  String get glow;

  /// In lib/src/widgets/nameplates.dart.
  ///
  /// In en, this message translates to:
  /// **'Tide'**
  String get tide;

  /// In lib/src/widgets/nameplates.dart.
  ///
  /// In en, this message translates to:
  /// **'Stars'**
  String get stars;

  /// In lib/src/widgets/nameplates.dart.
  ///
  /// In en, this message translates to:
  /// **'Petals'**
  String get petals;

  /// In lib/src/widgets/nameplates.dart.
  ///
  /// In en, this message translates to:
  /// **'Northern Lights'**
  String get northernLights;

  /// In lib/src/widgets/nameplates.dart.
  ///
  /// In en, this message translates to:
  /// **'Embers'**
  String get embers;

  /// In lib/src/widgets/nameplates.dart.
  ///
  /// In en, this message translates to:
  /// **'Circuit'**
  String get circuit;

  /// In lib/src/widgets/nameplates.dart.
  ///
  /// In en, this message translates to:
  /// **'Skyline'**
  String get skyline;

  /// In lib/src/widgets/notify_menu.dart.
  ///
  /// In en, this message translates to:
  /// **'Every message'**
  String get everyMessage;

  /// In lib/src/widgets/notify_menu.dart.
  ///
  /// In en, this message translates to:
  /// **'Once until I look'**
  String get onceUntilILook;

  /// In lib/src/widgets/notify_menu.dart.
  ///
  /// In en, this message translates to:
  /// **'Automatically'**
  String get automatically;

  /// In lib/src/widgets/notify_menu.dart.
  ///
  /// In en, this message translates to:
  /// **'Each message alerts.'**
  String get eachMessageAlerts;

  /// In lib/src/widgets/notify_menu.dart.
  ///
  /// In en, this message translates to:
  /// **'The first alerts; the rest update it quietly until you\'ve read them.'**
  String get theFirstAlertsTheRestUpdate;

  /// In lib/src/widgets/notify_menu.dart.
  ///
  /// In en, this message translates to:
  /// **'Each message while it\'s quiet; once it gets busy, once until you look, now and then.'**
  String get eachMessageWhileItsQuietOnce;

  /// In lib/src/widgets/notify_menu.dart.
  ///
  /// In en, this message translates to:
  /// **'Nothing'**
  String get nothing;

  /// In lib/src/widgets/notify_menu.dart.
  ///
  /// In en, this message translates to:
  /// **'This {noun}'**
  String thisLabel(Object noun);

  /// In lib/src/widgets/server_setup.dart.
  ///
  /// In en, this message translates to:
  /// **'Images'**
  String get images;

  /// In lib/src/widgets/server_setup.dart.
  ///
  /// In en, this message translates to:
  /// **'Gaming'**
  String get gaming;

  /// In lib/src/widgets/server_setup.dart.
  ///
  /// In en, this message translates to:
  /// **'Study group'**
  String get studyGroup;

  /// In lib/src/widgets/server_setup.dart.
  ///
  /// In en, this message translates to:
  /// **'Club'**
  String get club;

  /// In lib/src/widgets/server_setup.dart.
  ///
  /// In en, this message translates to:
  /// **'Artists and creators'**
  String get artistsAndCreators;

  /// In lib/src/widgets/server_setup.dart.
  ///
  /// In en, this message translates to:
  /// **'Local community'**
  String get localCommunity;

  /// In lib/src/widgets/server_setup.dart.
  ///
  /// In en, this message translates to:
  /// **'Developers'**
  String get developers;

  /// In lib/src/widgets/status_dialog.dart.
  ///
  /// In en, this message translates to:
  /// **'Don\'t clear'**
  String get dontClear;

  /// In lib/src/widgets/status_dialog.dart.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get today;

  /// In lib/src/widgets/status_dialog.dart.
  ///
  /// In en, this message translates to:
  /// **'This week'**
  String get thisWeek;

  /// In lib/src/widgets/status_dialog.dart.
  ///
  /// In en, this message translates to:
  /// **'Until {time}'**
  String until(Object time);

  /// In lib/src/widgets/status_dialog.dart.
  ///
  /// In en, this message translates to:
  /// **'Until {weekday} {time}'**
  String until2(Object weekday, Object time);

  /// An emoji skin tone, in the emoji picker.
  ///
  /// In en, this message translates to:
  /// **'Medium-light'**
  String get mediumLight;

  /// An emoji skin tone, in the emoji picker.
  ///
  /// In en, this message translates to:
  /// **'Medium'**
  String get medium;

  /// An emoji skin tone, in the emoji picker.
  ///
  /// In en, this message translates to:
  /// **'Medium-dark'**
  String get mediumDark;

  /// How long ago, in minutes.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 minute ago} other{{count} minutes ago}}'**
  String nMinutesAgo(int count);

  /// How long ago, in hours.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 hour ago} other{{count} hours ago}}'**
  String nHoursAgo(int count);

  /// How long ago, in days.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 day ago} other{{count} days ago}}'**
  String nDaysAgo(int count);

  /// How long ago, in months.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 month ago} other{{count} months ago}}'**
  String nMonthsAgo(int count);

  /// How long ago, in years.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 year ago} other{{count} years ago}}'**
  String nYearsAgo(int count);

  /// A length of time, in weeks.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 week} other{{count} weeks}}'**
  String nWeeks(int count);

  /// A length of time, in days.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 day} other{{count} days}}'**
  String nDays(int count);

  /// A length of time, in hours.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 hour} other{{count} hours}}'**
  String nHours(int count);

  /// A count of stickers.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 sticker} other{{count} stickers}}'**
  String nStickers(int count);

  /// A count of pictures.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 picture} other{{count} pictures}}'**
  String nPictures(int count);

  /// A count of servers.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 server} other{{count} servers}}'**
  String nServers(int count);

  /// A count of rooms.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 room} other{{count} rooms}}'**
  String nRooms(int count);

  /// A count of direct messages.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 direct message} other{{count} direct messages}}'**
  String nDirectMessages(int count);

  /// A count of conversations.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 conversation} other{{count} conversations}}'**
  String nConversations(int count);

  /// A count of channels.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 channel} other{{count} channels}}'**
  String nChannels(int count);

  /// A count of DMs.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 DM} other{{count} DMs}}'**
  String nDms(int count);

  /// A count of members.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 member} other{{count} members}}'**
  String nMembers(int count);

  /// A count of comments.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 comment} other{{count} comments}}'**
  String nComments(int count);

  /// A count of messages.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 message} other{{count} messages}}'**
  String nMessages(int count);

  /// A count of votes.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 vote} other{{count} votes}}'**
  String nVotes(int count);

  /// A count of results.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 result} other{{count} results}}'**
  String nResults(int count);

  /// A count of others.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 other} other{{count} others}}'**
  String nOthers(int count);

  /// A count of ratings.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 rating} other{{count} ratings}}'**
  String nRatings(int count);

  /// A count of links.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 link} other{{count} links}}'**
  String nLinks(int count);

  /// A count of places.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 place} other{{count} places}}'**
  String nPlaces(int count);

  /// A count of roles.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 role} other{{count} roles}}'**
  String nRoles(int count);

  /// A count of listens.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 listen} other{{count} listens}}'**
  String nListens(int count);

  /// A count of unread.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 unread} other{{count} unread}}'**
  String nUnreads(int count);

  /// A count of custom emoji in a pack.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 emoji} other{{count} emoji}}'**
  String nEmoji(int count);

  /// After copying a pack: {pictures} is "1 picture", "3 pictures".
  ///
  /// In en, this message translates to:
  /// **'Added {pictures} to your emoji'**
  String addedToYourEmoji(Object pictures);

  /// A person's status: not online.
  ///
  /// In en, this message translates to:
  /// **'Offline'**
  String get offline;

  /// After "Last seen": moments ago.
  ///
  /// In en, this message translates to:
  /// **'just now'**
  String get lastSeenJustNow;

  /// Moving to another account: places offered to the new one.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Your other account on this device asked this one into 1 place: its servers, channels and direct messages.} other{Your other account on this device asked this one into {count} places: its servers, channels and direct messages.}}'**
  String askedIntoPlaces(int count);

  /// Moving accounts: what the new account was given, as in "Invited, given your level and your 3 roles".
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{your role} other{your {count} roles}}'**
  String yourRoles(int count);

  /// Moving accounts: as in "Invited, given your level and your role".
  ///
  /// In en, this message translates to:
  /// **'given your level'**
  String get givenYourLevel;

  /// Moving from Discord: the bot sends each person their link.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Sending 1 link, a second apart.} other{Sending {count} links, a second apart.}}'**
  String sendingLinks(int count);

  /// Moving from Discord: how many asked for their link.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 has their own link.} other{{count} have their own link.}}'**
  String haveTheirOwnLink(int count);

  /// Bringing a Discord server over: settings of the bot (named in {names}) still off; 'Bot' is a page in Discord's Developer Portal.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{bot} still has {names} off. Turn it on under Bot in the Developer Portal, save, then try again.} other{{bot} still has {names} off. Turn them on under Bot in the Developer Portal, save, then try again.}}'**
  String botStillHasOff(int count, Object bot, Object names);

  /// Adding an emoji pack: its pictures are reused.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 picture already on Matrix, added as it is, without uploading it again.} other{{count} pictures already on Matrix, added as they are, without uploading them again.}}'**
  String picturesAlreadyOnMatrix(int count);

  /// Asking before clearing the mentions inbox.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Clear 1 mention?} other{Clear {count} mentions?}}'**
  String clearMentionsCount(int count);

  /// Welcome back: as in "3 DMs, 2 mentions of you".
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 mentioning you} other{{count} mentions of you}}'**
  String nMentionsOfYou(int count);

  /// Catch up, with a keyboard: J and K are keys moving between conversations, E marks one done.
  ///
  /// In en, this message translates to:
  /// **'J / K to move, E when done'**
  String get catchUpKeys;

  /// Tooltip of the Catch up button.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Catch up: 1 unread conversation} other{Catch up: {count} unread conversations}}'**
  String catchUpUnread(int count);

  /// After a moderator deletes someone's recent messages.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Deleted 1 message from {name}.} other{Deleted {count} messages from {name}.}}'**
  String deletedMessagesFrom(int count, Object name);

  /// Scrobbling: songs heard but not yet sent to the service.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 listen waiting to send} other{{count} listens waiting to send}}'**
  String listensWaiting(int count);

  /// What a linked Matrix room is: a server (a space).
  ///
  /// In en, this message translates to:
  /// **'Server'**
  String get serverKind;

  /// What a linked Matrix room is: a room.
  ///
  /// In en, this message translates to:
  /// **'Room'**
  String get roomKind;

  /// A count of replies.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 reply} other{{count} replies}}'**
  String nReplies(int count);

  /// A count of people.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 person} other{{count} people}}'**
  String nPeople(int count);

  /// A poll or giveaway on a linked site: time left.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{ends in 1 hour} other{ends in {count} hours}}'**
  String endsInHours(int count);

  /// A count of ratings, written short ("12K").
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 rating} other{{n} ratings}}'**
  String nRatingsCompact(int count, Object n);

  /// A count of votes, written short ("12K").
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 vote} other{{n} votes}}'**
  String nVotesCompact(int count, Object n);

  /// Who reacted: {names} is a list of names, {others} "1 other", "3 others".
  ///
  /// In en, this message translates to:
  /// **'{names} and {others}'**
  String andOthers(Object names, Object others);

  /// HeaderPiece.pronouns: its label.
  ///
  /// In en, this message translates to:
  /// **'Pronouns'**
  String get pronouns;

  /// HeaderPiece.role: its label.
  ///
  /// In en, this message translates to:
  /// **'Role'**
  String get role;

  /// HeaderPiece.tags: its label.
  ///
  /// In en, this message translates to:
  /// **'Your tags on them'**
  String get yourTagsOnThem;

  /// HeaderPiece.time: its label.
  ///
  /// In en, this message translates to:
  /// **'Time'**
  String get time;

  /// HeaderPiece.localTime: its label.
  ///
  /// In en, this message translates to:
  /// **'Their time then'**
  String get theirTimeThen;

  /// HeaderPiece.status: its label.
  ///
  /// In en, this message translates to:
  /// **'Their status then'**
  String get theirStatusThen;

  /// HeaderPiece.playing: its label.
  ///
  /// In en, this message translates to:
  /// **'What they were playing then'**
  String get whatTheyWerePlayingThen;

  /// StampStyle.day: its label.
  ///
  /// In en, this message translates to:
  /// **'With the day when it isn\'t today'**
  String get withTheDayWhenItIsnt;

  /// StampStyle.date: its label.
  ///
  /// In en, this message translates to:
  /// **'Always with the date'**
  String get alwaysWithTheDate;

  /// StampStyle.time: its label.
  ///
  /// In en, this message translates to:
  /// **'Just the time'**
  String get justTheTime;

  /// StampStyle.relative: its label.
  ///
  /// In en, this message translates to:
  /// **'How long ago'**
  String get howLongAgo;

  /// ClockStyle.system: its label.
  ///
  /// In en, this message translates to:
  /// **'Your system\'s'**
  String get yourSystems;

  /// ClockStyle.h12: its label.
  ///
  /// In en, this message translates to:
  /// **'12-hour'**
  String get h12Hour;

  /// ClockStyle.h24: its label.
  ///
  /// In en, this message translates to:
  /// **'24-hour'**
  String get h24Hour;

  /// Flair.nameColors: its label.
  ///
  /// In en, this message translates to:
  /// **'Name colours'**
  String get nameColours;

  /// Flair.nameColors: its detail.
  ///
  /// In en, this message translates to:
  /// **'The colour they picked for their name. A role\'s colour still shows.'**
  String get theColourTheyPickedForTheir;

  /// Flair.decorations: its label.
  ///
  /// In en, this message translates to:
  /// **'Avatar decorations'**
  String get avatarDecorations;

  /// Flair.decorations: its detail.
  ///
  /// In en, this message translates to:
  /// **'The frames and sparkles around their pictures.'**
  String get theFramesAndSparklesAroundTheir;

  /// Flair.nameplates: its label.
  ///
  /// In en, this message translates to:
  /// **'Nameplates'**
  String get nameplates;

  /// Flair.nameplates: its detail.
  ///
  /// In en, this message translates to:
  /// **'The backdrop behind their name in the member list.'**
  String get theBackdropBehindTheirNameIn;

  /// Flair.serverTags: its label.
  ///
  /// In en, this message translates to:
  /// **'Server tags'**
  String get serverTags;

  /// Flair.serverTags: its detail.
  ///
  /// In en, this message translates to:
  /// **'The tag of a server they wear beside their name.'**
  String get theTagOfAServerThey;

  /// Flair.effects: its label.
  ///
  /// In en, this message translates to:
  /// **'Profile effects'**
  String get profileEffects;

  /// Flair.effects: its detail.
  ///
  /// In en, this message translates to:
  /// **'What plays over their profile card when you open it.'**
  String get whatPlaysOverTheirProfileCard;

  /// Delivery.whileOpen: its label.
  ///
  /// In en, this message translates to:
  /// **'Only while Miscord is open'**
  String get onlyWhileMiscordIsOpen;

  /// Delivery.whileOpen: its detail.
  ///
  /// In en, this message translates to:
  /// **'No background activity at all.'**
  String get noBackgroundActivityAtAll;

  /// Delivery.every15Minutes: its label.
  ///
  /// In en, this message translates to:
  /// **'Check every 15 minutes'**
  String get checkEvery15Minutes;

  /// Delivery.every15Minutes: its detail.
  ///
  /// In en, this message translates to:
  /// **'Light on battery. Android may wait longer while the phone is idle.'**
  String get lightOnBatteryAndroidMayWait;

  /// On Sailfish OS, the detail under each 'Check every …' choice of what happens while Miscord is closed.
  ///
  /// In en, this message translates to:
  /// **'Closing Miscord leaves it running out of sight, waking the phone briefly to check.'**
  String get sailfishKeepsCheckingDetail;

  /// Delivery.hourly: its label.
  ///
  /// In en, this message translates to:
  /// **'Check every hour'**
  String get checkEveryHour;

  /// Delivery.hourly: its detail.
  ///
  /// In en, this message translates to:
  /// **'Lighter still.'**
  String get lighterStill;

  /// Delivery.fewTimesADay: its label.
  ///
  /// In en, this message translates to:
  /// **'Check a few times a day'**
  String get checkAFewTimesADay;

  /// Delivery.fewTimesADay: its detail.
  ///
  /// In en, this message translates to:
  /// **'About every 6 hours.'**
  String get aboutEvery6Hours;

  /// Delivery.unifiedPush: its label.
  ///
  /// In en, this message translates to:
  /// **'Instantly, with UnifiedPush'**
  String get instantlyWithUnifiedpush;

  /// Delivery.unifiedPush: its detail.
  ///
  /// In en, this message translates to:
  /// **'Through a distributor app such as ntfy. The push carries no message text; Miscord fetches and decrypts it on the phone.'**
  String get throughADistributorAppSuchAs;

  /// NotificationContent.all: its label.
  ///
  /// In en, this message translates to:
  /// **'Who, where and what they said'**
  String get whoWhereAndWhatTheySaid;

  /// NotificationContent.all: its example.
  ///
  /// In en, this message translates to:
  /// **'Kai (#general, Nerd Haven): \"See you at eight?\"'**
  String get kaiGeneralNerdHavenSeeYou;

  /// NotificationContent.sender: its label.
  ///
  /// In en, this message translates to:
  /// **'Who and where, not what'**
  String get whoAndWhereNotWhat;

  /// NotificationContent.sender: its example.
  ///
  /// In en, this message translates to:
  /// **'Kai (#general, Nerd Haven): New message'**
  String get kaiGeneralNerdHavenNewMessage;

  /// NotificationContent.nothing: its label.
  ///
  /// In en, this message translates to:
  /// **'Only that there\'s something new'**
  String get onlyThatTheresSomethingNew;

  /// NotificationContent.nothing: its example.
  ///
  /// In en, this message translates to:
  /// **'Miscord: New message'**
  String get miscordNewMessage;

  /// ChatFont.inter: its label.
  ///
  /// In en, this message translates to:
  /// **'Inter'**
  String get inter;

  /// ChatFont.serif: its label.
  ///
  /// In en, this message translates to:
  /// **'Serif'**
  String get serif;

  /// ChatFont.mono: its label.
  ///
  /// In en, this message translates to:
  /// **'Monospace'**
  String get monospace;

  /// AuditFilter.all: its label.
  ///
  /// In en, this message translates to:
  /// **'Everything'**
  String get everything;

  /// AuditFilter.members: its label.
  ///
  /// In en, this message translates to:
  /// **'Kicks, bans and timeouts'**
  String get kicksBansAndTimeouts;

  /// AuditFilter.messages: its label.
  ///
  /// In en, this message translates to:
  /// **'Messages and pins'**
  String get messagesAndPins;

  /// AuditFilter.roles: its label.
  ///
  /// In en, this message translates to:
  /// **'Roles and permissions'**
  String get rolesAndPermissions;

  /// AuditFilter.settings: its label.
  ///
  /// In en, this message translates to:
  /// **'Channels and settings'**
  String get channelsAndSettings;

  /// ReactionNotify.direct: its label.
  ///
  /// In en, this message translates to:
  /// **'In direct messages'**
  String get inDirectMessages;

  /// A colour picker: no accent colour.
  ///
  /// In en, this message translates to:
  /// **'No accent'**
  String get noAccent;

  /// A colour picker: no profile theme.
  ///
  /// In en, this message translates to:
  /// **'No theme'**
  String get noTheme;

  /// Asking for the password before signing sessions out.
  ///
  /// In en, this message translates to:
  /// **'Enter your account password to sign out.'**
  String get enterYourAccountPasswordToSign;

  /// A button: copy an emoji pack into your own.
  ///
  /// In en, this message translates to:
  /// **'Add to my emoji'**
  String get addToMyEmoji;

  /// Under the reason for a kick or ban: who sees it.
  ///
  /// In en, this message translates to:
  /// **'They and the room see it'**
  String get theyAndTheRoomSeeIt;

  /// One of the ways someone who joined is greeted in a channel; {name} is theirs. Any friendly line will do.
  ///
  /// In en, this message translates to:
  /// **'{name} joined the server.'**
  String welcome1(Object name);

  /// One of the ways someone who joined is greeted in a channel; {name} is theirs. Any friendly line will do.
  ///
  /// In en, this message translates to:
  /// **'Welcome, {name}. Say hi!'**
  String welcome2(Object name);

  /// One of the ways someone who joined is greeted in a channel; {name} is theirs. Any friendly line will do.
  ///
  /// In en, this message translates to:
  /// **'{name} just showed up.'**
  String welcome3(Object name);

  /// One of the ways someone who joined is greeted in a channel; {name} is theirs. Any friendly line will do.
  ///
  /// In en, this message translates to:
  /// **'{name} hopped in.'**
  String welcome4(Object name);

  /// One of the ways someone who joined is greeted in a channel; {name} is theirs. Any friendly line will do.
  ///
  /// In en, this message translates to:
  /// **'Everyone, welcome {name}!'**
  String welcome5(Object name);

  /// One of the ways someone who joined is greeted in a channel; {name} is theirs. Any friendly line will do.
  ///
  /// In en, this message translates to:
  /// **'{name} is here.'**
  String welcome6(Object name);

  /// One of the ways someone who joined is greeted in a channel; {name} is theirs. Any friendly line will do.
  ///
  /// In en, this message translates to:
  /// **'Good to see you, {name}.'**
  String welcome7(Object name);

  /// One of the ways someone who joined is greeted in a channel; {name} is theirs. Any friendly line will do.
  ///
  /// In en, this message translates to:
  /// **'{name} just landed.'**
  String welcome8(Object name);

  /// An invite your invite settings held back; {inviter} is who sent it, or "them".
  ///
  /// In en, this message translates to:
  /// **'Held back: your invite settings don\'t let {inviter} invite you, but your homeserver passed it on. Their picture stays hidden until you accept, and nothing happens unless you do.'**
  String inviteHeldBack(Object inviter);

  /// An invite from someone you share nothing with; {inviter} is who sent it, or "them".
  ///
  /// In en, this message translates to:
  /// **'A message request: you don\'t share a server or a room with {inviter}. Their picture stays hidden until you accept, and nothing happens unless you do.'**
  String messageRequestNote(Object inviter);

  /// Who, when their name isn't known: as in "you don't share a server with them".
  ///
  /// In en, this message translates to:
  /// **'them'**
  String get themPerson;

  /// A session not used in a long while.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Inactive for 1 month} other{Inactive for {count} months}}'**
  String inactiveForMonths(int count);

  /// An emoji pack: yours, rather than a room's.
  ///
  /// In en, this message translates to:
  /// **'Your own'**
  String get yourOwnPack;

  /// After a count of messages in an export: only the newer ones were kept.
  ///
  /// In en, this message translates to:
  /// **', the later ones'**
  String get theLaterOnes;

  /// Settings → message header, on a phone.
  ///
  /// In en, this message translates to:
  /// **'Drag a piece by its handle to move it; switch it off to leave it out. Your phones share this; computers keep their own.'**
  String get headerOrderHelpPhone;

  /// Settings → message header, on a computer.
  ///
  /// In en, this message translates to:
  /// **'Drag a piece by its handle to move it; switch it off to leave it out. Your computers share this; phones keep their own.'**
  String get headerOrderHelpComputer;

  /// Settings: the app lock, where the device has a fingerprint or face reader.
  ///
  /// In en, this message translates to:
  /// **'A PIN, fingerprint or face to open Miscord after time away. While it\'s locked, notifications only say there\'s something new. Kept on this device.'**
  String get appLockHelpBiometric;

  /// Settings: the app lock.
  ///
  /// In en, this message translates to:
  /// **'A PIN to open Miscord after time away. While it\'s locked, notifications only say there\'s something new. Kept on this device.'**
  String get appLockHelp;

  /// A server's settings: {bots} is a list of bot names.
  ///
  /// In en, this message translates to:
  /// **'Add your homeserver\'s bots to channels: {bots}'**
  String addHomeserverBots(Object bots);

  /// A notification setting: whatever your default is.
  ///
  /// In en, this message translates to:
  /// **'As your default'**
  String get asYourDefault;

  /// A channel's menu: how often it notifies; {setting} is a choice in lowercase, as "as your default", "every message".
  ///
  /// In en, this message translates to:
  /// **'How often: {setting}'**
  String howOftenSetting(Object setting);

  /// A command in the message box: what it puts at the end of the message.
  ///
  /// In en, this message translates to:
  /// **'Adds {text}'**
  String addsText(Object text);

  /// Moving from Discord: /miscord is a command typed in Discord, kept as it is.
  ///
  /// In en, this message translates to:
  /// **'Posts in Discord that the server is moving. Each person types /⁠miscord there to get their own link, which only they see.'**
  String get discordMovePosts;

  /// Moving from Discord: /miscord is a command typed in Discord, kept as it is.
  ///
  /// In en, this message translates to:
  /// **'Discord can\'t reach your server for /⁠miscord (it has to be reachable from the internet), so the post says links come by DM.'**
  String get discordMoveDms;

  /// AutoMod: what happens to a message that breaks a rule.
  ///
  /// In en, this message translates to:
  /// **'Warn them'**
  String get warnThem;

  /// AutoMod: patterns to block, one on each line; {example} is a regular expression.
  ///
  /// In en, this message translates to:
  /// **'One a line: {example}'**
  String oneALinePattern(Object example);

  /// Invite settings: a rule for all servers ("*").
  ///
  /// In en, this message translates to:
  /// **'Every server'**
  String get everyServer;

  /// Settings → link previews: getting a key from Reddit; the address is kept as it is.
  ///
  /// In en, this message translates to:
  /// **'Make an \"installed app\" at reddit.com/prefs/apps (any redirect address will do) and paste the ID shown under its name. Installed apps have no secret. Reddit may ask you to apply for API access first.'**
  String get redditKeyHelp;

  /// Settings → link previews: getting a key from Imgur; the address is kept as it is.
  ///
  /// In en, this message translates to:
  /// **'Register an application at api.imgur.com/oauth2/addclient (\"without a callback URL\" is fine) and paste its Client ID. The client secret isn\'t needed.'**
  String get imgurKeyHelp;

  /// Secure backup: the recovery key just made.
  ///
  /// In en, this message translates to:
  /// **'Keep it somewhere safe, like a password manager. With it you can read your encrypted messages on a new device. Miscord can\'t show it again.'**
  String get keepRecoveryKey;

  /// Secure backup: the recovery key just made, with a passphrase set too.
  ///
  /// In en, this message translates to:
  /// **'Keep it somewhere safe, like a password manager. With it, or your passphrase, you can read your encrypted messages on a new device. Miscord can\'t show it again.'**
  String get keepRecoveryKeyOrPassphrase;

  /// A call button.
  ///
  /// In en, this message translates to:
  /// **'Stop sharing your screen'**
  String get stopSharingYourScreen;

  /// A link of a kind Miscord refuses to open.
  ///
  /// In en, this message translates to:
  /// **'Miscord doesn\'t open links like this.'**
  String get linksLikeThisBlocked;

  /// A link Miscord refuses to open; {scheme} is its kind, like "javascript".
  ///
  /// In en, this message translates to:
  /// **'Miscord doesn\'t open {scheme}: links.'**
  String schemeLinksBlocked(Object scheme);

  /// Asked for the microphone and refused.
  ///
  /// In en, this message translates to:
  /// **'Miscord needs the microphone to record a voice message.'**
  String get needsMicForVoice;

  /// An emoji shortcode with characters it can't have.
  ///
  /// In en, this message translates to:
  /// **'Letters, numbers, _, - and + only'**
  String get shortcodeChars;

  /// Picking when a message is sent: the dialog's title.
  ///
  /// In en, this message translates to:
  /// **'Send later'**
  String get sendLaterTitle;

  /// An error from Miscord's core, shown as a sentence on its own or after "Couldn't …:".
  ///
  /// In en, this message translates to:
  /// **'That isn\'t a Miscord export.'**
  String get coreThatIsntAMiscordExport;

  /// An error from Miscord's core, shown as a sentence on its own or after "Couldn't …:".
  ///
  /// In en, this message translates to:
  /// **'That passphrase doesn\'t open this export.'**
  String get coreThatPassphraseDoesntOpenThisExport;

  /// An error from Miscord's core, shown as a sentence on its own or after "Couldn't …:".
  ///
  /// In en, this message translates to:
  /// **'That poll\'s counter isn\'t a safe address.'**
  String get coreThatPollsCounterIsntASafe;

  /// An error from Miscord's core, shown as a sentence on its own or after "Couldn't …:".
  ///
  /// In en, this message translates to:
  /// **'Linking devices needs an account signed in through its server\'s page.'**
  String get coreLinkingDevicesNeedsAnAccountSigned;

  /// An error from Miscord's core, shown as a sentence on its own or after "Couldn't …:".
  ///
  /// In en, this message translates to:
  /// **'A pattern can be 500 characters at most.'**
  String get coreAPatternCanBe500Characters;

  /// An error from Miscord's core, shown as a sentence on its own or after "Couldn't …:".
  ///
  /// In en, this message translates to:
  /// **'Write the rules newcomers agree to.'**
  String get coreWriteTheRulesNewcomersAgreeTo;

  /// An error from Miscord's core, shown as a sentence on its own or after "Couldn't …:".
  ///
  /// In en, this message translates to:
  /// **'That level.'**
  String get coreThatLevel;

  /// An error from Miscord's core, shown as a sentence on its own or after "Couldn't …:".
  ///
  /// In en, this message translates to:
  /// **'Your server doesn\'t make calendar feeds.'**
  String get coreYourServerDoesntMakeCalendarFeeds;

  /// An error from Miscord's core, shown as a sentence on its own or after "Couldn't …:".
  ///
  /// In en, this message translates to:
  /// **'Your server can\'t make call links.'**
  String get coreYourServerCantMakeCallLinks;

  /// An error from Miscord's core, shown as a sentence on its own or after "Couldn't …:".
  ///
  /// In en, this message translates to:
  /// **'Your server can\'t bring Discord servers over.'**
  String get coreYourServerCantBringDiscordServers;

  /// An error from Miscord's core, shown as a sentence on its own or after "Couldn't …:".
  ///
  /// In en, this message translates to:
  /// **'That isn\'t a room\'s link.'**
  String get coreThatIsntARoomsLink;

  /// An error from Miscord's core, shown as a sentence on its own or after "Couldn't …:".
  ///
  /// In en, this message translates to:
  /// **'That room keeps its packs to the people in it: join it to see them.'**
  String get coreThatRoomKeepsItsPacksTo;

  /// An error from Miscord's core, shown as a sentence on its own or after "Couldn't …:".
  ///
  /// In en, this message translates to:
  /// **'Only messages can be forwarded.'**
  String get coreOnlyMessagesCanBeForwarded;

  /// An error from Miscord's core, shown as a sentence on its own or after "Couldn't …:".
  ///
  /// In en, this message translates to:
  /// **'That message is empty.'**
  String get coreThatMessageIsEmpty;

  /// An error from Miscord's core, shown as a sentence on its own or after "Couldn't …:".
  ///
  /// In en, this message translates to:
  /// **'Their device is gone.'**
  String get coreTheirDeviceIsGone;

  /// An error from Miscord's core, shown as a sentence on its own or after "Couldn't …:".
  ///
  /// In en, this message translates to:
  /// **'None of their devices could be reached.'**
  String get coreNoneOfTheirDevicesCouldBe;

  /// An error from Miscord's core, shown as a sentence on its own or after "Couldn't …:".
  ///
  /// In en, this message translates to:
  /// **'You may not invite anyone into it.'**
  String get coreYouMayNotInviteAnyoneInto;

  /// An error from Miscord's core, shown as a sentence on its own or after "Couldn't …:".
  ///
  /// In en, this message translates to:
  /// **'They have no identity to acknowledge.'**
  String get coreTheyHaveNoIdentityToAcknowledge;

  /// An error from Miscord's core, shown as a sentence on its own or after "Couldn't …:".
  ///
  /// In en, this message translates to:
  /// **'Pick a time still to come for it to end.'**
  String get corePickATimeStillToCome;

  /// An error from Miscord's core, shown as a sentence on its own or after "Couldn't …:".
  ///
  /// In en, this message translates to:
  /// **'It\'s already yours.'**
  String get coreItsAlreadyYours;

  /// An error from Miscord's core, shown as a sentence on its own or after "Couldn't …:".
  ///
  /// In en, this message translates to:
  /// **'Only the server\'s owners can hand it on.'**
  String get coreOnlyTheServersOwnersCanHand;

  /// An error from Miscord's core, shown as a sentence on its own or after "Couldn't …:".
  ///
  /// In en, this message translates to:
  /// **'A poll needs a question.'**
  String get coreAPollNeedsAQuestion;

  /// An error from Miscord's core, shown as a sentence on its own or after "Couldn't …:".
  ///
  /// In en, this message translates to:
  /// **'That message has already been sent or cancelled.'**
  String get coreThatMessageHasAlreadyBeenSent;

  /// An error from Miscord's core, shown as a sentence on its own or after "Couldn't …:".
  ///
  /// In en, this message translates to:
  /// **'This message can\'t be read on this device, so it can only be sent now or cancelled.'**
  String get coreThisMessageCantBeReadOn;

  /// An error from Miscord's core, shown as a sentence on its own or after "Couldn't …:".
  ///
  /// In en, this message translates to:
  /// **'Paste the token from your ListenBrainz settings.'**
  String get corePasteTheTokenFromYourListenbrainz;

  /// An error from Miscord's core, shown as a sentence on its own or after "Couldn't …:".
  ///
  /// In en, this message translates to:
  /// **'Start connecting Last.fm again.'**
  String get coreStartConnectingLastFmAgain;

  /// An error from Miscord's core, shown as a sentence on its own or after "Couldn't …:".
  ///
  /// In en, this message translates to:
  /// **'That token isn\'t one the server knows.'**
  String get coreThatTokenIsntOneTheServer;

  /// An error from Miscord's core, shown as a sentence on its own or after "Couldn't …:".
  ///
  /// In en, this message translates to:
  /// **'An event needs a name.'**
  String get coreAnEventNeedsAName;

  /// An error from Miscord's core, shown as a sentence on its own or after "Couldn't …:".
  ///
  /// In en, this message translates to:
  /// **'That event is gone.'**
  String get coreThatEventIsGone;

  /// An error from Miscord's core, shown as a sentence on its own or after "Couldn't …:".
  ///
  /// In en, this message translates to:
  /// **'That event doesn\'t repeat.'**
  String get coreThatEventDoesntRepeat;

  /// An error from Miscord's core, shown as a sentence on its own or after "Couldn't …:".
  ///
  /// In en, this message translates to:
  /// **'A tag has two #rrggbb colours, or none.'**
  String get coreATagHasTwoRrggbbColours;

  /// An error from Miscord's core, shown as a sentence on its own or after "Couldn't …:".
  ///
  /// In en, this message translates to:
  /// **'A server can\'t be muted for everyone.'**
  String get coreAServerCantBeMutedFor;

  /// An error from Miscord's core, shown as a sentence on its own or after "Couldn't …:".
  ///
  /// In en, this message translates to:
  /// **'An address is up to 64 letters, digits, dots, dashes and underscores.'**
  String get coreAnAddressIsUpTo64;

  /// An error from Miscord's core, shown as a sentence on its own or after "Couldn't …:".
  ///
  /// In en, this message translates to:
  /// **'Settings are a JSON object.'**
  String get coreSettingsAreAJsonObject;

  /// An error from Miscord's core, shown as a sentence on its own or after "Couldn't …:".
  ///
  /// In en, this message translates to:
  /// **'This server has no rules to agree to.'**
  String get coreThisServerHasNoRulesTo;

  /// An error from Miscord's core, shown as a sentence on its own or after "Couldn't …:".
  ///
  /// In en, this message translates to:
  /// **'You can\'t time out someone you don\'t outrank.'**
  String get coreYouCantTimeOutSomeoneYou;

  /// An error from Miscord's core, shown as a sentence on its own or after "Couldn't …:".
  ///
  /// In en, this message translates to:
  /// **'A role needs a name.'**
  String get coreARoleNeedsAName;

  /// An error from Miscord's core, shown as a sentence on its own or after "Couldn't …:".
  ///
  /// In en, this message translates to:
  /// **'Only the server\'s owners can delete it.'**
  String get coreOnlyTheServersOwnersCanDelete;

  /// An error from Miscord's core, shown as a sentence on its own or after "Couldn't …:".
  ///
  /// In en, this message translates to:
  /// **'That server isn\'t in the list.'**
  String get coreThatServerIsntInTheList;

  /// An error from Miscord's core, shown as a sentence on its own or after "Couldn't …:".
  ///
  /// In en, this message translates to:
  /// **'That server has no tag.'**
  String get coreThatServerHasNoTag;

  /// An error from Miscord's core, shown as a sentence on its own or after "Couldn't …:".
  ///
  /// In en, this message translates to:
  /// **'Only friends can join each other\'s games.'**
  String get coreOnlyFriendsCanJoinEachOthers;

  /// An error from Miscord's core, shown as a sentence on its own or after "Couldn't …:".
  ///
  /// In en, this message translates to:
  /// **'They can\'t be joined right now.'**
  String get coreTheyCantBeJoinedRightNow;

  /// An error from Miscord's core, shown as a sentence on its own or after "Couldn't …:".
  ///
  /// In en, this message translates to:
  /// **'Their Miscord didn\'t answer.'**
  String get coreTheirMiscordDidntAnswer;

  /// An error from Miscord's core, shown as a sentence on its own or after "Couldn't …:".
  ///
  /// In en, this message translates to:
  /// **'That\'s this account.'**
  String get coreThatsThisAccount;

  /// An error from Miscord's core, shown as a sentence on its own or after "Couldn't …:".
  ///
  /// In en, this message translates to:
  /// **'You\'re always with yourself.'**
  String get coreYoureAlwaysWithYourself;

  /// An error from Miscord's core, shown as a sentence on its own or after "Couldn't …:".
  ///
  /// In en, this message translates to:
  /// **'You can\'t block yourself.'**
  String get coreYouCantBlockYourself;

  /// An error from Miscord's core, shown as a sentence on its own or after "Couldn't …:".
  ///
  /// In en, this message translates to:
  /// **'Pick anyone, nobody, or the people and servers allowed.'**
  String get corePickAnyoneNobodyOrThePeople;

  /// An error from Miscord's core, shown as a sentence on its own or after "Couldn't …:".
  ///
  /// In en, this message translates to:
  /// **'Nobody asked to come in.'**
  String get coreNobodyAskedToComeIn;

  /// An error from Miscord's core, shown as a sentence on its own or after "Couldn't …:".
  ///
  /// In en, this message translates to:
  /// **'Your server can\'t count anonymous votes.'**
  String get coreYourServerCantCountAnonymousVotes;

  /// An error from Miscord's core, shown as a sentence on its own or after "Couldn't …:".
  ///
  /// In en, this message translates to:
  /// **'That poll hasn\'t been sent yet.'**
  String get coreThatPollHasntBeenSentYet;

  /// An error from Miscord's core, shown as a sentence on its own or after "Couldn't …:".
  ///
  /// In en, this message translates to:
  /// **'It wasn\'t upgraded.'**
  String get coreItWasntUpgraded;

  /// An error from Miscord's core, shown as a sentence on its own or after "Couldn't …:".
  ///
  /// In en, this message translates to:
  /// **'You can\'t upgrade it.'**
  String get coreYouCantUpgradeIt;

  /// An error from Miscord's core, shown as a sentence on its own or after "Couldn't …:".
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t encrypt.'**
  String get coreCouldntEncrypt;

  /// An error from Miscord's core, shown as a sentence on its own or after "Couldn't …:".
  ///
  /// In en, this message translates to:
  /// **'Too short: hold to record.'**
  String get coreTooShortHoldToRecord;

  /// A panel: changes to a room's settings, name and the like, kept out of the conversation.
  ///
  /// In en, this message translates to:
  /// **'Room activity'**
  String get roomActivity;

  /// The room activity panel with nothing in it.
  ///
  /// In en, this message translates to:
  /// **'Nothing has changed here yet.'**
  String get noRoomActivity;

  /// A button at the end of the room activity panel.
  ///
  /// In en, this message translates to:
  /// **'Load earlier activity'**
  String get loadEarlierActivity;

  /// A room that has no name: as in "linked a channel".
  ///
  /// In en, this message translates to:
  /// **'a channel'**
  String get aChannel;

  /// Shown on the start after something broke.
  ///
  /// In en, this message translates to:
  /// **'Miscord ran into a problem last time. You can look at what happened, and send it if you like.'**
  String get miscordRanIntoAProblem;

  /// A button: look at a problem report.
  ///
  /// In en, this message translates to:
  /// **'Review'**
  String get review;

  /// A problem report that failed to send.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t send it. Try again, or post it as a GitHub issue.'**
  String get reportNotSent;

  /// After a problem report was sent.
  ///
  /// In en, this message translates to:
  /// **'Sent. Thank you!'**
  String get reportSentThankYou;

  /// A dialog: what went wrong, to send.
  ///
  /// In en, this message translates to:
  /// **'Problem report'**
  String get problemReport;

  /// Above a problem report, which can be edited.
  ///
  /// In en, this message translates to:
  /// **'This is everything that would be sent. Names, message text, room and user IDs, servers and addresses were taken out already; take out anything else you\'d rather not send.'**
  String get problemReportHelp;

  /// A button: post the problem report on GitHub.
  ///
  /// In en, this message translates to:
  /// **'As a GitHub issue'**
  String get asAGithubIssue;

  /// A button: send the problem report.
  ///
  /// In en, this message translates to:
  /// **'Send to Miscord'**
  String get sendToMiscord;

  /// A dialog's title, from Troubleshooting: the log, to look over and send.
  ///
  /// In en, this message translates to:
  /// **'Send the log to Miscord'**
  String get sendTheLogToMiscord;

  /// A field above the log being sent: the person's own words about the problem.
  ///
  /// In en, this message translates to:
  /// **'What went wrong? (if you like)'**
  String get whatWentWrongOptional;

  /// The log, sent from Troubleshooting, didn't go.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t send it. Try again, or send it in a message.'**
  String get logNotSent;

  /// A message didn't send: only verified sessions get messages, and this session isn't verified.
  ///
  /// In en, this message translates to:
  /// **'Verify this session to send: messages go only between verified sessions, and this one isn\'t yet.'**
  String get coreSendUnverified;

  /// A message didn't send: the account has never set up verification (cross-signing).
  ///
  /// In en, this message translates to:
  /// **'Set up verification for your account to send: messages go only between verified sessions.'**
  String get coreSendNoCrossSigning;

  /// A message didn't send: someone verified has a new identity that hasn't been acknowledged.
  ///
  /// In en, this message translates to:
  /// **'Someone you verified has a new identity: acknowledge it above the message box, then send again.'**
  String get coreSendVerifiedChanged;

  /// Settings → About: a heading.
  ///
  /// In en, this message translates to:
  /// **'Problem reports'**
  String get problemReports;

  /// Settings → About: under Problem reports.
  ///
  /// In en, this message translates to:
  /// **'When Miscord breaks, what went wrong is kept on this device, without names, messages or addresses. Nothing is sent unless you send it.'**
  String get problemReportsHelp;

  /// Settings → About: no problem reports kept.
  ///
  /// In en, this message translates to:
  /// **'Nothing\'s gone wrong lately.'**
  String get nothingKept;

  /// A setting: problem reports are sent without asking.
  ///
  /// In en, this message translates to:
  /// **'Send them by themselves'**
  String get sendThemByThemselves;

  /// Under the setting to send problem reports without asking.
  ///
  /// In en, this message translates to:
  /// **'Without asking each time. Off unless you turn it on.'**
  String get sendThemByThemselvesHelp;

  /// A verification that ended without verifying, on its pill
  ///
  /// In en, this message translates to:
  /// **'Stopped'**
  String get verificationStopped;

  /// Someone being verified, when their name is unknown
  ///
  /// In en, this message translates to:
  /// **'they'**
  String get they;

  /// Another session of the same account, when its name is unknown
  ///
  /// In en, this message translates to:
  /// **'your other session'**
  String get yourOtherSession;

  /// A verification that was cancelled
  ///
  /// In en, this message translates to:
  /// **'Verification stopped: cancelled'**
  String get verificationStoppedCancelled;

  /// A verification that ended, and the reason given (in English, from Matrix)
  ///
  /// In en, this message translates to:
  /// **'Verification stopped: {reason}'**
  String verificationStoppedBecause(Object reason);

  /// On a verification request in a chat
  ///
  /// In en, this message translates to:
  /// **'{name} wants to verify you'**
  String nameWantsToVerifyYou(Object name);

  /// On a verification request between two other people in a chat
  ///
  /// In en, this message translates to:
  /// **'{asker} asked {asked} to verify'**
  String nameAskedNameToVerify(Object asker, Object asked);

  /// A notification with its details hidden: someone knocked on a server or room you can let them into
  ///
  /// In en, this message translates to:
  /// **'Someone asks to join'**
  String get someoneAsksToJoin;

  /// A notification: someone knocked on a server or room you can let them into
  ///
  /// In en, this message translates to:
  /// **'{name} asks to join'**
  String nameAsksToJoin(Object name);

  /// A notification for an invite
  ///
  /// In en, this message translates to:
  /// **'{name} invited you to join'**
  String nameInvitedYouToJoin(Object name);

  /// On a server's channel list, for those who can let them in
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{count} person is asking to join} other{{count} people are asking to join}}'**
  String peopleAskingToJoin(int count);

  /// The call bar while joining a call.
  ///
  /// In en, this message translates to:
  /// **'Connecting…'**
  String get connecting;

  /// The call bar once the call has ended.
  ///
  /// In en, this message translates to:
  /// **'Disconnected'**
  String get disconnected;

  /// The call bar after trying for minutes to get back into a call whose connection dropped.
  ///
  /// In en, this message translates to:
  /// **'Lost the connection to the call'**
  String get lostTheConnectionToTheCall;

  /// Settings → Voice & Video: heading for how voice channels are joined.
  ///
  /// In en, this message translates to:
  /// **'Joining'**
  String get joining;

  /// Settings → Voice & Video: switch.
  ///
  /// In en, this message translates to:
  /// **'Join when I open a voice channel'**
  String get joinWhenIOpenAVoiceChannel;

  /// Settings → Voice & Video: subtitle of the join-on-open switch.
  ///
  /// In en, this message translates to:
  /// **'Otherwise opening one shows its chat and who\'s in it, and its Join button connects.'**
  String get otherwiseItsJoinButtonDoes;

  /// In lib/src/timeline/code_cards.dart. The kind of a card for a link to a GitHub/GitLab/Codeberg repository.
  ///
  /// In en, this message translates to:
  /// **'Repository'**
  String get repository;

  /// In lib/src/timeline/code_cards.dart. The kind of a card for a link to a software release.
  ///
  /// In en, this message translates to:
  /// **'Release'**
  String get codeRelease;

  /// In lib/src/timeline/code_cards.dart. A repository that is read-only now.
  ///
  /// In en, this message translates to:
  /// **'Archived'**
  String get archived;

  /// In lib/src/timeline/code_cards.dart. A release marked as not yet stable.
  ///
  /// In en, this message translates to:
  /// **'Pre-release'**
  String get preRelease;

  /// A message held to send later is going out at this moment, so it cannot be cancelled or sent again.
  ///
  /// In en, this message translates to:
  /// **'That message is being sent now.'**
  String get coreThatMessageIsBeingSentNow;

  /// In lib/src/widgets/linked_room_dialog.dart. On a disabled button: we already asked to join this server or room, and its admins have not answered yet.
  ///
  /// In en, this message translates to:
  /// **'Asked, waiting for an answer'**
  String get askedWaitingForAnAnswer;

  /// In lib/src/screens/discover_screen.dart. On a disabled button: we already asked to join this server.
  ///
  /// In en, this message translates to:
  /// **'Asked'**
  String get askedShort;

  /// In lib/src/widgets/call_link_dialog.dart. Button: make one more call link beside those still going.
  ///
  /// In en, this message translates to:
  /// **'Make another'**
  String get makeAnother;

  /// In lib/src/widgets/call_link_dialog.dart. Button beside one call link: stop it working.
  ///
  /// In en, this message translates to:
  /// **'End'**
  String get endIt;

  /// In lib/src/widgets/voice_widgets.dart. Tooltip on the camera button in a DM header.
  ///
  /// In en, this message translates to:
  /// **'Start a video call'**
  String get startAVideoCall;

  /// In lib/src/widgets/voice_widgets.dart. Tooltip on the camera button in a DM header while a call is going.
  ///
  /// In en, this message translates to:
  /// **'Join with video'**
  String get joinWithVideo;

  /// In lib/src/widgets/voice_widgets.dart.
  ///
  /// In en, this message translates to:
  /// **'Incoming video call…'**
  String get incomingVideoCall;

  /// In lib/src/widgets/voice_widgets.dart.
  ///
  /// In en, this message translates to:
  /// **'Incoming video call in {where}…'**
  String incomingVideoCallIn(Object where);

  /// In lib/src/widgets/voice_widgets.dart. Answer a call with your camera on.
  ///
  /// In en, this message translates to:
  /// **'Accept with video'**
  String get acceptWithVideo;

  /// In lib/src/widgets/voice_widgets.dart. Answer a video call with your camera off.
  ///
  /// In en, this message translates to:
  /// **'Accept without video'**
  String get acceptWithoutVideo;

  /// In lib/src/notifications.dart.
  ///
  /// In en, this message translates to:
  /// **'Incoming video call'**
  String get incomingVideoCall2;

  /// In lib/src/notifications.dart.
  ///
  /// In en, this message translates to:
  /// **'Incoming video call in {place}'**
  String incomingVideoCallIn2(Object place);

  /// Tab in the share-your-screen picker listing whole screens
  ///
  /// In en, this message translates to:
  /// **'Screens'**
  String get shareScreens;

  /// Tab in the share-your-screen picker listing app windows
  ///
  /// In en, this message translates to:
  /// **'Windows'**
  String get shareWindows;

  /// A screen in the share picker, when it has no name
  ///
  /// In en, this message translates to:
  /// **'Screen {number}'**
  String shareScreenNumber(Object number);

  /// The share picker tab when there are no screens or windows
  ///
  /// In en, this message translates to:
  /// **'Nothing to share here'**
  String get shareNothingThere;

  /// Button that starts sharing the picked screen or window
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get shareGoLive;

  /// Label beside the choice of whose sound goes with the shared screen
  ///
  /// In en, this message translates to:
  /// **'Sound'**
  String get shareSound;

  /// Sound choice: one app's sound goes with the shared screen
  ///
  /// In en, this message translates to:
  /// **'With {app}'**
  String shareWithApp(Object app);

  /// Above a call we are in on another of our devices (a phone, another computer)
  ///
  /// In en, this message translates to:
  /// **'You\'re in this call on another device'**
  String get inCallOnAnotherDevice;

  /// Button: move the call we are in on another device to this one; the other leaves quietly
  ///
  /// In en, this message translates to:
  /// **'Move here'**
  String get moveCallHere;

  /// Button beside 'Move here': join the call on this device as well, keeping the other device in it
  ///
  /// In en, this message translates to:
  /// **'Join here too'**
  String get joinHereToo;

  /// Tooltip on 'Join here too'
  ///
  /// In en, this message translates to:
  /// **'Keeps your other device in the call, and joins this one muted and with its sound off, say to share a screen from it'**
  String get joinAlongsideHelp;

  /// Tooltip on a DM call button when we are in its call on another device
  ///
  /// In en, this message translates to:
  /// **'Move the call here'**
  String get moveTheCallHere;

  /// Call bar after another of our devices joined the call and this one left it
  ///
  /// In en, this message translates to:
  /// **'Moved to your other device'**
  String get callMovedToOtherDevice;

  /// Heading above the choice of what is shown behind you on camera
  ///
  /// In en, this message translates to:
  /// **'Background'**
  String get cameraBackground;

  /// Camera background choice: what is really there
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get cameraBackgroundNone;

  /// Camera background choice: what is behind you, blurred
  ///
  /// In en, this message translates to:
  /// **'Blur'**
  String get cameraBackgroundBlur;

  /// A built-in camera background: a purple to orange gradient
  ///
  /// In en, this message translates to:
  /// **'Dusk'**
  String get cameraBackgroundDusk;

  /// A built-in camera background: a blue-green gradient
  ///
  /// In en, this message translates to:
  /// **'Ocean'**
  String get cameraBackgroundOcean;

  /// A built-in camera background: a green gradient
  ///
  /// In en, this message translates to:
  /// **'Forest'**
  String get cameraBackgroundForest;

  /// A built-in camera background: a soft grey gradient
  ///
  /// In en, this message translates to:
  /// **'Studio'**
  String get cameraBackgroundStudio;

  /// Camera background choice: a picture you pick
  ///
  /// In en, this message translates to:
  /// **'Your own'**
  String get cameraBackgroundOwn;

  /// Under the camera background choices
  ///
  /// In en, this message translates to:
  /// **'Done on this device: nothing behind you leaves it.'**
  String get cameraBackgroundHint;

  /// When the camera background could not be applied
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t use that background: {reason}'**
  String couldntUseThatBackground(Object reason);

  /// Channel or DM menu: opens it in a window of its own beside Miscord's
  ///
  /// In en, this message translates to:
  /// **'Open in new window'**
  String get openInNewWindow;

  /// Under a bot message whose buttons only certain people may use
  ///
  /// In en, this message translates to:
  /// **'For someone else to answer'**
  String get promptForSomeoneElse;

  /// Under a bot message once you have picked one of its buttons or options
  ///
  /// In en, this message translates to:
  /// **'Answered: {answer}'**
  String promptAnswered(Object answer);

  /// A bot prompt rejected what was typed
  ///
  /// In en, this message translates to:
  /// **'That isn\'t what the bot asked for'**
  String get promptNotWhatsAsked;

  /// Placeholder on a bot menu with no placeholder of its own
  ///
  /// In en, this message translates to:
  /// **'Pick…'**
  String get promptPick;

  /// Hint in a bot menu where several can be picked
  ///
  /// In en, this message translates to:
  /// **'Pick {min} to {max}'**
  String promptPickBetween(Object min, Object max);

  /// Button sending an answer to a bot
  ///
  /// In en, this message translates to:
  /// **'Send'**
  String get promptSend;

  /// A required field in a bot form was left empty
  ///
  /// In en, this message translates to:
  /// **'{field} is needed'**
  String promptFieldNeeded(Object field);

  /// An error from the core, shown as it is
  ///
  /// In en, this message translates to:
  /// **'That isn\'t what the bot asked for.'**
  String get coreThatIsntWhatTheBotAsked;

  /// An error from the core, shown as it is
  ///
  /// In en, this message translates to:
  /// **'Pick from the menu\'s options.'**
  String get corePickFromTheMenusOptions;

  /// An error from the core, shown as it is
  ///
  /// In en, this message translates to:
  /// **'That isn\'t how this prompt is answered.'**
  String get coreThatIsntHowThisPromptIs;

  /// An error from the core, shown as it is
  ///
  /// In en, this message translates to:
  /// **'That message has nothing to answer.'**
  String get coreThatMessageHasNothingToAnswer;

  /// An error from the core, shown as it is
  ///
  /// In en, this message translates to:
  /// **'That\'s for someone else to answer.'**
  String get coreThatsForSomeoneElseToAnswer;

  /// An error from the core, shown as it is
  ///
  /// In en, this message translates to:
  /// **'That isn\'t one of its prompts any more.'**
  String get coreThatIsntOneOfItsPrompts;

  /// An error from the core, shown as it is
  ///
  /// In en, this message translates to:
  /// **'That message hasn\'t been sent yet.'**
  String get coreThatMessageHasntBeenSentYet;

  /// Workflows: a server's automations, in its settings: the page title
  ///
  /// In en, this message translates to:
  /// **'Workflows'**
  String get workflows;

  /// Workflows: a server's automations, in its settings: under the title in server settings
  ///
  /// In en, this message translates to:
  /// **'A welcome when someone joins, posts on a schedule, forms'**
  String get workflowsSubtitle;

  /// Workflows: a server's automations, in its settings
  ///
  /// In en, this message translates to:
  /// **'Automations the Workflows bot runs for this server, as it\'s set up here.'**
  String get workflowsAbout;

  /// Workflows: a server's automations, in its settings
  ///
  /// In en, this message translates to:
  /// **'Your homeserver doesn\'t offer the Workflows bot, so nothing here would run.'**
  String get workflowsNoBot;

  /// Workflows: a server's automations, in its settings
  ///
  /// In en, this message translates to:
  /// **'The Workflows bot isn\'t in this server yet.'**
  String get workflowsBotNotIn;

  /// Workflows: a server's automations, in its settings
  ///
  /// In en, this message translates to:
  /// **'The Workflows bot is in {count} of this server\'s rooms.'**
  String workflowsBotIn(Object count);

  /// Workflows: a server's automations, in its settings: button adding the bot to the server
  ///
  /// In en, this message translates to:
  /// **'Add the bot'**
  String get addWorkflowsBot;

  /// Workflows: a server's automations, in its settings
  ///
  /// In en, this message translates to:
  /// **'No workflows yet.'**
  String get workflowsNone;

  /// Workflows: a server's automations, in its settings
  ///
  /// In en, this message translates to:
  /// **'Add a workflow'**
  String get addWorkflow;

  /// Workflows: a server's automations, in its settings: a trigger
  ///
  /// In en, this message translates to:
  /// **'When someone joins'**
  String get workflowWhenJoin;

  /// Workflows: a server's automations, in its settings: a trigger
  ///
  /// In en, this message translates to:
  /// **'On a schedule'**
  String get workflowWhenSchedule;

  /// Workflows: a server's automations, in its settings: a trigger
  ///
  /// In en, this message translates to:
  /// **'A form in a channel'**
  String get workflowWhenForm;

  /// Workflows: a server's automations, in its settings: summary
  ///
  /// In en, this message translates to:
  /// **'Every day at {time}'**
  String workflowEveryDay(Object time);

  /// Workflows: a server's automations, in its settings: summary
  ///
  /// In en, this message translates to:
  /// **'Every {weekday} at {time}'**
  String workflowEveryWeek(Object weekday, Object time);

  /// Workflows: a server's automations, in its settings: summary
  ///
  /// In en, this message translates to:
  /// **'A form in {channel}'**
  String workflowFormIn(Object channel);

  /// Workflows: a server's automations, in its settings: summary
  ///
  /// In en, this message translates to:
  /// **'Posts in {channel}'**
  String workflowPostsIn(Object channel);

  /// Workflows: a server's automations, in its settings: field
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get workflowName;

  /// Workflows: a server's automations, in its settings: which channel it posts in
  ///
  /// In en, this message translates to:
  /// **'Post in'**
  String get workflowPostIn;

  /// Workflows: a server's automations, in its settings: field
  ///
  /// In en, this message translates to:
  /// **'What to post'**
  String get workflowPostText;

  /// Workflows: a server's automations, in its settings: hint; {user} is literal text people type
  ///
  /// In en, this message translates to:
  /// **'{user} is who joined.'**
  String workflowPostHintJoin(Object user);

  /// Workflows: a server's automations, in its settings: hint; placeholders are literal
  ///
  /// In en, this message translates to:
  /// **'{user} is who answered, {answers} their answers.'**
  String workflowPostHintForm(Object user, Object answers);

  /// Workflows: a server's automations, in its settings: schedule
  ///
  /// In en, this message translates to:
  /// **'Every'**
  String get workflowEvery;

  /// Workflows: a server's automations, in its settings: schedule choice
  ///
  /// In en, this message translates to:
  /// **'Day'**
  String get workflowDay;

  /// Workflows: a server's automations, in its settings: schedule choice
  ///
  /// In en, this message translates to:
  /// **'Week'**
  String get workflowWeek;

  /// Workflows: a server's automations, in its settings: which weekday
  ///
  /// In en, this message translates to:
  /// **'On'**
  String get workflowOn;

  /// Workflows: a server's automations, in its settings: time of day
  ///
  /// In en, this message translates to:
  /// **'At'**
  String get workflowAt;

  /// Workflows: a server's automations, in its settings: the time zone the schedule uses
  ///
  /// In en, this message translates to:
  /// **'In {zone}'**
  String workflowTimeZone(Object zone);

  /// Workflows: a server's automations, in its settings: which channel the form is posted in
  ///
  /// In en, this message translates to:
  /// **'Form in'**
  String get workflowFormChannel;

  /// Workflows: a server's automations, in its settings: the text of the form message
  ///
  /// In en, this message translates to:
  /// **'Above the button'**
  String get workflowFormText;

  /// Workflows: a server's automations, in its settings: the label of the button opening the form
  ///
  /// In en, this message translates to:
  /// **'Button'**
  String get workflowFormButton;

  /// Workflows: a server's automations, in its settings
  ///
  /// In en, this message translates to:
  /// **'Form title'**
  String get workflowFormTitle;

  /// Workflows: a server's automations, in its settings
  ///
  /// In en, this message translates to:
  /// **'Fields'**
  String get workflowFormFields;

  /// Workflows: a server's automations, in its settings
  ///
  /// In en, this message translates to:
  /// **'Add a field'**
  String get workflowAddField;

  /// Workflows: a server's automations, in its settings: a form field's label
  ///
  /// In en, this message translates to:
  /// **'Question'**
  String get workflowFieldLabel;

  /// Workflows: a server's automations, in its settings: a form field takes several lines
  ///
  /// In en, this message translates to:
  /// **'Long answer'**
  String get workflowFieldLong;

  /// Workflows: a server's automations, in its settings: a form field must be filled in
  ///
  /// In en, this message translates to:
  /// **'Needed'**
  String get workflowFieldRequired;

  /// Workflows: a server's automations, in its settings
  ///
  /// In en, this message translates to:
  /// **'Forms need a channel that isn\'t encrypted: the bot reads the answers.'**
  String get workflowFormEncrypted;

  /// Workflows: a server's automations, in its settings
  ///
  /// In en, this message translates to:
  /// **'Remove workflow'**
  String get removeWorkflow;

  /// Workflows: a server's automations, in its settings
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load the workflows: {reason}'**
  String couldntLoadWorkflows(Object reason);

  /// Workflows: a server's automations, in its settings
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save the workflows: {reason}'**
  String couldntSaveWorkflows(Object reason);

  /// Workflows: a server's automations, in its settings
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t add the Workflows bot: {reason}'**
  String couldntAddWorkflowsBot(Object reason);

  /// An error from the core, shown as it is
  ///
  /// In en, this message translates to:
  /// **'A server can have 50 workflows at most.'**
  String get coreAServerCanHave50Workflows;

  /// An error from the core, shown as it is
  ///
  /// In en, this message translates to:
  /// **'Pick a channel for each workflow to post in.'**
  String get corePickAChannelForEachWorkflow;

  /// An error from the core, shown as it is
  ///
  /// In en, this message translates to:
  /// **'Write what each workflow posts.'**
  String get coreWriteWhatEachWorkflowPosts;

  /// An error from the core, shown as it is
  ///
  /// In en, this message translates to:
  /// **'A schedule\'s time is hours and minutes, 09:30.'**
  String get coreASchedulesTimeIsHoursAnd;

  /// An error from the core, shown as it is
  ///
  /// In en, this message translates to:
  /// **'Pick a channel for each form.'**
  String get corePickAChannelForEachForm;

  /// An error from the core, shown as it is
  ///
  /// In en, this message translates to:
  /// **'A form needs a field to fill in.'**
  String get coreAFormNeedsAFieldTo;

  /// An error from the core, shown as it is
  ///
  /// In en, this message translates to:
  /// **'A form can have 5 fields at most.'**
  String get coreAFormCanHave5Fields;

  /// The search box at the top of Settings
  ///
  /// In en, this message translates to:
  /// **'Search settings'**
  String get searchSettings;

  /// Settings search found nothing for what was typed
  ///
  /// In en, this message translates to:
  /// **'No settings match “{query}”.'**
  String noSettingsMatch(Object query);

  /// Call control: take out the pen to draw over a shared screen or a board
  ///
  /// In en, this message translates to:
  /// **'Draw'**
  String get draw;

  /// Call control: put the pen away
  ///
  /// In en, this message translates to:
  /// **'Stop drawing'**
  String get stopDrawing;

  /// A colour to draw in, by its place in the row
  ///
  /// In en, this message translates to:
  /// **'Colour {number}'**
  String inkColour(Object number);

  /// Takes your own drawing off the screens and boards in the call
  ///
  /// In en, this message translates to:
  /// **'Clear mine'**
  String get clearMine;

  /// Call control: a board everyone in the call can draw on
  ///
  /// In en, this message translates to:
  /// **'Open a board'**
  String get openABoard;

  /// Call control: closes your board for everyone
  ///
  /// In en, this message translates to:
  /// **'Close the board'**
  String get closeTheBoard;

  /// Explains a call board
  ///
  /// In en, this message translates to:
  /// **'Everyone in the call can draw on it. It goes when you close it or leave the call, and nothing\'s kept.'**
  String get everyoneInTheCallCanDraw;

  /// A plain background for a board, by its place in the row
  ///
  /// In en, this message translates to:
  /// **'Background {number}'**
  String boardColour(Object number);

  /// Opens a board with a picture of yours as its background
  ///
  /// In en, this message translates to:
  /// **'On a picture…'**
  String get onAPicture;

  /// Error when a board background is too big
  ///
  /// In en, this message translates to:
  /// **'That picture\'s too big for a board (8 MB at most).'**
  String get thatPictureIsTooBigFor;

  /// The label on your own board in a call
  ///
  /// In en, this message translates to:
  /// **'Your board'**
  String get yourBoard;

  /// The label on someone else's board in a call
  ///
  /// In en, this message translates to:
  /// **'{name}\'s board'**
  String someonesBoard(Object name);

  /// While the calendar is being read
  ///
  /// In en, this message translates to:
  /// **'Looking…'**
  String get looking;

  /// The status set while your calendar says you are in a meeting
  ///
  /// In en, this message translates to:
  /// **'In a meeting'**
  String get inAMeeting;

  /// The status, and the settings page, for being away
  ///
  /// In en, this message translates to:
  /// **'Out of office'**
  String get outOfOffice;

  /// Saves the out-of-office message
  ///
  /// In en, this message translates to:
  /// **'Save message'**
  String get saveMessage;

  /// The out-of-office message when none is written
  ///
  /// In en, this message translates to:
  /// **'I\'m away and will answer when I\'m back.'**
  String get imAwayAndWillAnswer;

  /// Switch: away, with an automatic reply
  ///
  /// In en, this message translates to:
  /// **'I\'m out of office'**
  String get imOutOfOffice;

  /// Explains the automatic reply
  ///
  /// In en, this message translates to:
  /// **'Whoever messages you in a DM is told, once. Whichever Miscord of yours is running answers.'**
  String get whoeverMessagesYouInADm;

  /// The automatic reply message field
  ///
  /// In en, this message translates to:
  /// **'What they\'re told'**
  String get whatTheyreTold;

  /// No end date for being away
  ///
  /// In en, this message translates to:
  /// **'Until I turn it off'**
  String get untilITurnItOff;

  /// When you are back
  ///
  /// In en, this message translates to:
  /// **'Back {date}'**
  String backOn(Object date);

  /// Removes the date you are back
  ///
  /// In en, this message translates to:
  /// **'No end date'**
  String get noEndDate;

  /// Also sets your status while away
  ///
  /// In en, this message translates to:
  /// **'Say it in my status too'**
  String get sayItInMyStatus;

  /// Explains the calendar link
  ///
  /// In en, this message translates to:
  /// **'Your calendar\'s private iCal link (Google Calendar: Settings → Secret address in iCal format; Outlook: Publish calendar). It stays on this device.'**
  String get yourCalendarsPrivateLink;

  /// The calendar link field
  ///
  /// In en, this message translates to:
  /// **'Calendar link'**
  String get calendarLink;

  /// Switch: status from the calendar
  ///
  /// In en, this message translates to:
  /// **'Say I\'m in a meeting'**
  String get sayImInAMeeting;

  /// Explains the meeting status
  ///
  /// In en, this message translates to:
  /// **'Your status says \"In a meeting\" until it ends, unless you\'ve set one of your own.'**
  String get yourStatusSaysInAMeeting;

  /// The calendar shows no meeting now
  ///
  /// In en, this message translates to:
  /// **'Not in a meeting now.'**
  String get notInAMeetingNow;

  /// The calendar shows a meeting now
  ///
  /// In en, this message translates to:
  /// **'In a meeting until {time}.'**
  String inAMeetingUntil(Object time);

  /// Settings page subtitle for out of office
  ///
  /// In en, this message translates to:
  /// **'An automatic reply to DMs, and \"In a meeting\" from your calendar'**
  String get anAutomaticReplyToDmsAnd;

  /// Error: the link given for the calendar is not one
  ///
  /// In en, this message translates to:
  /// **'That isn\'t a calendar link.'**
  String get coreThatIsntACalendarLink;

  /// Error: the calendar file is too big
  ///
  /// In en, this message translates to:
  /// **'That calendar is too big to read.'**
  String get coreThatCalendarIsTooBig;

  /// The call notification's button that moves the call's sound from the phone's loudspeaker to its earpiece
  ///
  /// In en, this message translates to:
  /// **'Speaker off'**
  String get speakerOff;

  /// Who's in the call, in the call notification on Android
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{Only you here} =1{You and 1 other} other{You and {count} others}}'**
  String youAndOthersInTheCall(int count);

  /// In the call notification on Android, while we share our screen
  ///
  /// In en, this message translates to:
  /// **'Sharing your screen'**
  String get sharingYourScreen;

  /// Saves the recovery key as a text file, from the dialog that shows it once
  ///
  /// In en, this message translates to:
  /// **'Save to a file'**
  String get saveToAFile;

  /// Ticked before the recovery key's dialog can be closed: they've copied, saved or written it down
  ///
  /// In en, this message translates to:
  /// **'I\'ve put it somewhere safe'**
  String get iveKeptItSomewhereSafe;

  /// Title of the dialog offered once after signing up or in, when the account has no recovery key yet
  ///
  /// In en, this message translates to:
  /// **'Keep your messages safe'**
  String get keepYourMessagesSafe;

  /// Explains, after signing up, why to make a recovery key now
  ///
  /// In en, this message translates to:
  /// **'Your messages are end-to-end encrypted: only your devices have the keys. A recovery key backs them up, so you can still read everything if you lose this device or sign in somewhere new. It takes a moment, and it\'s shown only once, so have somewhere ready to keep it, like a password manager.'**
  String get yourAccountsReadyNowARecoveryKey;

  /// Settings page for signing in to WhatsApp, Signal, Telegram and Slack, bridged in by the server
  ///
  /// In en, this message translates to:
  /// **'Other chat apps'**
  String get otherChatApps;

  /// Subtitle of the Other chat apps settings page
  ///
  /// In en, this message translates to:
  /// **'WhatsApp, Signal, Telegram and Slack chats, here with the rest'**
  String get yourWhatsAppSignalTelegramChats;

  /// Other chat apps, when the homeserver bridges none
  ///
  /// In en, this message translates to:
  /// **'Your server doesn\'t bring other chat apps in. A Miscord server in a box can: BRIDGES in its .env.'**
  String get yourServerDoesntBringOtherChatApps;

  /// Explains bridging on the Other chat apps page
  ///
  /// In en, this message translates to:
  /// **'Sign in to your own account on each, and its chats come in as DMs and groups, sent and answered from Miscord. They go through your server\'s bridge, which can read them.'**
  String get signInToYourOtherChatApps;

  /// Signs in to another account on a bridged chat app
  ///
  /// In en, this message translates to:
  /// **'Add another account'**
  String get addAnotherAccount;

  /// A bridged chat app account that works
  ///
  /// In en, this message translates to:
  /// **'Connected'**
  String get bridgeConnected;

  /// A bridged chat app account connecting or catching up
  ///
  /// In en, this message translates to:
  /// **'Connecting…'**
  String get bridgeConnecting;

  /// A bridged chat app account that lost its connection for a moment
  ///
  /// In en, this message translates to:
  /// **'Reconnecting…'**
  String get bridgeReconnecting;

  /// A bridged chat app account signed out from the app itself
  ///
  /// In en, this message translates to:
  /// **'Signed out: sign in again'**
  String get bridgeSignedOutSignInAgain;

  /// Picks a way of signing in to a bridged chat app
  ///
  /// In en, this message translates to:
  /// **'How would you like to sign in?'**
  String get howWouldYouLikeToSignIn;

  /// Under a QR code that signs a bridged chat app in
  ///
  /// In en, this message translates to:
  /// **'Scan this with {app} on your phone, under linked devices.'**
  String scanThisWithAppOnYourPhone(Object app);

  /// After signing in to a bridged chat app
  ///
  /// In en, this message translates to:
  /// **'Signed in. Your {app} chats are on their way, as DMs and groups.'**
  String signedInYourAppChatsAreComing(Object app);

  /// A bridged chat app's sign-in that happens on a web page, which the person does in their own browser
  ///
  /// In en, this message translates to:
  /// **'Miscord can\'t open {app}\'s sign-in page itself yet. Sign in at this address in your browser, then copy these from the browser\'s developer tools (F12) and paste them here.'**
  String signInOnTheWebThenPaste(String app);

  /// Button: copies a short script to run in a browser's developer console
  ///
  /// In en, this message translates to:
  /// **'Copy the script'**
  String get copyTheScript;

  /// Explains the script that finds a bridged app's sign-in token on its web page
  ///
  /// In en, this message translates to:
  /// **'Or, signed in on that page, paste this script into the developer tools\' Console. It prints a line to paste into the first box here, and Miscord fills in what it finds.'**
  String get signInScriptHelp;

  /// How to fill every cookie box at once from a request copied as cURL in the browser
  ///
  /// In en, this message translates to:
  /// **'Quickest: once signed in, open the developer tools\' Network tab (F12), reload the page, right-click a request to {site} and choose Copy → Copy as cURL. Paste that into any box here and Miscord fills in all of them.'**
  String pasteCurlIntoAnyBox(String site);

  /// Under a bridged app's QR code sign-in, on a phone: the phone can't scan its own screen
  ///
  /// In en, this message translates to:
  /// **'The code shows on this screen, so it needs another phone to scan it. It\'s easiest from Miscord on a computer.'**
  String get qrScannedByAnotherPhone;

  /// Where to find a cookie a bridged app's sign-in needs
  ///
  /// In en, this message translates to:
  /// **'The “{name}” cookie for {site}: in the developer tools under Application or Storage, then Cookies'**
  String theCookieOnSite(String name, String site);

  /// Hint under a field: what its value begins with
  ///
  /// In en, this message translates to:
  /// **'Starts with {prefix}'**
  String startsWithText(String prefix);

  /// A sign-in step for a bridged chat app that Miscord does not support
  ///
  /// In en, this message translates to:
  /// **'Miscord can\'t sign in this way yet. Cancel and pick another way.'**
  String get miscordCantSignInThisWayYet;

  /// Title of the dialog signing in to a bridged chat app
  ///
  /// In en, this message translates to:
  /// **'Sign in to {app}'**
  String signInToApp(Object app);

  /// A required field left empty while signing in to a bridged chat app
  ///
  /// In en, this message translates to:
  /// **'Fill in {field}.'**
  String fillInField(Object field);

  /// A field that does not match what a bridged chat app expects
  ///
  /// In en, this message translates to:
  /// **'That {field} doesn\'t look right.'**
  String thatDoesntLookRight(Object field);

  /// Error: a chat app the homeserver does not bridge in
  ///
  /// In en, this message translates to:
  /// **'Your server doesn\'t bridge that app.'**
  String get coreYourServerDoesntBridgeThatApp;

  /// Error: the homeserver's bridge for a chat app is set up wrongly
  ///
  /// In en, this message translates to:
  /// **'Your server\'s bridge for that app has no web address.'**
  String get coreYourServersBridgeHasNoWebAddress;

  /// Error: a voice channel's permissions don't let us set its status
  ///
  /// In en, this message translates to:
  /// **'You don\'t have permission to set this channel\'s status.'**
  String get coreYouCantSetThisChannelsStatus;

  /// In a voice channel's call: the prompt to say what the channel's for right now, and its dialog's title
  ///
  /// In en, this message translates to:
  /// **'Set a channel status'**
  String get setAChannelStatus;

  /// For screen readers: the line under a voice channel saying what it's for right now
  ///
  /// In en, this message translates to:
  /// **'Channel status'**
  String get channelStatus;

  /// Hint in the voice channel status field: examples of what a call is for
  ///
  /// In en, this message translates to:
  /// **'Ranked grind, watching Dune…'**
  String get channelStatusHint;

  /// Under the voice channel status field
  ///
  /// In en, this message translates to:
  /// **'Everyone sees it under the channel while the call lasts'**
  String get channelStatusHelp;

  /// When setting a voice channel's status fails; the reason follows after a colon
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t set the status'**
  String get couldntSetTheStatus;

  /// Call control: raise your hand, as Element Call does
  ///
  /// In en, this message translates to:
  /// **'Raise hand'**
  String get raiseHand;

  /// Call control: lower your raised hand
  ///
  /// In en, this message translates to:
  /// **'Lower hand'**
  String get lowerHand;

  /// Beside someone in a voice channel: their hand is up
  ///
  /// In en, this message translates to:
  /// **'Hand raised'**
  String get handRaised;

  /// Call control: send a reaction (an emoji) to the call
  ///
  /// In en, this message translates to:
  /// **'React'**
  String get react;

  /// When raising a hand or sending a reaction fails; the reason follows after a colon
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t send that to the call'**
  String get couldntSendThatToTheCall;

  /// A call reaction's name
  ///
  /// In en, this message translates to:
  /// **'Thumbs up'**
  String get reactionThumbsUp;

  /// A call reaction's name
  ///
  /// In en, this message translates to:
  /// **'Party'**
  String get reactionParty;

  /// A call reaction's name
  ///
  /// In en, this message translates to:
  /// **'Clapping'**
  String get reactionClapping;

  /// A call reaction's name
  ///
  /// In en, this message translates to:
  /// **'Dog'**
  String get reactionDog;

  /// A call reaction's name
  ///
  /// In en, this message translates to:
  /// **'Cat'**
  String get reactionCat;

  /// A call reaction's name
  ///
  /// In en, this message translates to:
  /// **'Lightbulb'**
  String get reactionLightbulb;

  /// A call reaction's name: silence, nobody laughed
  ///
  /// In en, this message translates to:
  /// **'Crickets'**
  String get reactionCrickets;

  /// A call reaction's name
  ///
  /// In en, this message translates to:
  /// **'Thumbs down'**
  String get reactionThumbsDown;

  /// A call reaction's name
  ///
  /// In en, this message translates to:
  /// **'Dizzy'**
  String get reactionDizzy;

  /// A call reaction's name
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get reactionOk;

  /// A call reaction's name (a smiling face with hearts)
  ///
  /// In en, this message translates to:
  /// **'Love'**
  String get reactionHeart;

  /// A call reaction's name
  ///
  /// In en, this message translates to:
  /// **'Laugh'**
  String get reactionLaugh;

  /// A call reaction's name
  ///
  /// In en, this message translates to:
  /// **'Deer'**
  String get reactionDeer;

  /// A call reaction's name
  ///
  /// In en, this message translates to:
  /// **'Rock on'**
  String get reactionRock;

  /// A call reaction's name
  ///
  /// In en, this message translates to:
  /// **'Wave'**
  String get reactionWave;

  /// A call reaction's name
  ///
  /// In en, this message translates to:
  /// **'Drum roll'**
  String get reactionDrum;

  /// A call reaction's name
  ///
  /// In en, this message translates to:
  /// **'Bell'**
  String get reactionBell;

  /// On someone's call tile: their hand is up, and where in line (by when it went up)
  ///
  /// In en, this message translates to:
  /// **'Hand raised, number {place} in line'**
  String handRaisedNth(int place);

  /// Error: raising a hand or reacting before we've joined the call
  ///
  /// In en, this message translates to:
  /// **'You\'re not in the call yet.'**
  String get coreYoureNotInTheCallYet;

  /// Error: a call reaction with no emoji
  ///
  /// In en, this message translates to:
  /// **'Pick an emoji.'**
  String get corePickAnEmoji;

  /// Voice settings switch: play the soundboard clips others in a call play
  ///
  /// In en, this message translates to:
  /// **'Hear soundboards'**
  String get hearSoundboards;

  /// Under the Hear soundboards switch
  ///
  /// In en, this message translates to:
  /// **'Off, others\' clips aren\'t played to you, in calls where everyone\'s on Miscord; with someone on Element, clips go with their voice'**
  String get hearSoundboardsHint;

  /// In someone's volume menu: don't play their soundboard clips to me
  ///
  /// In en, this message translates to:
  /// **'Mute soundboard'**
  String get muteSoundboard;

  /// Soundboard: heading over your own sounds
  ///
  /// In en, this message translates to:
  /// **'Yours'**
  String get yourSounds;

  /// Soundboard: make a sound of your own from a file; and the dialog's title
  ///
  /// In en, this message translates to:
  /// **'Add a sound'**
  String get addASound;

  /// The sound everyone in a call hears as you join
  ///
  /// In en, this message translates to:
  /// **'Entrance sound'**
  String get entranceSound;

  /// Soundboard clip menu: everyone hears this sound as you join a call
  ///
  /// In en, this message translates to:
  /// **'Make it my entrance sound'**
  String get makeItMyEntranceSound;

  /// Soundboard clip menu, on the current entrance sound: stop using it
  ///
  /// In en, this message translates to:
  /// **'No entrance sound'**
  String get noEntranceSound;

  /// Soundboard menu on one of your own sounds
  ///
  /// In en, this message translates to:
  /// **'Delete sound'**
  String get deleteSound;

  /// When adding, deleting or picking an entrance sound fails; the reason follows after a colon
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t change your sounds'**
  String get couldntChangeYourSounds;

  /// In lib/src/widgets/sound_scheme_settings.dart or lib/src/sound_schemes.dart.
  ///
  /// In en, this message translates to:
  /// **'Classic'**
  String get soundSchemeClassic;

  /// In lib/src/widgets/sound_scheme_settings.dart or lib/src/sound_schemes.dart.
  ///
  /// In en, this message translates to:
  /// **'Soft'**
  String get soundSchemeSoft;

  /// In lib/src/widgets/sound_scheme_settings.dart or lib/src/sound_schemes.dart.
  ///
  /// In en, this message translates to:
  /// **'Crisp'**
  String get soundSchemeCrisp;

  /// In lib/src/widgets/sound_scheme_settings.dart or lib/src/sound_schemes.dart.
  ///
  /// In en, this message translates to:
  /// **'Retro'**
  String get soundSchemeRetro;

  /// In lib/src/widgets/sound_scheme_settings.dart or lib/src/sound_schemes.dart.
  ///
  /// In en, this message translates to:
  /// **'Silent'**
  String get soundSchemeSilent;

  /// In lib/src/widgets/sound_scheme_settings.dart or lib/src/sound_schemes.dart.
  ///
  /// In en, this message translates to:
  /// **'Bell-like chimes, as Miscord has always sounded'**
  String get soundSchemeClassicDetail;

  /// In lib/src/widgets/sound_scheme_settings.dart or lib/src/sound_schemes.dart.
  ///
  /// In en, this message translates to:
  /// **'Lower, rounder and slower'**
  String get soundSchemeSoftDetail;

  /// In lib/src/widgets/sound_scheme_settings.dart or lib/src/sound_schemes.dart.
  ///
  /// In en, this message translates to:
  /// **'Higher, short and bright'**
  String get soundSchemeCrispDetail;

  /// In lib/src/widgets/sound_scheme_settings.dart or lib/src/sound_schemes.dart.
  ///
  /// In en, this message translates to:
  /// **'Square-wave bleeps, as an old console\'s'**
  String get soundSchemeRetroDetail;

  /// In lib/src/widgets/sound_scheme_settings.dart or lib/src/sound_schemes.dart.
  ///
  /// In en, this message translates to:
  /// **'No chimes or message sounds. Calls still ring'**
  String get soundSchemeSilentDetail;

  /// In lib/src/widgets/sound_scheme_settings.dart or lib/src/sound_schemes.dart.
  ///
  /// In en, this message translates to:
  /// **'A message'**
  String get soundMessage;

  /// In lib/src/widgets/sound_scheme_settings.dart or lib/src/sound_schemes.dart.
  ///
  /// In en, this message translates to:
  /// **'A mention'**
  String get soundMention;

  /// In lib/src/widgets/sound_scheme_settings.dart or lib/src/sound_schemes.dart.
  ///
  /// In en, this message translates to:
  /// **'A call ringing'**
  String get soundRinging;

  /// In lib/src/widgets/sound_scheme_settings.dart or lib/src/sound_schemes.dart.
  ///
  /// In en, this message translates to:
  /// **'Someone joins a call'**
  String get soundJoined;

  /// In lib/src/widgets/sound_scheme_settings.dart or lib/src/sound_schemes.dart.
  ///
  /// In en, this message translates to:
  /// **'Someone leaves a call'**
  String get soundLeft;

  /// In lib/src/widgets/sound_scheme_settings.dart or lib/src/sound_schemes.dart.
  ///
  /// In en, this message translates to:
  /// **'Muting'**
  String get soundMuted;

  /// In lib/src/widgets/sound_scheme_settings.dart or lib/src/sound_schemes.dart.
  ///
  /// In en, this message translates to:
  /// **'Unmuting'**
  String get soundUnmuted;

  /// In lib/src/widgets/sound_scheme_settings.dart or lib/src/sound_schemes.dart.
  ///
  /// In en, this message translates to:
  /// **'Deafening'**
  String get soundDeafened;

  /// In lib/src/widgets/sound_scheme_settings.dart or lib/src/sound_schemes.dart.
  ///
  /// In en, this message translates to:
  /// **'Undeafening'**
  String get soundUndeafened;

  /// In lib/src/widgets/sound_scheme_settings.dart or lib/src/sound_schemes.dart.
  ///
  /// In en, this message translates to:
  /// **'Miscord\'s own sounds: a message\'s and a mention\'s, a call ringing, and the chimes in calls. On this device only.'**
  String get soundSchemeIntroLinux;

  /// In lib/src/widgets/sound_scheme_settings.dart or lib/src/sound_schemes.dart.
  ///
  /// In en, this message translates to:
  /// **'Miscord\'s own sounds: a call ringing and the chimes in calls. Messages play your system\'s notification sound. On this device only.'**
  String get soundSchemeIntroOthers;

  /// In lib/src/widgets/sound_scheme_settings.dart or lib/src/sound_schemes.dart.
  ///
  /// In en, this message translates to:
  /// **'Hear {name}'**
  String hearScheme(String name);

  /// In lib/src/widgets/sound_scheme_settings.dart or lib/src/sound_schemes.dart.
  ///
  /// In en, this message translates to:
  /// **'Each sound'**
  String get eachSound;

  /// In lib/src/widgets/sound_scheme_settings.dart or lib/src/sound_schemes.dart.
  ///
  /// In en, this message translates to:
  /// **'Hear them, or swap one for a sound file of your own'**
  String get eachSoundDetail;

  /// In lib/src/widgets/sound_scheme_settings.dart or lib/src/sound_schemes.dart.
  ///
  /// In en, this message translates to:
  /// **'Your own sound'**
  String get yourOwnSound;

  /// In lib/src/widgets/sound_scheme_settings.dart or lib/src/sound_schemes.dart.
  ///
  /// In en, this message translates to:
  /// **'Your desktop\'s sound'**
  String get yourDesktopsSound;

  /// In lib/src/widgets/sound_scheme_settings.dart or lib/src/sound_schemes.dart.
  ///
  /// In en, this message translates to:
  /// **'Back to the scheme\'s sound'**
  String get backToTheSchemesSound;

  /// In lib/src/widgets/sound_scheme_settings.dart or lib/src/sound_schemes.dart.
  ///
  /// In en, this message translates to:
  /// **'Change'**
  String get changeOwnSound;

  /// In lib/src/widgets/sound_scheme_settings.dart or lib/src/sound_schemes.dart.
  ///
  /// In en, this message translates to:
  /// **'Use your own'**
  String get useYourOwnSound;

  /// In lib/src/widgets/sound_scheme_settings.dart or lib/src/sound_schemes.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t use that sound: {error}'**
  String couldntUseThatSound(String error);

  /// In lib/src/timeline/recent_photos.dart or composer.dart, the + panel on a phone.
  ///
  /// In en, this message translates to:
  /// **'Files'**
  String get plusFiles;

  /// In lib/src/timeline/recent_photos.dart or composer.dart, the + panel on a phone.
  ///
  /// In en, this message translates to:
  /// **'Poll'**
  String get plusPoll;

  /// In lib/src/timeline/recent_photos.dart or composer.dart, the + panel on a phone.
  ///
  /// In en, this message translates to:
  /// **'Checklist'**
  String get plusChecklist;

  /// In lib/src/timeline/recent_photos.dart or composer.dart, the + panel on a phone.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t attach that: {error}'**
  String couldntAttachThatPhoto(String error);

  /// In lib/src/timeline/recent_photos.dart or composer.dart, the + panel on a phone.
  ///
  /// In en, this message translates to:
  /// **'Allow Miscord to see your photos and videos to send them from here. You can also allow only some.'**
  String get recentPhotosNeedAccess;

  /// In lib/src/timeline/recent_photos.dart or composer.dart, the + panel on a phone.
  ///
  /// In en, this message translates to:
  /// **'Allow photos'**
  String get allowPhotos;

  /// In lib/src/timeline/recent_photos.dart or composer.dart, the + panel on a phone.
  ///
  /// In en, this message translates to:
  /// **'Only the photos you picked'**
  String get onlyPhotosYouPicked;

  /// In lib/src/timeline/recent_photos.dart or composer.dart, the + panel on a phone.
  ///
  /// In en, this message translates to:
  /// **'Pick more'**
  String get pickMore;

  /// In lib/src/widgets/close_settings.dart, an X on a page opened from Settings that closes Settings altogether.
  ///
  /// In en, this message translates to:
  /// **'Close settings'**
  String get closeSettings;

  /// In lib/src/timeline/recent_photos.dart or composer.dart, the + panel on a phone.
  ///
  /// In en, this message translates to:
  /// **'No photos or videos'**
  String get noPhotosYet;

  /// An error from the core: a bot command (MSC4332) typed in the message box.
  ///
  /// In en, this message translates to:
  /// **'Two bots have that command: add @ and which, as /name@bot.'**
  String get coreBotTwoHaveIt;

  /// An error from the core: a bot command (MSC4332) typed in the message box.
  ///
  /// In en, this message translates to:
  /// **'That bot\'s commands aren\'t right.'**
  String get coreBotCommandsWrong;

  /// An error from the core: a bot command (MSC4332) typed in the message box.
  ///
  /// In en, this message translates to:
  /// **'That command needs more.'**
  String get coreCommandNeedsMore;

  /// An error from the core: a bot command (MSC4332) typed in the message box.
  ///
  /// In en, this message translates to:
  /// **'That\'s more than the command takes.'**
  String get coreCommandTakesLess;

  /// An error from the core: a bot command (MSC4332) typed in the message box.
  ///
  /// In en, this message translates to:
  /// **'That isn\'t a whole number.'**
  String get coreNotAWholeNumber;

  /// An error from the core: a bot command (MSC4332) typed in the message box.
  ///
  /// In en, this message translates to:
  /// **'Say yes or no.'**
  String get coreSayYesOrNo;

  /// An error from the core: a bot command (MSC4332) typed in the message box.
  ///
  /// In en, this message translates to:
  /// **'That isn\'t one of the choices.'**
  String get coreNotAChoice;

  /// An error from the core: a bot command (MSC4332) typed in the message box.
  ///
  /// In en, this message translates to:
  /// **'That isn\'t a user ID, like @name:server.'**
  String get coreNotAUserId;

  /// An error from the core: a bot command (MSC4332) typed in the message box.
  ///
  /// In en, this message translates to:
  /// **'That isn\'t a room ID or a link to one.'**
  String get coreNotARoomId;

  /// An error from the core: a bot command (MSC4332) typed in the message box.
  ///
  /// In en, this message translates to:
  /// **'That isn\'t a room address, like #name:server.'**
  String get coreNotARoomAddress;

  /// An error from the core: a bot command (MSC4332) typed in the message box.
  ///
  /// In en, this message translates to:
  /// **'That isn\'t a message ID or a link to one.'**
  String get coreNotAMessageId;

  /// An error from the core: a bot command (MSC4332) typed in the message box.
  ///
  /// In en, this message translates to:
  /// **'That isn\'t a server name.'**
  String get coreNotAServerName;

  /// An error from the core: a bot command (MSC4332) typed in the message box.
  ///
  /// In en, this message translates to:
  /// **'That isn\'t a link to a message.'**
  String get coreNotAMessageLink;

  /// File picker filter label: sound files
  ///
  /// In en, this message translates to:
  /// **'Sounds'**
  String get sounds;

  /// Add a sound dialog: the button choosing the file
  ///
  /// In en, this message translates to:
  /// **'Pick a sound file'**
  String get pickASoundFile;

  /// Under the sound file button
  ///
  /// In en, this message translates to:
  /// **'MP3, Ogg, FLAC, WAV or M4A. The first five seconds are played.'**
  String get pickASoundFileHint;

  /// Soundboard: which sound everyone hears as you join a call
  ///
  /// In en, this message translates to:
  /// **'Your entrance sound: {sound}'**
  String entranceSoundIs(String sound);

  /// Error: a file picked for the soundboard isn't a sound we can decode
  ///
  /// In en, this message translates to:
  /// **'That isn\'t a sound Miscord can read.'**
  String get coreThatIsntASoundMiscordCanRead;

  /// Error: the sound file picked for the soundboard is too big
  ///
  /// In en, this message translates to:
  /// **'That sound file is too big (20 MB at most).'**
  String get coreThatSoundFileIsTooBig;

  /// Error: adding a soundboard sound without a name
  ///
  /// In en, this message translates to:
  /// **'Give the sound a name.'**
  String get coreGiveTheSoundAName;

  /// Error: too many soundboard sounds of your own
  ///
  /// In en, this message translates to:
  /// **'You can have 30 sounds of your own at most.'**
  String get coreYouCanHave30SoundsAtMost;

  /// Under the Entrance sound setting
  ///
  /// In en, this message translates to:
  /// **'Everyone in a call hears it as you join. Add your own from the soundboard'**
  String get entranceSoundHint;

  /// Catch up: heading over rooms that are unread but whose new messages can't be shown there
  ///
  /// In en, this message translates to:
  /// **'Can\'t show here'**
  String get cantShowHere;

  /// Catch up: a room counted unread whose messages can't be shown in the list
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{A new message} other{{count} new messages}} Miscord can\'t show here. Open it to see, or mark it done.'**
  String newMessagesCantShowHere(int count);

  /// Watching a video together in a call (lib/src/watch_together.dart).
  ///
  /// In en, this message translates to:
  /// **'Pause for everyone'**
  String get pauseForEveryone;

  /// Watching a video together in a call (lib/src/watch_together.dart).
  ///
  /// In en, this message translates to:
  /// **'Play for everyone'**
  String get playForEveryone;

  /// Watching a video together in a call (lib/src/watch_together.dart).
  ///
  /// In en, this message translates to:
  /// **'Stop watching, for everyone'**
  String get stopWatchingForEveryone;

  /// Watching a video together in a call (lib/src/watch_together.dart).
  ///
  /// In en, this message translates to:
  /// **'Watch together'**
  String get watchTogether;

  /// Watching a video together in a call (lib/src/watch_together.dart).
  ///
  /// In en, this message translates to:
  /// **'Everyone in the call watches it with you, in step: anyone can pause it, play it or skip along. Each of you streams it yourself, so it\'s as sharp as your own connection allows. A link to a video file or a PeerTube video; a video in a chat can be put on from its own buttons.'**
  String get watchTogetherExplained;

  /// Watching a video together in a call (lib/src/watch_together.dart).
  ///
  /// In en, this message translates to:
  /// **'https://…'**
  String get watchTogetherLinkHint;

  /// Watching a video together in a call (lib/src/watch_together.dart).
  ///
  /// In en, this message translates to:
  /// **'Watch'**
  String get watch;

  /// Watching a video together in a call (lib/src/watch_together.dart).
  ///
  /// In en, this message translates to:
  /// **'Watch together in the call'**
  String get watchTogetherInTheCall;

  /// A message from the core: watching together in a call (core/crates/miscord-core/src/call_watch.rs).
  ///
  /// In en, this message translates to:
  /// **'That isn\'t a link.'**
  String get coreThatIsntALink;

  /// A message from the core: watching together in a call (core/crates/miscord-core/src/call_watch.rs).
  ///
  /// In en, this message translates to:
  /// **'Only http and https links can be watched.'**
  String get coreOnlyHttpLinksCanBeWatched;

  /// A message from the core: watching together in a call (core/crates/miscord-core/src/call_watch.rs).
  ///
  /// In en, this message translates to:
  /// **'That PeerTube server\'s answer wasn\'t a video.'**
  String get coreThatPeerTubeAnswerWasntAVideo;

  /// A message from the core: watching together in a call (core/crates/miscord-core/src/call_watch.rs).
  ///
  /// In en, this message translates to:
  /// **'That PeerTube video has no file to play.'**
  String get coreThatPeerTubeVideoHasNoFile;

  /// In lib/src/timeline/forum.dart.
  ///
  /// In en, this message translates to:
  /// **'Forum'**
  String get forum;

  /// In lib/src/timeline/forum.dart.
  ///
  /// In en, this message translates to:
  /// **'Posts, each with a title, tags and its own thread'**
  String get postsEachWithATitleTagsAnd;

  /// In lib/src/timeline/forum.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load the posts: {errorText}'**
  String couldntLoadThePosts(Object errorText);

  /// In lib/src/timeline/forum.dart.
  ///
  /// In en, this message translates to:
  /// **'No posts yet'**
  String get noPostsYet;

  /// In lib/src/timeline/forum.dart.
  ///
  /// In en, this message translates to:
  /// **'No posts with these tags'**
  String get noPostsWithTheseTags;

  /// In lib/src/timeline/forum.dart.
  ///
  /// In en, this message translates to:
  /// **'Start the first with New post.'**
  String get startTheFirstWithNewPost;

  /// In lib/src/timeline/forum.dart.
  ///
  /// In en, this message translates to:
  /// **'New post'**
  String get newPost;

  /// In lib/src/timeline/forum.dart.
  ///
  /// In en, this message translates to:
  /// **'Sort posts'**
  String get sortPosts;

  /// In lib/src/timeline/forum.dart.
  ///
  /// In en, this message translates to:
  /// **'Latest activity'**
  String get latestActivity;

  /// In lib/src/timeline/forum.dart.
  ///
  /// In en, this message translates to:
  /// **'Newest posts'**
  String get newestPosts;

  /// In lib/src/timeline/forum.dart.
  ///
  /// In en, this message translates to:
  /// **'Edit tags'**
  String get editTags;

  /// In lib/src/timeline/forum.dart.
  ///
  /// In en, this message translates to:
  /// **'New post in {forum}'**
  String newPostIn(String forum);

  /// In lib/src/timeline/forum.dart.
  ///
  /// In en, this message translates to:
  /// **'Title'**
  String get postTitle;

  /// In lib/src/timeline/forum.dart.
  ///
  /// In en, this message translates to:
  /// **'Message'**
  String get postMessage;

  /// In lib/src/timeline/forum.dart.
  ///
  /// In en, this message translates to:
  /// **'Tags'**
  String get tags;

  /// In lib/src/timeline/forum.dart.
  ///
  /// In en, this message translates to:
  /// **'Forum tags'**
  String get forumTags;

  /// In lib/src/timeline/forum.dart.
  ///
  /// In en, this message translates to:
  /// **'Posts can have up to five of these, and the forum can be filtered by them. Renaming one keeps it on its posts.'**
  String get forumTagsExplained;

  /// In lib/src/timeline/forum.dart.
  ///
  /// In en, this message translates to:
  /// **'Tag name'**
  String get tagName;

  /// A message from the core: forum channels (core/crates/miscord-core/src/forum.rs).
  ///
  /// In en, this message translates to:
  /// **'A tag needs a name.'**
  String get coreATagNeedsAName;

  /// A message from the core: forum channels (core/crates/miscord-core/src/forum.rs).
  ///
  /// In en, this message translates to:
  /// **'A post needs a title.'**
  String get coreAPostNeedsATitle;

  /// A message from the core: forum channels (core/crates/miscord-core/src/forum.rs).
  ///
  /// In en, this message translates to:
  /// **'This channel isn\'t a forum.'**
  String get coreThisChannelIsntAForum;

  /// The composer's + menu, and the dialog's title. In lib/src/timeline/checklists.dart.
  ///
  /// In en, this message translates to:
  /// **'Create a checklist'**
  String get createAChecklist;

  /// Label over a new checklist's title field. In lib/src/timeline/checklists.dart.
  ///
  /// In en, this message translates to:
  /// **'TITLE'**
  String get checklistTitle;

  /// Hint in a new checklist's title field. In lib/src/timeline/checklists.dart.
  ///
  /// In en, this message translates to:
  /// **'What\'s it for?'**
  String get whatsItFor;

  /// Label over a new checklist's items. In lib/src/timeline/checklists.dart.
  ///
  /// In en, this message translates to:
  /// **'ITEMS'**
  String get checklistItems;

  /// Hint in a new checklist's item field. In lib/src/timeline/checklists.dart.
  ///
  /// In en, this message translates to:
  /// **'Item {n}'**
  String itemN(int n);

  /// In lib/src/timeline/checklists.dart.
  ///
  /// In en, this message translates to:
  /// **'Add an item'**
  String get addAnItem;

  /// Switch in the new checklist dialog. In lib/src/timeline/checklists.dart.
  ///
  /// In en, this message translates to:
  /// **'Anyone can tick items'**
  String get anyoneCanTickItems;

  /// In lib/src/timeline/checklists.dart.
  ///
  /// In en, this message translates to:
  /// **'Everyone here can tick them off.'**
  String get everyoneHereCanTickThem;

  /// In lib/src/timeline/checklists.dart.
  ///
  /// In en, this message translates to:
  /// **'Only you can tick them off.'**
  String get onlyYouCanTickThem;

  /// In lib/src/timeline/checklists.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t send the checklist: {errorText}'**
  String couldntSendTheChecklist(Object errorText);

  /// Under a checklist's title. In lib/src/timeline/checklists.dart.
  ///
  /// In en, this message translates to:
  /// **'{done} of {total} done'**
  String nOfMDone(int done, int total);

  /// Under a checklist's title. In lib/src/timeline/checklists.dart.
  ///
  /// In en, this message translates to:
  /// **'Anyone can tick'**
  String get anyoneCanTick;

  /// Under a checklist's title: who sent it. In lib/src/timeline/checklists.dart.
  ///
  /// In en, this message translates to:
  /// **'Only {name} can tick'**
  String onlyXCanTick(String name);

  /// A message from the core: checklists (core/crates/miscord-core/src/checklists.rs).
  ///
  /// In en, this message translates to:
  /// **'A checklist needs a title.'**
  String get coreAChecklistNeedsATitle;

  /// A message from the core: checklists (core/crates/miscord-core/src/checklists.rs).
  ///
  /// In en, this message translates to:
  /// **'A checklist needs an item.'**
  String get coreAChecklistNeedsAnItem;

  /// A message from the core: checklists (core/crates/miscord-core/src/checklists.rs).
  ///
  /// In en, this message translates to:
  /// **'That message isn\'t a checklist.'**
  String get coreThatMessageIsntAChecklist;

  /// A message from the core: a scanned code that isn't another device asking to sign in (core/crates/miscord-core/src/auth.rs).
  ///
  /// In en, this message translates to:
  /// **'That isn\'t a code for signing a new device in.'**
  String get coreNotADeviceCode;

  /// A message from the core: signing in with a QR code on a server that doesn't support it, such as matrix.org (core/crates/miscord-core/src/auth.rs).
  ///
  /// In en, this message translates to:
  /// **'This server doesn\'t offer signing in with a QR code. Sign in in the browser instead.'**
  String get coreNoQrSignIn;

  /// A message from the core: a shared location whose latitude or longitude is out of range (core/crates/miscord-core/src/session.rs).
  ///
  /// In en, this message translates to:
  /// **'That isn\'t a place on Earth.'**
  String get coreNotAPlace;

  /// A message from the core: checklists (core/crates/miscord-core/src/checklists.rs).
  ///
  /// In en, this message translates to:
  /// **'Only who sent this checklist can tick it.'**
  String get coreOnlyWhoSentThisChecklistCanTickIt;

  /// A message header piece: the label someone put on themselves in a server. In lib/src/message_header.dart.
  ///
  /// In en, this message translates to:
  /// **'Their label in the server'**
  String get theirLabelInTheServer;

  /// Hint in the server profile's label field. In lib/src/widgets/server_profile.dart.
  ///
  /// In en, this message translates to:
  /// **'A few words beside your name here, like “GM” or “EU”'**
  String get aFewWordsBesideYourName;

  /// Over the server profile's label field. In lib/src/widgets/server_profile.dart.
  ///
  /// In en, this message translates to:
  /// **'Label'**
  String get yourLabel;

  /// About the message header's label piece. In lib/src/screens/message_header_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'A few words they put beside their name in the server'**
  String get aFewWordsTheyPutBesideTheir;

  /// A kind of channel, in Create channel. In lib/src/widgets/server_setup.dart.
  ///
  /// In en, this message translates to:
  /// **'Docs'**
  String get docs;

  /// About docs channels, in Create channel. In lib/src/widgets/server_setup.dart.
  ///
  /// In en, this message translates to:
  /// **'Pages in Markdown for rules, guides and FAQs'**
  String get pagesInMarkdownForRulesGuides;

  /// In lib/src/timeline/docs.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save the page: {errorText}'**
  String couldntSaveThePage(Object errorText);

  /// In lib/src/timeline/docs.dart.
  ///
  /// In en, this message translates to:
  /// **'Delete “{title}”?'**
  String deletePage(String title);

  /// In lib/src/timeline/docs.dart.
  ///
  /// In en, this message translates to:
  /// **'Everyone here loses this page. It can\'t be brought back.'**
  String get everyoneHereLosesThisPage;

  /// The button that deletes a page. In lib/src/timeline/docs.dart.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get deletePageAction;

  /// In lib/src/timeline/docs.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load the pages.'**
  String get couldntLoadThePages;

  /// In lib/src/timeline/docs.dart.
  ///
  /// In en, this message translates to:
  /// **'Pages'**
  String get pages;

  /// In lib/src/timeline/docs.dart.
  ///
  /// In en, this message translates to:
  /// **'New page'**
  String get newPage;

  /// In lib/src/timeline/docs.dart.
  ///
  /// In en, this message translates to:
  /// **'No pages yet.'**
  String get noPagesYet;

  /// In lib/src/timeline/docs.dart.
  ///
  /// In en, this message translates to:
  /// **'No pages yet. Write the first with +.'**
  String get noPagesYetWriteTheFirst;

  /// In a page's menu. In lib/src/timeline/docs.dart.
  ///
  /// In en, this message translates to:
  /// **'Delete page'**
  String get deletePage2;

  /// Under a page's title; {when} is how long ago. In lib/src/timeline/docs.dart.
  ///
  /// In en, this message translates to:
  /// **'Edited by {name} · {when}'**
  String editedByXAgo(String name, String when);

  /// In lib/src/timeline/docs.dart.
  ///
  /// In en, this message translates to:
  /// **'Page title'**
  String get pageTitle;

  /// The editor's writing tab. In lib/src/timeline/docs.dart.
  ///
  /// In en, this message translates to:
  /// **'Write'**
  String get write;

  /// The editor's preview tab. In lib/src/timeline/docs.dart.
  ///
  /// In en, this message translates to:
  /// **'Preview'**
  String get previewTab;

  /// In lib/src/timeline/docs.dart.
  ///
  /// In en, this message translates to:
  /// **'Write in Markdown: # headings, **bold**, - lists, [links](https://…)'**
  String get writeInMarkdown;

  /// In lib/src/timeline/docs.dart.
  ///
  /// In en, this message translates to:
  /// **'Pages aren\'t end-to-end encrypted, like a channel\'s name and topic.'**
  String get pagesArentEndToEndEncrypted;

  /// A message from the core: docs channels (core/crates/miscord-core/src/docs.rs).
  ///
  /// In en, this message translates to:
  /// **'A page needs a title.'**
  String get coreAPageNeedsATitle;

  /// A message from the core: docs channels (core/crates/miscord-core/src/docs.rs).
  ///
  /// In en, this message translates to:
  /// **'That page is too long.'**
  String get coreThatPageIsTooLong;

  /// A message from the core: docs channels (core/crates/miscord-core/src/docs.rs).
  ///
  /// In en, this message translates to:
  /// **'You can\'t edit this channel\'s pages.'**
  String get coreYouCantEditThisChannelsPages;

  /// In lib/src/screens/insights_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Server insights'**
  String get serverInsights;

  /// Under Server insights in server settings. In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Joins, leaves and talk over the last 30 days'**
  String get whatsHappeningHereOver30Days;

  /// In lib/src/screens/insights_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Count again'**
  String get countAgain;

  /// In lib/src/screens/insights_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t count them: {errorText}'**
  String couldntCountThem(Object errorText);

  /// In lib/src/screens/insights_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Reading the last 30 days…'**
  String get readingTheLast30Days;

  /// In lib/src/screens/insights_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'The last 30 days, counted from the history this device can read. Counts only: what anyone said isn\'t looked at.'**
  String get theLast30DaysCountsOnly;

  /// In lib/src/screens/insights_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Some channels have more history than was read, so their counts are low.'**
  String get someChannelsHaveMoreHistory;

  /// How many different people wrote. In lib/src/screens/insights_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Talked this week'**
  String get talkedThisWeek;

  /// In lib/src/screens/insights_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Talked in 30 days'**
  String get talkedIn30Days;

  /// People who joined the server. In lib/src/screens/insights_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Joined'**
  String get insightsJoined;

  /// People who left the server. In lib/src/screens/insights_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Left'**
  String get insightsLeft;

  /// In lib/src/screens/insights_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Messages each day'**
  String get messagesEachDay;

  /// In lib/src/screens/insights_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 message} other{{count} messages}} on {day}'**
  String nMessagesOn(int count, String day);

  /// In lib/src/screens/insights_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Joins and leaves'**
  String get joinsAndLeaves;

  /// In lib/src/screens/insights_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'{joined} joined, {left} left on {day}'**
  String joinedLeftOn(int joined, int left, String day);

  /// In lib/src/screens/insights_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Busiest hours'**
  String get busiestHours;

  /// In lib/src/screens/insights_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Busiest around {time}, your time'**
  String busiestAroundX(String time);

  /// In lib/src/screens/insights_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 message} other{{count} messages}} around {time}'**
  String nMessagesAround(int count, String time);

  /// In lib/src/screens/insights_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Busiest channels'**
  String get busiestChannels;

  /// In lib/src/screens/insights_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Nobody has talked in the last 30 days.'**
  String get nobodyHasTalkedYet;

  /// In lib/src/screens/insights_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'{messages, plural, =1{1 message} other{{messages} messages}} from {people, plural, =1{1 person} other{{people} people}}'**
  String nMessagesFromNPeople(int messages, int people);

  /// A workflow that reposts another server's channel. In lib/src/widgets/workflows.dart.
  ///
  /// In en, this message translates to:
  /// **'Following {source}'**
  String workflowFollowing(String source);

  /// In lib/src/widgets/workflows.dart.
  ///
  /// In en, this message translates to:
  /// **'Each new message in {source} is posted here too, marked with where it\'s from.'**
  String workflowFollowExplained(String source);

  /// Button that follows another server's announcement channel. In lib/src/widgets/follow_channel.dart.
  ///
  /// In en, this message translates to:
  /// **'Follow'**
  String get follow;

  /// Tooltip of the header button on an announcement channel.
  ///
  /// In en, this message translates to:
  /// **'Follow this channel in your server'**
  String get followChannel;

  /// In lib/src/widgets/follow_channel.dart.
  ///
  /// In en, this message translates to:
  /// **'Follow {source}'**
  String followChannelTitle(String source);

  /// In lib/src/widgets/follow_channel.dart.
  ///
  /// In en, this message translates to:
  /// **'Each new announcement here is posted in a channel of your server too, saying where it\'s from. Your server\'s Workflows bot posts them; it reads this channel, so it can\'t be encrypted.'**
  String get followChannelExplained;

  /// In lib/src/widgets/follow_channel.dart.
  ///
  /// In en, this message translates to:
  /// **'You don\'t run a server to follow it in.'**
  String get followChannelNoServers;

  /// In lib/src/widgets/follow_channel.dart.
  ///
  /// In en, this message translates to:
  /// **'Server'**
  String get followChannelServer;

  /// In lib/src/widgets/follow_channel.dart.
  ///
  /// In en, this message translates to:
  /// **'Post in'**
  String get followChannelPostIn;

  /// Toast after following.
  ///
  /// In en, this message translates to:
  /// **'Following {source}. Change or stop it in the server\'s Workflows.'**
  String followingChannelDone(String source);

  /// An error from the core, shown as it is
  ///
  /// In en, this message translates to:
  /// **'Pick a channel to follow.'**
  String get corePickAChannelToFollow;

  /// An error from the core, shown as it is
  ///
  /// In en, this message translates to:
  /// **'This channel is encrypted, so it can\'t be followed.'**
  String get coreThisChannelIsEncryptedSoIt;

  /// An error from the core, shown as it is
  ///
  /// In en, this message translates to:
  /// **'Your homeserver has no hookshot for webhooks and feeds.'**
  String get coreNoHookshot;

  /// An error from the core, shown as it is
  ///
  /// In en, this message translates to:
  /// **'Hookshot didn\'t join the channel.'**
  String get coreHookshotDidntJoin;

  /// An error from the core, shown as it is
  ///
  /// In en, this message translates to:
  /// **'Hookshot isn\'t in this channel.'**
  String get coreHookshotNotInChannel;

  /// An error from the core, shown as it is
  ///
  /// In en, this message translates to:
  /// **'A webhook\'s name needs at least 3 characters.'**
  String get coreWebhookNameTooShort;

  /// An error from the core, shown as it is
  ///
  /// In en, this message translates to:
  /// **'A webhook\'s name can be at most 64 characters.'**
  String get coreWebhookNameTooLong;

  /// An error from the core, shown as it is
  ///
  /// In en, this message translates to:
  /// **'A feed\'s address starts with https://.'**
  String get coreFeedNeedsHttps;

  /// An error from the core, shown as it is
  ///
  /// In en, this message translates to:
  /// **'Pick which game the server is for.'**
  String get coreGameServerPickGame;

  /// An error from the core, shown as it is
  ///
  /// In en, this message translates to:
  /// **'A game server\'s address is its host, and its port if it isn\'t the usual one.'**
  String get coreGameServerAddress;

  /// An error from the core, shown as it is
  ///
  /// In en, this message translates to:
  /// **'Your homeserver has no Workflows bot to repost with.'**
  String get coreYourHomeserverHasNoWorkflowsBot;

  /// An error from the core, shown as it is
  ///
  /// In en, this message translates to:
  /// **'Only invited people can join this channel, so it can\'t be followed.'**
  String get coreOnlyInvitedPeopleCanJoinThis;

  /// Tooltip of the label beside a name on a profile card. In lib/src/widgets/profile_card.dart.
  ///
  /// In en, this message translates to:
  /// **'Their own label in this server, not a role'**
  String get labelInThisServer;

  /// The composer's + menu, and the dialog's title. In lib/src/timeline/lfg.dart.
  ///
  /// In en, this message translates to:
  /// **'Looking for group'**
  String get lookingForGroup;

  /// Label over the game field. In lib/src/timeline/lfg.dart.
  ///
  /// In en, this message translates to:
  /// **'GAME'**
  String get lfgGame;

  /// Hint in the game field. In lib/src/timeline/lfg.dart.
  ///
  /// In en, this message translates to:
  /// **'What are you playing?'**
  String get lfgGameHint;

  /// Label over how many players. In lib/src/timeline/lfg.dart.
  ///
  /// In en, this message translates to:
  /// **'PLAYERS'**
  String get lfgPlayers;

  /// How many players the group wants. In lib/src/timeline/lfg.dart.
  ///
  /// In en, this message translates to:
  /// **'{count} players, you included'**
  String lfgPlayersIncludingYou(int count);

  /// Label over when it starts. In lib/src/timeline/lfg.dart.
  ///
  /// In en, this message translates to:
  /// **'WHEN'**
  String get lfgWhen;

  /// Choice: the group has no start time. In lib/src/timeline/lfg.dart.
  ///
  /// In en, this message translates to:
  /// **'No set time'**
  String get lfgWhenever;

  /// Button to choose when it starts. In lib/src/timeline/lfg.dart.
  ///
  /// In en, this message translates to:
  /// **'Pick a time…'**
  String get lfgPickATime;

  /// Label over the note field. In lib/src/timeline/lfg.dart.
  ///
  /// In en, this message translates to:
  /// **'NOTE'**
  String get lfgNote;

  /// Hint in the note field. In lib/src/timeline/lfg.dart.
  ///
  /// In en, this message translates to:
  /// **'Anything people should know (optional)'**
  String get lfgNoteHint;

  /// When posting fails. In lib/src/timeline/lfg.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t post it: {error}'**
  String couldntPostTheGroup(String error);

  /// How many are in, on the card. In lib/src/timeline/lfg.dart.
  ///
  /// In en, this message translates to:
  /// **'{count} of {total}'**
  String lfgNOfM(int count, int total);

  /// On the card when every seat is taken. In lib/src/timeline/lfg.dart.
  ///
  /// In en, this message translates to:
  /// **'Full'**
  String get lfgFull;

  /// On the card once the group is over. In lib/src/timeline/lfg.dart.
  ///
  /// In en, this message translates to:
  /// **'Over'**
  String get lfgOver;

  /// Button on the card. In lib/src/timeline/lfg.dart.
  ///
  /// In en, this message translates to:
  /// **'Join'**
  String get lfgJoin;

  /// Button on the card. In lib/src/timeline/lfg.dart.
  ///
  /// In en, this message translates to:
  /// **'Leave'**
  String get lfgLeave;

  /// Button on a full group. In lib/src/timeline/lfg.dart.
  ///
  /// In en, this message translates to:
  /// **'Join the waitlist'**
  String get lfgJoinWaitlist;

  /// Who joined once it was full. In lib/src/timeline/lfg.dart.
  ///
  /// In en, this message translates to:
  /// **'Waiting: {names}'**
  String lfgWaiting(String names);

  /// On the card, for whoever posted it. In lib/src/timeline/lfg.dart.
  ///
  /// In en, this message translates to:
  /// **'You posted this, so you\'re in'**
  String get lfgYouPosted;

  /// A message from the core: looking for group (core/crates/miscord-core/src/lfg.rs).
  ///
  /// In en, this message translates to:
  /// **'Say which game.'**
  String get coreSayWhichGame;

  /// A message from the core: looking for group (core/crates/miscord-core/src/lfg.rs).
  ///
  /// In en, this message translates to:
  /// **'That time isn\'t one.'**
  String get coreThatTimeIsntOne;

  /// A message from the core: looking for group (core/crates/miscord-core/src/lfg.rs).
  ///
  /// In en, this message translates to:
  /// **'That message isn\'t looking for a group.'**
  String get coreThatMessageIsntLookingForAGroup;

  /// A message from the core: looking for group (core/crates/miscord-core/src/lfg.rs).
  ///
  /// In en, this message translates to:
  /// **'You posted this group, so you\'re in it.'**
  String get coreYouPostedThisGroupSoYoureInIt;

  /// A message from the core: looking for group (core/crates/miscord-core/src/lfg.rs).
  ///
  /// In en, this message translates to:
  /// **'This group is over.'**
  String get coreThisGroupIsOver;

  /// Activity settings: the switch for the Live mark. In lib/src/widgets/activity_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Live while OBS streams'**
  String get liveWhileObsStreams;

  /// Under the switch. In lib/src/widgets/activity_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'A red LIVE by your name while OBS on this computer is streaming. Turn on its WebSocket server in OBS: Tools → WebSocket Server Settings.'**
  String get liveWhileObsStreamsExplained;

  /// OBS status line. In lib/src/widgets/activity_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'OBS is streaming: you\'re shown as live'**
  String get obsLive;

  /// OBS status line. In lib/src/widgets/activity_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Connected to OBS; not streaming'**
  String get obsConnected;

  /// OBS status line. In lib/src/widgets/activity_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'OBS\'s WebSocket server has a password: enter it below'**
  String get obsNeedsPassword;

  /// OBS status line. In lib/src/widgets/activity_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'OBS refused the password'**
  String get obsWrongPassword;

  /// OBS status line. In lib/src/widgets/activity_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'OBS isn\'t answering: is it open, with its WebSocket server on (port 4455)?'**
  String get obsNotFound;

  /// Label of the stream link field. In lib/src/widgets/activity_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Where your stream is watched (optional)'**
  String get whereYourStreamIsWatched;

  /// Label of the password field. In lib/src/widgets/activity_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'OBS WebSocket password'**
  String get obsPassword;

  /// Helper text once a password is kept. In lib/src/widgets/activity_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Set, and kept on this computer only'**
  String get obsPasswordSet;

  /// Helper text before a password is set. In lib/src/widgets/activity_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Kept on this computer only, never in your account'**
  String get obsPasswordKeptHere;

  /// A line saying someone is streaming. In lib/src/widgets/playing_now.dart.
  ///
  /// In en, this message translates to:
  /// **'Live'**
  String get liveNow;

  /// Heading over it on a profile card. In lib/src/widgets/playing_now.dart.
  ///
  /// In en, this message translates to:
  /// **'LIVE'**
  String get liveHeading;

  /// The small red mark beside a name in the member list. In lib/src/widgets/playing_now.dart.
  ///
  /// In en, this message translates to:
  /// **'LIVE'**
  String get liveMark;

  /// Tooltip of the LIVE mark. In lib/src/widgets/playing_now.dart.
  ///
  /// In en, this message translates to:
  /// **'Streaming now'**
  String get streamingNow;

  /// Button opening their stream. In lib/src/widgets/playing_now.dart.
  ///
  /// In en, this message translates to:
  /// **'Watch'**
  String get watchStream;

  /// A kind of workflow: a post when a stream goes live. In lib/src/widgets/workflows.dart.
  ///
  /// In en, this message translates to:
  /// **'Live alert'**
  String get workflowWhenLive;

  /// A live alert in the workflow list. In lib/src/widgets/workflows.dart.
  ///
  /// In en, this message translates to:
  /// **'When {who} goes live on {platform}'**
  String workflowLive(String who, String platform);

  /// In the editor. In lib/src/widgets/workflows.dart.
  ///
  /// In en, this message translates to:
  /// **'A post each time the channel goes live, once a stream. It needs keys of your own for Twitch or YouTube, given to the Workflows bot under Live alert keys.'**
  String get workflowLiveExplained;

  /// The streamer's channel field. In lib/src/widgets/workflows.dart.
  ///
  /// In en, this message translates to:
  /// **'Channel'**
  String get liveChannel;

  /// Helper under it for Twitch. In lib/src/widgets/workflows.dart.
  ///
  /// In en, this message translates to:
  /// **'Their Twitch name, or their channel\'s address'**
  String get liveChannelHintTwitch;

  /// Helper under it for YouTube. In lib/src/widgets/workflows.dart.
  ///
  /// In en, this message translates to:
  /// **'Their @handle or channel ID (UC…), or their channel\'s address'**
  String get liveChannelHintYoutube;

  /// The name field. In lib/src/widgets/workflows.dart.
  ///
  /// In en, this message translates to:
  /// **'What to call them (optional)'**
  String get liveName;

  /// Helper under the post text for a live alert. The placeholders are shown as written. In lib/src/widgets/workflows.dart.
  ///
  /// In en, this message translates to:
  /// **'Empty for \"🔴 Name is live: title\" and the link. {name}, {title}, {game} and {url} are filled in.'**
  String workflowPostHintLive(
    String name,
    String title,
    String game,
    String url,
  );

  /// Button and dialog title. In lib/src/widgets/workflows.dart.
  ///
  /// In en, this message translates to:
  /// **'Live alert keys'**
  String get liveAlertKeys;

  /// In the keys dialog. In lib/src/widgets/workflows.dart.
  ///
  /// In en, this message translates to:
  /// **'Live alerts need keys of your own: a Twitch application\'s client ID and secret (dev.twitch.tv/console), and a YouTube Data API key (console.cloud.google.com). They\'re sent to this server\'s Workflows bot alone and kept there, not in the server, so members can\'t read them, and they\'re never shown again here.'**
  String get liveAlertKeysExplained;

  /// A platform's keys are with the bot. In lib/src/widgets/workflows.dart.
  ///
  /// In en, this message translates to:
  /// **'Set'**
  String get keysSet;

  /// No keys yet. In lib/src/widgets/workflows.dart.
  ///
  /// In en, this message translates to:
  /// **'Not set'**
  String get keysNotSet;

  /// Button: the bot forgets the keys. In lib/src/widgets/workflows.dart.
  ///
  /// In en, this message translates to:
  /// **'Forget'**
  String get forgetKeys;

  /// Twitch field. In lib/src/widgets/workflows.dart.
  ///
  /// In en, this message translates to:
  /// **'Client ID'**
  String get twitchClientId;

  /// Twitch field. In lib/src/widgets/workflows.dart.
  ///
  /// In en, this message translates to:
  /// **'Client secret'**
  String get twitchClientSecret;

  /// YouTube field. In lib/src/widgets/workflows.dart.
  ///
  /// In en, this message translates to:
  /// **'API key'**
  String get youtubeApiKey;

  /// A message from the core: workflows (core/crates/miscord-core/src/workflows.rs).
  ///
  /// In en, this message translates to:
  /// **'Pick Twitch or YouTube.'**
  String get corePickTwitchOrYoutube;

  /// A message from the core: workflows (core/crates/miscord-core/src/workflows.rs).
  ///
  /// In en, this message translates to:
  /// **'A channel is its Twitch name, or its YouTube @handle or channel ID, or its address.'**
  String get coreLiveChannel;

  /// A message from the core: workflow keys (core/crates/miscord-core/src/workflow_keys.rs).
  ///
  /// In en, this message translates to:
  /// **'This server\'s box has no Workflows bot to give keys to.'**
  String get coreNoWorkflowsBotForKeys;

  /// A message from the core: workflow keys (core/crates/miscord-core/src/workflow_keys.rs).
  ///
  /// In en, this message translates to:
  /// **'The Workflows bot isn\'t at a safe address.'**
  String get coreWorkflowsBotUnsafe;

  /// A message from the core: workflow keys (core/crates/miscord-core/src/workflow_keys.rs).
  ///
  /// In en, this message translates to:
  /// **'Only those who can change the server\'s workflows can give it keys.'**
  String get coreOnlyAdminsGiveKeys;

  /// Button under a voice message, and the label of the text it makes. In lib/src/timeline/transcripts.dart.
  ///
  /// In en, this message translates to:
  /// **'Transcript'**
  String get transcript;

  /// While a transcript is being made. In lib/src/timeline/transcripts.dart.
  ///
  /// In en, this message translates to:
  /// **'Listening…'**
  String get transcriptListening;

  /// A transcript that found no speech. In lib/src/timeline/transcripts.dart.
  ///
  /// In en, this message translates to:
  /// **'No words heard'**
  String get transcriptNothingHeard;

  /// Dialog title. In lib/src/timeline/transcripts.dart.
  ///
  /// In en, this message translates to:
  /// **'Transcripts on this device'**
  String get transcriptModelTitle;

  /// Asking before the model download. In lib/src/timeline/transcripts.dart.
  ///
  /// In en, this message translates to:
  /// **'Transcripts are made on this device, so voice messages are never sent anywhere to be heard, encrypted ones included. That needs a speech model of {size}, fetched once from Hugging Face and kept for every account here. Fetch it now?'**
  String transcriptModelAsk(String size);

  /// Button: download the model. In lib/src/timeline/transcripts.dart.
  ///
  /// In en, this message translates to:
  /// **'Fetch it'**
  String get transcriptModelFetch;

  /// While it downloads. In lib/src/timeline/transcripts.dart.
  ///
  /// In en, this message translates to:
  /// **'Fetching the speech model…'**
  String get transcriptModelFetching;

  /// Settings heading. In lib/src/timeline/transcripts.dart.
  ///
  /// In en, this message translates to:
  /// **'Voice message transcripts'**
  String get voiceTranscripts;

  /// Settings explanation. In lib/src/timeline/transcripts.dart.
  ///
  /// In en, this message translates to:
  /// **'Transcript under a voice message writes out what it says, made on this device by a small speech model (OpenAI\'s Whisper): nothing is sent anywhere to be heard. Transcripts are kept with your other messages here.'**
  String get voiceTranscriptsAbout;

  /// Status. In lib/src/timeline/transcripts.dart.
  ///
  /// In en, this message translates to:
  /// **'The speech model is on this device ({size}).'**
  String transcriptModelHere(String size);

  /// Status. In lib/src/timeline/transcripts.dart.
  ///
  /// In en, this message translates to:
  /// **'The speech model isn\'t here yet ({size}); it\'s fetched the first time you ask for a transcript.'**
  String transcriptModelNotHere(String size);

  /// Button: delete the model. In lib/src/timeline/transcripts.dart.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get deleteModel;

  /// A message from the core: transcripts (core/crates/miscord-core/src/transcripts.rs).
  ///
  /// In en, this message translates to:
  /// **'The transcript model isn\'t on this device yet.'**
  String get coreTranscriptModelMissing;

  /// Heading for accounts on other sites (Steam, Twitch…) on the profile card and in the profile editor, in capitals like the others there; Discord's word. In lib/src/connections.dart.
  ///
  /// In en, this message translates to:
  /// **'CONNECTIONS'**
  String get connections;

  /// Hint beside the heading in the profile editor. In lib/src/connections.dart.
  ///
  /// In en, this message translates to:
  /// **'Steam, Twitch, GitHub and more'**
  String get connectionsHint;

  /// Tooltip on a ✓ connection. In lib/src/connections.dart.
  ///
  /// In en, this message translates to:
  /// **'This {site} account says it\'s this Matrix account'**
  String linkedAccountLinksBack(String site);

  /// Hint for typing a Steam account. In lib/src/connections.dart.
  ///
  /// In en, this message translates to:
  /// **'Profile name or address'**
  String get linkedAccountHintSteam;

  /// Hint for typing a Twitch or GitHub account. In lib/src/connections.dart.
  ///
  /// In en, this message translates to:
  /// **'Name or address'**
  String get linkedAccountHintName;

  /// Error adding the same account twice. In lib/src/connections.dart.
  ///
  /// In en, this message translates to:
  /// **'That one\'s already on your profile.'**
  String get linkedAccountAlready;

  /// Tooltip on removing a connection. In lib/src/connections.dart.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get removeLinkedAccount;

  /// Tooltip on adding a connection. In lib/src/connections.dart.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get addLinkedAccount;

  /// Explanation under the editor. In lib/src/connections.dart.
  ///
  /// In en, this message translates to:
  /// **'Anyone can say any account is theirs, so cards show a ✓ only where the account says so back: put your Matrix ID in your GitHub, Mastodon, Bluesky or Steam profile, or a rel=\"me\" link to it on your website. Twitch and YouTube can\'t be checked.'**
  String get linkedAccountsHowToCheck;

  /// Privacy setting title. In lib/src/connections.dart.
  ///
  /// In en, this message translates to:
  /// **'Check connections'**
  String get checkLinkedAccounts;

  /// Privacy setting explanation. In lib/src/connections.dart.
  ///
  /// In en, this message translates to:
  /// **'A ✓ on a profile\'s GitHub, Mastodon, Bluesky, Steam or website when it links back. Opening a card that has them asks those sites from this device.'**
  String get checkLinkedAccountsDetail;

  /// Channel setting label. In lib/src/screens/room_settings.dart.
  ///
  /// In en, this message translates to:
  /// **'Disappearing messages'**
  String get disappearingMessages;

  /// Under the channel's disappearing messages setting.
  ///
  /// In en, this message translates to:
  /// **'New messages here are deleted for everyone this long after they\'re sent. Others\' apps, screenshots and copies can still keep them, and pictures stay on the server until its admin clears them.'**
  String get disappearingMessagesAbout;

  /// Disappearing messages timer: none.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get disappearingOff;

  /// Disappearing messages timer.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 minute} other{{count} minutes}}'**
  String disappearingMinutes(int count);

  /// Disappearing messages timer.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 hour} other{{count} hours}}'**
  String disappearingHours(int count);

  /// Disappearing messages timer.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 day} other{{count} days}}'**
  String disappearingDays(int count);

  /// Disappearing messages timer.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 week} other{{count} weeks}}'**
  String disappearingWeeks(int count);

  /// Tooltip on a disappearing message's timer.
  ///
  /// In en, this message translates to:
  /// **'Disappears {when}'**
  String disappearsAt(String when);

  /// Above the message box in a channel with a timer.
  ///
  /// In en, this message translates to:
  /// **'Messages here disappear after {after}'**
  String messagesDisappearAfter(String after);

  /// Upload preview toggle: the picture or video opens once for each person.
  ///
  /// In en, this message translates to:
  /// **'View once'**
  String get viewOnce;

  /// Tooltip on the view-once toggle.
  ///
  /// In en, this message translates to:
  /// **'Opens once for each person, then goes. They can still take a screenshot or a photo of their screen.'**
  String get viewOnceAbout;

  /// A view-once picture not yet opened.
  ///
  /// In en, this message translates to:
  /// **'Photo · view once'**
  String get viewOncePhoto;

  /// A view-once video not yet opened.
  ///
  /// In en, this message translates to:
  /// **'Video · view once'**
  String get viewOnceVideo;

  /// Our own view-once picture.
  ///
  /// In en, this message translates to:
  /// **'You sent a view-once photo'**
  String get viewOncePhotoSent;

  /// Our own view-once video.
  ///
  /// In en, this message translates to:
  /// **'You sent a view-once video'**
  String get viewOnceVideoSent;

  /// A view-once picture or video already opened.
  ///
  /// In en, this message translates to:
  /// **'Opened'**
  String get viewOnceOpened;

  /// Error from the core.
  ///
  /// In en, this message translates to:
  /// **'That isn\'t one of the timers.'**
  String get coreNotATimer;

  /// A bot's button copies the text shown, after asking
  ///
  /// In en, this message translates to:
  /// **'Copy this?'**
  String get promptCopyTitle;

  /// Under a bot command's argument box left empty that the command needs
  ///
  /// In en, this message translates to:
  /// **'Needed'**
  String get commandArgumentNeeded;

  /// Under a bot command's argument box that needs a whole number
  ///
  /// In en, this message translates to:
  /// **'A whole number'**
  String get commandArgumentNumber;

  /// Hint in a bot command's box for a room
  ///
  /// In en, this message translates to:
  /// **'A room link or !id:server'**
  String get commandArgumentRoomHint;

  /// Hint in a bot command's box for a message
  ///
  /// In en, this message translates to:
  /// **'A link to a message'**
  String get commandArgumentMessageHint;

  /// Hint in a bot command's box that takes several values
  ///
  /// In en, this message translates to:
  /// **'several, with spaces between'**
  String get commandArgumentSeveral;

  /// The menu choice for leaving an optional bot command argument out
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get commandArgumentNone;

  /// Answer yes, as in a bot command's yes-or-no argument
  ///
  /// In en, this message translates to:
  /// **'Yes'**
  String get yes;

  /// Answer no, as in a bot command's yes-or-no argument
  ///
  /// In en, this message translates to:
  /// **'No'**
  String get no;

  /// Button under a checklist its sender sent, to add an item to its end
  ///
  /// In en, this message translates to:
  /// **'Add an item'**
  String get checklistAddItem;

  /// Hint in the box for an item to add to a checklist
  ///
  /// In en, this message translates to:
  /// **'New item'**
  String get checklistNewItem;

  /// Error: someone else tried to add to a checklist
  ///
  /// In en, this message translates to:
  /// **'Only who sent this checklist can add to it.'**
  String get coreOnlySenderAddsToChecklist;

  /// Menu item and picker title: move one time of a repeating event to another day or hour
  ///
  /// In en, this message translates to:
  /// **'Move this time'**
  String get moveThisTime;

  /// Answer going or interested for every time a repeating event is on
  ///
  /// In en, this message translates to:
  /// **'Every time'**
  String get everyTime;

  /// Answer going or interested for one time of a repeating event only; day is a date
  ///
  /// In en, this message translates to:
  /// **'Just {day}'**
  String justOn(String day);

  /// Button in the event editor: choose a picture shown at the top of the event
  ///
  /// In en, this message translates to:
  /// **'Add a cover picture'**
  String get addACover;

  /// Tooltip: choose another cover picture for the event
  ///
  /// In en, this message translates to:
  /// **'Change the cover'**
  String get changeTheCover;

  /// Tooltip: take the event's cover picture off
  ///
  /// In en, this message translates to:
  /// **'Remove the cover'**
  String get removeTheCover;

  /// Menu item: subscribe a calendar app to the events of every server
  ///
  /// In en, this message translates to:
  /// **'Every server\'s events'**
  String get everyServersEvents;

  /// Menu item: subscribe a calendar app to only the events you said you're going to or interested in
  ///
  /// In en, this message translates to:
  /// **'Just what I\'m going to'**
  String get justWhatImGoingTo;

  /// Explains a calendar feed of every server's events
  ///
  /// In en, this message translates to:
  /// **'Your calendar app shows the events of every server you\'re in, ones you join later too, and keeps them up to date: new ones, changes and cancellations show up there by themselves, within a few hours.'**
  String get feedOfEveryServer;

  /// Explains a calendar feed of the events you're going to
  ///
  /// In en, this message translates to:
  /// **'Your calendar app shows the events you\'ve said you\'re going to or interested in, from every server you\'re in, and keeps them up to date within a few hours.'**
  String get feedOfWhatYoureGoingTo;

  /// Said after stopping a calendar feed of many servers' events
  ///
  /// In en, this message translates to:
  /// **'The feed is stopped. Calendars subscribed to it stop getting your events.'**
  String get feedStoppedYourEvents;

  /// Tooltip: lay a forum out as a grid of its posts' pictures, for everyone
  ///
  /// In en, this message translates to:
  /// **'Show as a gallery'**
  String get showAsAGallery;

  /// Tooltip: lay a forum out as a list of its posts, for everyone
  ///
  /// In en, this message translates to:
  /// **'Show as a list'**
  String get showAsAList;

  /// Button in the new forum post dialog: attach a picture to the post
  ///
  /// In en, this message translates to:
  /// **'Add a picture'**
  String get addAPicture;

  /// Tooltip: take the picture off a new forum post
  ///
  /// In en, this message translates to:
  /// **'Remove the picture'**
  String get removeThePicture;

  /// Channel menu item: make a text channel a forum, its messages so far each a post
  ///
  /// In en, this message translates to:
  /// **'Turn into a forum'**
  String get turnIntoForum;

  /// Asked before turning a text channel into a forum; name is the channel's
  ///
  /// In en, this message translates to:
  /// **'{name} becomes a forum: new messages start posts, each a thread with a title. Messages already there show as posts too. Members can\'t post in it as a channel any more.'**
  String turnIntoForumExplain(String name);

  /// Error turning a channel into a forum
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t make it a forum: {error}'**
  String couldntTurnIntoForum(String error);

  /// Under the app icon picker on iOS.
  ///
  /// In en, this message translates to:
  /// **'iOS tells you when the icon changes.'**
  String get iosSaysWhenTheIconChanges;

  /// Under the app icon picker on macOS: the picked icon only shows in the Dock while the app runs.
  ///
  /// In en, this message translates to:
  /// **'The Dock shows it while Miscord is open.'**
  String get theDockShowsItWhileMiscordIsOpen;

  /// Under the app icon picker on Windows.
  ///
  /// In en, this message translates to:
  /// **'A pinned taskbar button can keep the old icon until you next sign in to Windows.'**
  String get pinnedTaskbarButtonsKeepTheirIcon;

  /// In lib/src/widgets/call_stage.dart, for stage channels.
  ///
  /// In en, this message translates to:
  /// **'Audience — {count}'**
  String stageAudience(int count);

  /// In lib/src/widgets/call_stage.dart, for stage channels.
  ///
  /// In en, this message translates to:
  /// **'Speakers'**
  String get stageSpeakers;

  /// In lib/src/widgets/call_stage.dart, for stage channels.
  ///
  /// In en, this message translates to:
  /// **'Invite to speak'**
  String get inviteToSpeak;

  /// In lib/src/widgets/call_stage.dart, for stage channels.
  ///
  /// In en, this message translates to:
  /// **'Move to audience'**
  String get moveToAudience;

  /// In lib/src/widgets/call_stage.dart, for stage channels.
  ///
  /// In en, this message translates to:
  /// **'Ask to speak'**
  String get askToSpeak;

  /// In lib/src/widgets/call_stage.dart, for stage channels.
  ///
  /// In en, this message translates to:
  /// **'Stop asking to speak'**
  String get stopAskingToSpeak;

  /// In lib/src/widgets/call_stage.dart, for stage channels.
  ///
  /// In en, this message translates to:
  /// **'You\'re in the audience. Raise your hand to ask to speak.'**
  String get youreInTheAudience;

  /// In lib/src/widgets/call_stage.dart, for stage channels.
  ///
  /// In en, this message translates to:
  /// **'Speak'**
  String get speakOnStage;

  /// In lib/src/widgets/call_stage.dart, for stage channels.
  ///
  /// In en, this message translates to:
  /// **'Leave the stage'**
  String get leaveTheStage;

  /// Channel settings, for voice channels.
  ///
  /// In en, this message translates to:
  /// **'Stage channel'**
  String get stageChannel;

  /// Channel settings, for voice channels.
  ///
  /// In en, this message translates to:
  /// **'A few speak and everyone else listens. Moderators bring people up on stage when they raise a hand.'**
  String get stageChannelHelp;

  /// In lib/src/widgets/call_stage.dart, for stage channels.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t change who\'s on stage: {errorText}'**
  String couldntChangeTheStage(Object errorText);

  /// Watch together in a call, from Jellyfin (lib/src/jellyfin_picker.dart).
  ///
  /// In en, this message translates to:
  /// **'Jellyfin'**
  String get jellyfin;

  /// Watch together in a call, from Jellyfin (lib/src/jellyfin_picker.dart).
  ///
  /// In en, this message translates to:
  /// **'Sign in to your Jellyfin server to pick something from it. Everyone who watches needs their own sign-in there. Miscord keeps yours in your account, sealed, so your other devices have it too.'**
  String get jellyfinSignInExplained;

  /// Watch together in a call, from Jellyfin (lib/src/jellyfin_picker.dart).
  ///
  /// In en, this message translates to:
  /// **'Server address'**
  String get jellyfinAddress;

  /// Watch together in a call, from Jellyfin (lib/src/jellyfin_picker.dart).
  ///
  /// In en, this message translates to:
  /// **'Search {server}'**
  String jellyfinSearch(String server);

  /// Watch together in a call, from Jellyfin (lib/src/jellyfin_picker.dart).
  ///
  /// In en, this message translates to:
  /// **'Libraries'**
  String get jellyfinLibraries;

  /// Watch together in a call, from Jellyfin (lib/src/jellyfin_picker.dart).
  ///
  /// In en, this message translates to:
  /// **'Signed in as {name}'**
  String jellyfinSignedInAs(String name);

  /// Watch together in a call, from Jellyfin (lib/src/jellyfin_picker.dart).
  ///
  /// In en, this message translates to:
  /// **'Another server'**
  String get jellyfinAnotherServer;

  /// Watch together in a call, from Jellyfin (lib/src/jellyfin_picker.dart).
  ///
  /// In en, this message translates to:
  /// **'Nothing to watch here.'**
  String get jellyfinNothingHere;

  /// On the call's video when something from Jellyfin is on and we aren't signed in to its server.
  ///
  /// In en, this message translates to:
  /// **'Sign in to Jellyfin'**
  String get jellyfinSignInToWatch;

  /// The tracks menu on a video watched together; each viewer picks their own.
  ///
  /// In en, this message translates to:
  /// **'Audio and subtitles'**
  String get audioAndSubtitles;

  /// The tracks menu on a video watched together.
  ///
  /// In en, this message translates to:
  /// **'Subtitles'**
  String get subtitles;

  /// The tracks menu on a video watched together: the player picks.
  ///
  /// In en, this message translates to:
  /// **'Automatic'**
  String get trackAutomatic;

  /// The tracks menu: a track with no title or language.
  ///
  /// In en, this message translates to:
  /// **'Track {number}'**
  String trackNumber(String number);

  /// An error from the core (jellyfin.rs), in Watch together's Jellyfin tab.
  ///
  /// In en, this message translates to:
  /// **'That isn\'t a server\'s address.'**
  String get coreJellyfinNotAnAddress;

  /// An error from the core (jellyfin.rs), in Watch together's Jellyfin tab.
  ///
  /// In en, this message translates to:
  /// **'A Jellyfin server\'s address starts with https:// or http://.'**
  String get coreJellyfinAddressScheme;

  /// An error from the core (jellyfin.rs), in Watch together's Jellyfin tab.
  ///
  /// In en, this message translates to:
  /// **'That doesn\'t look like a Jellyfin server: it didn\'t say which it is.'**
  String get coreJellyfinNotAServer;

  /// An error from the core (jellyfin.rs), in Watch together's Jellyfin tab.
  ///
  /// In en, this message translates to:
  /// **'Jellyfin didn\'t sign us in.'**
  String get coreJellyfinDidntSignIn;

  /// An error from the core (jellyfin.rs), in Watch together's Jellyfin tab.
  ///
  /// In en, this message translates to:
  /// **'You\'re not signed in to that Jellyfin server: sign in from Watch together first.'**
  String get coreJellyfinNotSignedIn;

  /// An error from the core (jellyfin.rs), in Watch together's Jellyfin tab.
  ///
  /// In en, this message translates to:
  /// **'That Jellyfin server\'s address is broken.'**
  String get coreJellyfinAddressBroken;

  /// An error from the core (clips.rs), on clipping a stream that's only just started being kept.
  ///
  /// In en, this message translates to:
  /// **'There\'s nothing to clip yet: give the stream a moment.'**
  String get coreClipNothingYet;

  /// An error from the core (clips.rs), on clipping a stream that isn't kept.
  ///
  /// In en, this message translates to:
  /// **'That stream isn\'t kept for clips: watch it, with clips on in the call\'s settings.'**
  String get coreClipNotKept;

  /// Voice settings switch: keep the last 30 seconds of watched streams for clips
  ///
  /// In en, this message translates to:
  /// **'Keep clips of streams'**
  String get keepClips;

  /// Under the Keep clips of streams switch
  ///
  /// In en, this message translates to:
  /// **'The last 30 seconds of a stream you watch is kept on this device, so you can clip it. Uses some processor time while you watch.'**
  String get keepClipsHint;

  /// Tooltip of the clip button over a stream someone shares in a call
  ///
  /// In en, this message translates to:
  /// **'Clip the last 30 seconds'**
  String get clipStream;

  /// Shown after the clip button turned clips on, when there's nothing kept yet
  ///
  /// In en, this message translates to:
  /// **'Clips are on now. From here on the last 30 seconds of streams you watch are kept: clip again in a moment.'**
  String get clipsNowOn;

  /// Title of the dialog for a clip just made
  ///
  /// In en, this message translates to:
  /// **'Clip of {name}\'s stream'**
  String clipOf(String name);

  /// Body of the clip dialog
  ///
  /// In en, this message translates to:
  /// **'The last {seconds} seconds, {size}. Only on this device until you save or post it.'**
  String clipReadyBody(int seconds, String size);

  /// Clip dialog button: post the clip in the call's channel chat
  ///
  /// In en, this message translates to:
  /// **'Post in the channel'**
  String get postClipInChannel;

  /// Snackbar after posting a clip
  ///
  /// In en, this message translates to:
  /// **'Clip posted.'**
  String get clipPosted;

  /// Snackbar after saving a clip
  ///
  /// In en, this message translates to:
  /// **'Clip saved.'**
  String get clipSaved;

  /// In lib/src/widgets/invite_links.dart.
  ///
  /// In en, this message translates to:
  /// **'Never'**
  String get inviteNeverExpires;

  /// In lib/src/widgets/invite_links.dart.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 minute} other{{count} minutes}}'**
  String inviteMinutes(int count);

  /// In lib/src/widgets/invite_links.dart.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 hour} other{{count} hours}}'**
  String inviteHours(int count);

  /// In lib/src/widgets/invite_links.dart.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 day} other{{count} days}}'**
  String inviteDays(int count);

  /// In lib/src/widgets/invite_links.dart.
  ///
  /// In en, this message translates to:
  /// **'No limit'**
  String get inviteNoUseLimit;

  /// In lib/src/widgets/invite_links.dart.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 use} other{{count} uses}}'**
  String inviteUses(int count);

  /// In lib/src/widgets/invite_links.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t make an invite link: {error}'**
  String couldntMakeAnInviteLink(Object error);

  /// In lib/src/widgets/invite_links.dart.
  ///
  /// In en, this message translates to:
  /// **'Create invite link'**
  String get createInviteLink;

  /// In lib/src/widgets/invite_links.dart.
  ///
  /// In en, this message translates to:
  /// **'Your invite link never expires'**
  String get yourInviteLinkNeverExpires;

  /// In lib/src/widgets/invite_links.dart.
  ///
  /// In en, this message translates to:
  /// **'Your invite link expires in {when}'**
  String yourInviteLinkExpiresIn(Object when);

  /// In lib/src/widgets/invite_links.dart.
  ///
  /// In en, this message translates to:
  /// **'newcomers can sign up with it'**
  String get newcomersCanSignUpWithIt;

  /// In lib/src/widgets/invite_links.dart.
  ///
  /// In en, this message translates to:
  /// **'Invite link settings'**
  String get inviteLinkSettings;

  /// In lib/src/widgets/invite_links.dart.
  ///
  /// In en, this message translates to:
  /// **'Edit invite link'**
  String get editInviteLink;

  /// In lib/src/widgets/invite_links.dart.
  ///
  /// In en, this message translates to:
  /// **'Expire after'**
  String get expireAfter;

  /// In lib/src/widgets/invite_links.dart.
  ///
  /// In en, this message translates to:
  /// **'Max number of uses'**
  String get maxNumberOfUses;

  /// In lib/src/widgets/invite_links.dart.
  ///
  /// In en, this message translates to:
  /// **'Make link'**
  String get generateANewLink;

  /// In lib/src/widgets/invite_links.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load the invite links: {error}'**
  String couldntLoadTheInviteLinks(Object error);

  /// In lib/src/widgets/invite_links.dart.
  ///
  /// In en, this message translates to:
  /// **'Invite links'**
  String get inviteLinks;

  /// In lib/src/widgets/invite_links.dart.
  ///
  /// In en, this message translates to:
  /// **'Links people join the server with, who made them, and ending them'**
  String get inviteLinksSubtitle;

  /// In lib/src/widgets/invite_links.dart.
  ///
  /// In en, this message translates to:
  /// **'Only your own links: you can\'t change the server\'s settings.'**
  String get onlyYourOwnInviteLinks;

  /// In lib/src/widgets/invite_links.dart.
  ///
  /// In en, this message translates to:
  /// **'No invite links to {name} are going. Make one from Invite people.'**
  String noInviteLinksGoing(Object name);

  /// In lib/src/widgets/invite_links.dart.
  ///
  /// In en, this message translates to:
  /// **'Made by {name}'**
  String madeBy(Object name);

  /// In lib/src/widgets/invite_links.dart.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{Not used yet} =1{Used once} other{Used {count} times}}'**
  String inviteUsedTimes(int count);

  /// In lib/src/widgets/invite_links.dart.
  ///
  /// In en, this message translates to:
  /// **'Used {uses} of {max}'**
  String inviteUsedOf(int uses, int max);

  /// In lib/src/widgets/invite_links.dart.
  ///
  /// In en, this message translates to:
  /// **'Expires {when}'**
  String inviteExpiresOn(Object when);

  /// In lib/src/widgets/invite_links.dart.
  ///
  /// In en, this message translates to:
  /// **'End'**
  String get endInviteLink;

  /// In lib/src/widgets/invite_links.dart.
  ///
  /// In en, this message translates to:
  /// **'Joining {name}'**
  String joiningServer(Object name);

  /// In lib/src/widgets/invite_links.dart.
  ///
  /// In en, this message translates to:
  /// **'{inviter} invited you. Sign in, or make an account, and you\'ll be in {name}.'**
  String invitedYouSignInOrMake(Object inviter, Object name);

  /// In lib/src/widgets/invite_links.dart.
  ///
  /// In en, this message translates to:
  /// **'Sign in, or make an account, and you\'ll be in {name}.'**
  String inviteSignInOrMake(Object name);

  /// In lib/src/widgets/invite_links.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t join with that invite link: {error}'**
  String couldntJoinWithThatInviteLink(Object error);

  /// An error from Miscord's core: the homeserver has no invite-link service.
  ///
  /// In en, this message translates to:
  /// **'Your server can\'t make invite links.'**
  String get coreInvitesUnavailable;

  /// An error from Miscord's core: making an invite link for a server you haven't joined.
  ///
  /// In en, this message translates to:
  /// **'You\'re not in that server.'**
  String get coreInvitesNotInServer;

  /// An error from Miscord's core: the text given isn't an invite link.
  ///
  /// In en, this message translates to:
  /// **'That isn\'t an invite link.'**
  String get coreNotAnInviteLink;

  /// Verifying someone by QR code. In lib/src/widgets/emoji_verification.dart.
  ///
  /// In en, this message translates to:
  /// **'Ask {name} to scan this code with their phone, in Miscord or Element, or compare emoji instead.'**
  String askToScanThisCode(Object name);

  /// Verifying another session of yours by QR code; name is "your other session" or its name. In lib/src/widgets/emoji_verification.dart.
  ///
  /// In en, this message translates to:
  /// **'Scan this code with {name}, in Miscord or Element on your phone, or compare emoji instead.'**
  String scanThisCodeWithYourPhone(Object name);

  /// In lib/src/widgets/emoji_verification.dart.
  ///
  /// In en, this message translates to:
  /// **'Compare emoji instead'**
  String get compareEmojiInstead;

  /// Verifying: opens the camera to read the QR code the other side shows. In lib/src/widgets/emoji_verification.dart and the verification dock.
  ///
  /// In en, this message translates to:
  /// **'Scan their code'**
  String get scanTheirCode;

  /// A button over the camera's picture while scanning a QR code: films with the next camera. In lib/src/widgets/qr_scanner.dart.
  ///
  /// In en, this message translates to:
  /// **'Switch camera'**
  String get switchCamera;

  /// Verifying, while the camera reads the other side's QR code; name is a person, "your other session" or its name. In lib/src/widgets/emoji_verification.dart.
  ///
  /// In en, this message translates to:
  /// **'Point your camera at the code {name} shows.'**
  String pointYourCameraAtTheCode(Object name);

  /// Verifying, when the other side shows a QR code for us to scan. In lib/src/widgets/emoji_verification.dart.
  ///
  /// In en, this message translates to:
  /// **'{name} can show a QR code. Scan it with your camera, or compare emoji instead.'**
  String canShowACodeScanIt(Object name);

  /// Verifying, after we scanned the other side's QR code. In lib/src/widgets/emoji_verification.dart.
  ///
  /// In en, this message translates to:
  /// **'Code scanned. Waiting for {name} to confirm…'**
  String codeScannedWaitingFor(Object name);

  /// After the other side scanned the verification QR code. In lib/src/widgets/emoji_verification.dart.
  ///
  /// In en, this message translates to:
  /// **'The code was scanned. Does {name} say it worked?'**
  String theCodeWasScannedDoesSay(Object name);

  /// In lib/src/widgets/emoji_verification.dart.
  ///
  /// In en, this message translates to:
  /// **'It worked'**
  String get itWorked;

  /// In lib/src/widgets/emoji_verification.dart.
  ///
  /// In en, this message translates to:
  /// **'It didn\'t'**
  String get itDidnt;

  /// The verification dock while a QR code waits to be scanned. In lib/src/widgets/verification_dock.dart.
  ///
  /// In en, this message translates to:
  /// **'Scan the code'**
  String get scanTheCode;

  /// The verification dock once the QR code was scanned. In lib/src/widgets/verification_dock.dart.
  ///
  /// In en, this message translates to:
  /// **'Did it work?'**
  String get didItWork;

  /// A section of the server guide. In lib/src/screens/server_guide.dart.
  ///
  /// In en, this message translates to:
  /// **'Pick your roles'**
  String get pickYourRoles;

  /// In lib/src/screens/server_guide.dart.
  ///
  /// In en, this message translates to:
  /// **'Tap a role to take it or drop it. Some open channels of their own.'**
  String get pickYourRolesAbout;

  /// In lib/src/screens/server_guide.dart.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t change your role: {error}'**
  String couldntChangeYourRole(Object error);

  /// A switch in the role editor. In lib/src/screens/roles_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'Members can pick this role'**
  String get membersCanPickThisRole;

  /// In lib/src/screens/roles_screen.dart.
  ///
  /// In en, this message translates to:
  /// **'It\'s offered in the server guide, and anyone in the server can take it or drop it. Its channels open at once; its colour and permissions follow once someone who manages roles has Miscord open.'**
  String get membersCanPickThisRoleAbout;

  /// An error from Miscord's core: making a role pickable that has no role room.
  ///
  /// In en, this message translates to:
  /// **'That role has no room to be picked by.'**
  String get coreRoleHasNoRoom;

  /// An error from Miscord's core: picking a role that members can't pick.
  ///
  /// In en, this message translates to:
  /// **'You can\'t pick that role.'**
  String get coreCantPickThatRole;

  /// In lib/src/widgets/activity_settings.dart: what the line under your name, at the foot of the channel list, shows.
  ///
  /// In en, this message translates to:
  /// **'Under your name'**
  String get underYourName;

  /// In lib/src/widgets/activity_settings.dart: what the line under your name, at the foot of the channel list, shows.
  ///
  /// In en, this message translates to:
  /// **'The line under your name at the foot of the channel list. Only you see it there.'**
  String get underYourNameExplained;

  /// In lib/src/widgets/activity_settings.dart: what the line under your name, at the foot of the channel list, shows.
  ///
  /// In en, this message translates to:
  /// **'What\'s playing'**
  String get underNamePlaying;

  /// In lib/src/widgets/activity_settings.dart: what the line under your name, at the foot of the channel list, shows.
  ///
  /// In en, this message translates to:
  /// **'What you\'re playing, or your custom status while nothing is.'**
  String get underNamePlayingExplained;

  /// In lib/src/widgets/activity_settings.dart: what the line under your name, at the foot of the channel list, shows.
  ///
  /// In en, this message translates to:
  /// **'Status first'**
  String get underNameStatus;

  /// In lib/src/widgets/activity_settings.dart: what the line under your name, at the foot of the channel list, shows.
  ///
  /// In en, this message translates to:
  /// **'Your custom status, or what you\'re playing while you haven\'t set one.'**
  String get underNameStatusExplained;

  /// In lib/src/widgets/activity_settings.dart: what the line under your name, at the foot of the channel list, shows.
  ///
  /// In en, this message translates to:
  /// **'Status only'**
  String get underNameStatusOnly;

  /// In lib/src/widgets/activity_settings.dart: what the line under your name, at the foot of the channel list, shows.
  ///
  /// In en, this message translates to:
  /// **'Your custom status, never what you\'re playing.'**
  String get underNameStatusOnlyExplained;

  /// In lib/src/widgets/activity_settings.dart: what the line under your name, at the foot of the channel list, shows.
  ///
  /// In en, this message translates to:
  /// **'Games'**
  String get underNameGames;

  /// In lib/src/widgets/activity_settings.dart: what the line under your name, at the foot of the channel list, shows.
  ///
  /// In en, this message translates to:
  /// **'Music'**
  String get underNameMusic;

  /// In lib/src/widgets/activity_settings.dart: what the line under your name, at the foot of the channel list, shows.
  ///
  /// In en, this message translates to:
  /// **'Streaming'**
  String get underNameStreaming;

  /// No description provided for @streamsUpToOnThisServer.
  ///
  /// In en, this message translates to:
  /// **'This server streams up to {quality}.'**
  String streamsUpToOnThisServer(String quality);

  /// No description provided for @messageTooLongForServer.
  ///
  /// In en, this message translates to:
  /// **'{over} too long: your server takes messages up to {max}.'**
  String messageTooLongForServer(String over, String max);

  /// No description provided for @yourServerTakesFilesUpTo.
  ///
  /// In en, this message translates to:
  /// **'Your server takes files up to {size}.'**
  String yourServerTakesFilesUpTo(String size);

  /// No description provided for @overYourServersLimit.
  ///
  /// In en, this message translates to:
  /// **'Over your server\'s {size} limit'**
  String overYourServersLimit(String size);

  /// Choosing where a call's sound plays on a phone, in lib/src/widgets/call_stage.dart.
  ///
  /// In en, this message translates to:
  /// **'Play the call through'**
  String get playCallThrough;

  /// Choosing where a call's sound plays on a phone, in lib/src/widgets/call_stage.dart.
  ///
  /// In en, this message translates to:
  /// **'Automatic'**
  String get automaticOutput;

  /// Choosing where a call's sound plays on a phone, in lib/src/widgets/call_stage.dart.
  ///
  /// In en, this message translates to:
  /// **'A headset when there\'s one, otherwise the speaker'**
  String get automaticOutputExplained;

  /// Choosing where a call's sound plays on a phone, in lib/src/widgets/call_stage.dart.
  ///
  /// In en, this message translates to:
  /// **'Phone'**
  String get phoneEarpiece;

  /// Choosing where a call's sound plays on a phone, in lib/src/widgets/call_stage.dart.
  ///
  /// In en, this message translates to:
  /// **'Headphones'**
  String get headphones;

  /// Choosing where a call's sound plays on a phone, in lib/src/widgets/call_stage.dart.
  ///
  /// In en, this message translates to:
  /// **'USB headset'**
  String get usbHeadset;

  /// Choosing where a call's sound plays on a phone, in lib/src/widgets/call_stage.dart.
  ///
  /// In en, this message translates to:
  /// **'Bluetooth'**
  String get bluetooth;

  /// Choosing where a call's sound plays on a phone, in lib/src/widgets/call_stage.dart.
  ///
  /// In en, this message translates to:
  /// **'Hearing aid'**
  String get hearingAid;

  /// On a Sailfish phone, Miscord's own file picker, in lib/src/sailfish_files.dart.
  ///
  /// In en, this message translates to:
  /// **'Choose files'**
  String get chooseFiles;

  /// On a Sailfish phone, Miscord's own file picker, in lib/src/sailfish_files.dart.
  ///
  /// In en, this message translates to:
  /// **'Pictures'**
  String get pictures;

  /// On a Sailfish phone, Miscord's own file picker, in lib/src/sailfish_files.dart.
  ///
  /// In en, this message translates to:
  /// **'Videos'**
  String get videos;

  /// On a Sailfish phone, Miscord's own file picker, in lib/src/sailfish_files.dart.
  ///
  /// In en, this message translates to:
  /// **'Documents'**
  String get documents;

  /// On a Sailfish phone, Miscord's own file picker, in lib/src/sailfish_files.dart.
  ///
  /// In en, this message translates to:
  /// **'Downloads'**
  String get downloads;

  /// On a Sailfish phone, Miscord's own file picker, in lib/src/sailfish_files.dart.
  ///
  /// In en, this message translates to:
  /// **'Music'**
  String get music;

  /// On a Sailfish phone, Miscord's own file picker, in lib/src/sailfish_files.dart.
  ///
  /// In en, this message translates to:
  /// **'Memory card'**
  String get memoryCard;

  /// On a Sailfish phone, Miscord's own file picker, in lib/src/sailfish_files.dart.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get homeFolder;

  /// On a Sailfish phone, Miscord's own file picker, in lib/src/sailfish_files.dart.
  ///
  /// In en, this message translates to:
  /// **'Choose a folder'**
  String get chooseAFolder;

  /// On a Sailfish phone, Miscord's own file picker, in lib/src/sailfish_files.dart.
  ///
  /// In en, this message translates to:
  /// **'Choose this folder'**
  String get chooseThisFolder;

  /// On a Sailfish phone, Miscord's own file picker, in lib/src/sailfish_files.dart.
  ///
  /// In en, this message translates to:
  /// **'Nothing here'**
  String get nothingHere;

  /// On a Sailfish phone, Miscord's own file picker, in lib/src/sailfish_files.dart.
  ///
  /// In en, this message translates to:
  /// **'Choose {count}'**
  String chooseCount(int count);

  /// Which picture or video of how many the media viewer shows, e.g. 3 of 30
  ///
  /// In en, this message translates to:
  /// **'{at} of {count}'**
  String galleryPosition(int at, int count);

  /// Button to go back to the previous picture in the media viewer
  ///
  /// In en, this message translates to:
  /// **'Previous'**
  String get previous;

  /// Screen reader label for a video in a group of pictures and videos
  ///
  /// In en, this message translates to:
  /// **'Video: {filename}'**
  String videoNamed(String filename);

  /// Title of the page showing every picture and video in a channel
  ///
  /// In en, this message translates to:
  /// **'Media in {name}'**
  String mediaInChannel(String name);

  /// A channel's media page when nothing has been posted
  ///
  /// In en, this message translates to:
  /// **'No pictures or videos here yet'**
  String get noPicturesOrVideosHereYet;

  /// End of a channel's media page, once its whole history is loaded
  ///
  /// In en, this message translates to:
  /// **'That\'s everything'**
  String get thatsEverything;

  /// Button on a channel's media page to keep loading older messages after a long stretch without pictures
  ///
  /// In en, this message translates to:
  /// **'Look further back'**
  String get lookFurtherBack;

  /// Tooltip of the channel header button opening its media page
  ///
  /// In en, this message translates to:
  /// **'Pictures and videos'**
  String get picturesAndVideos;

  /// Tooltip on a forum's row in the channel list, opening the followed posts folded under it.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Show the post you follow} other{Show the {count} posts you follow}}'**
  String showFollowedPosts(int count);

  /// Tooltip on a forum's row in the channel list, folding away the followed posts shown under it.
  ///
  /// In en, this message translates to:
  /// **'Hide the posts you follow'**
  String get hideFollowedPosts;

  /// Channel menu, on servers whose categories you can't change: groups only you see.
  ///
  /// In en, this message translates to:
  /// **'Put in a group…'**
  String get channelGroupPut;

  /// Title of the dialog picking one of your own channel groups.
  ///
  /// In en, this message translates to:
  /// **'Group this channel'**
  String get channelGroupTitle;

  /// Under the title of the channel group picker.
  ///
  /// In en, this message translates to:
  /// **'Your groups are only for you, on all your devices.'**
  String get channelGroupNote;

  /// Channel group picker: takes the channel out of your groups.
  ///
  /// In en, this message translates to:
  /// **'Not in a group'**
  String get channelGroupNone;

  /// Channel group picker: makes a new group with the channel in it.
  ///
  /// In en, this message translates to:
  /// **'New group…'**
  String get channelGroupNew;

  /// Title of the dialog naming a new channel group of your own.
  ///
  /// In en, this message translates to:
  /// **'New group'**
  String get channelGroupNewTitle;

  /// Menu item and dialog title: renames one of your own channel groups.
  ///
  /// In en, this message translates to:
  /// **'Rename group'**
  String get channelGroupRename;

  /// Label of the name field for one of your own channel groups.
  ///
  /// In en, this message translates to:
  /// **'Group name'**
  String get channelGroupName;

  /// Menu item: removes one of your own channel groups; its channels go back where the server has them.
  ///
  /// In en, this message translates to:
  /// **'Ungroup'**
  String get channelGroupUngroup;

  /// Shown when a change to your own channel groups can't be saved.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save your groups: {reason}'**
  String channelGroupFailed(String reason);

  /// Settings entry on phones: scans the sign-in code another device shows, to sign it in already verified.
  ///
  /// In en, this message translates to:
  /// **'Scan a QR code'**
  String get scanAQrCode;

  /// Under Scan a QR code in Settings.
  ///
  /// In en, this message translates to:
  /// **'Sign in on another device by scanning the code it shows.'**
  String get scanAQrCodeSubtitle;

  /// Where Link a new device and Scan a QR code can't be used: the session signed in with a password rather than OAuth.
  ///
  /// In en, this message translates to:
  /// **'This device signed in with a password, and only devices signed in through your server\'s page in the browser can link others. Sign out and back in that way to link devices from here.'**
  String get linkNeedsBrowserSignIn;

  /// Title of the confirmation for Sign out in Settings.
  ///
  /// In en, this message translates to:
  /// **'Sign out of this device?'**
  String get signOutQuestion;

  /// Body of the confirmation for Sign out in Settings.
  ///
  /// In en, this message translates to:
  /// **'To read your encrypted messages after signing back in, you\'ll need your recovery key or another device that\'s signed in.'**
  String get signOutQuestionBody;

  /// Signing in with a QR code: a button under the code this device shows, to scan the code another device shows instead.
  ///
  /// In en, this message translates to:
  /// **'Scan a code instead'**
  String get signInScanACodeInstead;

  /// Signing in with a QR code, scanning: where the code to scan comes from.
  ///
  /// In en, this message translates to:
  /// **'On a device you\'re signed in on, open Settings → Account security → Sessions → Link a new device, and point this camera at the code it shows.'**
  String get signInPointTheCamera;

  /// Signing in with a QR code, after scanning the other device's code: the digits it asks for show below.
  ///
  /// In en, this message translates to:
  /// **'On your other device, enter these two digits.'**
  String get signInEnterTheseOnOther;

  /// A message from the core: a code scanned while signing in that isn't another device's offer to sign this one in (core/crates/miscord-core/src/auth.rs).
  ///
  /// In en, this message translates to:
  /// **'That isn\'t a code for signing in on another device.'**
  String get coreNotASignInCode;

  /// Verifying, while the camera is up to scan the other side's code: a button to show this side's own code for them to scan instead.
  ///
  /// In en, this message translates to:
  /// **'Show my code instead'**
  String get showMyCodeInstead;

  /// Settings: the page for streamer mode, which hides personal things while streaming or sharing a screen.
  ///
  /// In en, this message translates to:
  /// **'Streamer mode'**
  String get streamerMode;

  /// Settings: under Streamer mode in the list of pages.
  ///
  /// In en, this message translates to:
  /// **'Hide what a stream shouldn\'t show'**
  String get streamerModeSubtitle;

  /// Settings → Streamer mode: the explanation at the top.
  ///
  /// In en, this message translates to:
  /// **'While it\'s on, Miscord hides what you\'d rather a stream or a shared screen didn\'t show. Turn it on here or from the menu by your name.'**
  String get streamerModeExplained;

  /// User panel: the tooltip of the mark shown while streamer mode is on; tapping it turns streamer mode off.
  ///
  /// In en, this message translates to:
  /// **'Streamer mode is on'**
  String get streamerModeIsOn;

  /// Settings → Streamer mode: heading over what turns it on automatically.
  ///
  /// In en, this message translates to:
  /// **'Turn on by itself'**
  String get turnOnByItself;

  /// Settings → Streamer mode: turn it on while sharing your screen in a call.
  ///
  /// In en, this message translates to:
  /// **'When you share your screen'**
  String get whenYouShareYourScreen;

  /// Settings → Streamer mode: turn it on while a streaming app runs on this computer.
  ///
  /// In en, this message translates to:
  /// **'When OBS or another streaming app is running'**
  String get whenAStreamingAppIsRunning;

  /// Settings → Streamer mode: the streaming apps looked for. App names, not translated.
  ///
  /// In en, this message translates to:
  /// **'OBS, Streamlabs, XSplit, Twitch Studio, PRISM Live Studio, vMix and Meld Studio'**
  String get streamingAppsLookedFor;

  /// Settings → Streamer mode: the streaming app found running.
  ///
  /// In en, this message translates to:
  /// **'{app} is running now'**
  String streamingAppFound(String app);

  /// Settings → Streamer mode: ask before turning on by itself.
  ///
  /// In en, this message translates to:
  /// **'Ask first'**
  String get askFirst;

  /// Settings → Streamer mode: under Ask first.
  ///
  /// In en, this message translates to:
  /// **'A message asks before it turns on, rather than turning on by itself'**
  String get askFirstExplained;

  /// Settings → Streamer mode: heading over what it hides.
  ///
  /// In en, this message translates to:
  /// **'While it\'s on'**
  String get whileItsOnHide;

  /// Settings → Streamer mode: hide Matrix IDs, email and so on.
  ///
  /// In en, this message translates to:
  /// **'Hide personal information'**
  String get hidePersonalInformation;

  /// Settings → Streamer mode: under Hide personal information.
  ///
  /// In en, this message translates to:
  /// **'Matrix IDs, email, server addresses, the recovery key and the log'**
  String get hidePersonalInformationExplained;

  /// Settings → Streamer mode: hide invite links and the like.
  ///
  /// In en, this message translates to:
  /// **'Hide links'**
  String get hideLinks;

  /// Settings → Streamer mode: under Hide links.
  ///
  /// In en, this message translates to:
  /// **'Invite, call, calendar and webhook links, and codes for linking devices and other chat apps'**
  String get hideLinksExplained;

  /// Settings → Streamer mode: hide DM previews and notification text.
  ///
  /// In en, this message translates to:
  /// **'Hide message previews'**
  String get hideMessagePreviews;

  /// Settings → Streamer mode: under Hide message previews.
  ///
  /// In en, this message translates to:
  /// **'DM previews in the list, and what notifications say'**
  String get hideMessagePreviewsExplained;

  /// Settings → Streamer mode: no notifications while it's on.
  ///
  /// In en, this message translates to:
  /// **'No notifications'**
  String get noNotifications;

  /// Settings → Streamer mode: under No notifications.
  ///
  /// In en, this message translates to:
  /// **'No notification pop-ups or their sounds while it\'s on'**
  String get noNotificationsExplained;

  /// Shown in place of something streamer mode hides (an ID, a link, a key).
  ///
  /// In en, this message translates to:
  /// **'Hidden while streaming'**
  String get hiddenWhileStreaming;

  /// Streamer mode: why it would turn on, in 'Turn on streamer mode? …'.
  ///
  /// In en, this message translates to:
  /// **'You\'re sharing your screen'**
  String get youreSharingYourScreen;

  /// Streamer mode: why it would turn on, in 'Turn on streamer mode? …'.
  ///
  /// In en, this message translates to:
  /// **'{app} is running'**
  String streamingAppIsRunning(String app);

  /// A message asking whether to turn on streamer mode; reason is e.g. 'OBS is running'.
  ///
  /// In en, this message translates to:
  /// **'{reason}. Turn on streamer mode?'**
  String turnOnStreamerModeBecause(String reason);

  /// A button turning something on (streamer mode).
  ///
  /// In en, this message translates to:
  /// **'Turn on'**
  String get turnOn;

  /// A choice: always (data saver on always).
  ///
  /// In en, this message translates to:
  /// **'Always'**
  String get always;

  /// Data saver's choice: on only on mobile data, a hotspot or a capped plan.
  ///
  /// In en, this message translates to:
  /// **'On mobile data'**
  String get onMobileData;

  /// Settings: the page for data saver, which uses less mobile data.
  ///
  /// In en, this message translates to:
  /// **'Data saver'**
  String get dataSaver;

  /// Settings: under Data saver in the list of pages.
  ///
  /// In en, this message translates to:
  /// **'Use less mobile data'**
  String get dataSaverSubtitle;

  /// Settings → Data saver: the explanation at the top.
  ///
  /// In en, this message translates to:
  /// **'While it\'s on, GIFs and videos don\'t play by themselves, pictures come smaller and big ones wait for a tap, link cards go without pictures, and video in calls is lighter.'**
  String get dataSaverExplained;

  /// Settings → Data saver: the state when it's on because the network is metered.
  ///
  /// In en, this message translates to:
  /// **'Saving now: this network is metered'**
  String get dataSaverIsOnNow;

  /// Settings → Data saver: the state when the network isn't metered.
  ///
  /// In en, this message translates to:
  /// **'Not saving now: this network isn\'t metered'**
  String get dataSaverNotMetered;

  /// Settings → Data saver: the state when the network's cost isn't known.
  ///
  /// In en, this message translates to:
  /// **'This device doesn\'t say whether its network is metered, so only Always saves here'**
  String get dataSaverCantTell;

  /// Data saver: on a picture not loaded yet, to load it.
  ///
  /// In en, this message translates to:
  /// **'Tap to load'**
  String get tapToLoad;

  /// Data saver: on a picture not loaded yet, with its size, e.g. '2.4 MB'.
  ///
  /// In en, this message translates to:
  /// **'Tap to load ({size})'**
  String tapToLoadSize(String size);

  /// No description provided for @readAloud.
  ///
  /// In en, this message translates to:
  /// **'Read aloud'**
  String get readAloud;

  /// No description provided for @readAloudAsTheyCome.
  ///
  /// In en, this message translates to:
  /// **'Read new messages aloud'**
  String get readAloudAsTheyCome;

  /// No description provided for @readsItAloudToThose.
  ///
  /// In en, this message translates to:
  /// **'Reads it aloud to those with the channel open'**
  String get readsItAloudToThose;

  /// No description provided for @aLink.
  ///
  /// In en, this message translates to:
  /// **'a link'**
  String get aLink;

  /// No description provided for @readAloudSaid.
  ///
  /// In en, this message translates to:
  /// **'{name} said {message}'**
  String readAloudSaid(String name, String message);

  /// No description provided for @readAloudSubtitle.
  ///
  /// In en, this message translates to:
  /// **'/tts messages, and channels read to you'**
  String get readAloudSubtitle;

  /// No description provided for @readAloudExplained.
  ///
  /// In en, this message translates to:
  /// **'Messages are read with this device\'s own voices; their text doesn\'t leave it.'**
  String get readAloudExplained;

  /// No description provided for @readTtsMessages.
  ///
  /// In en, this message translates to:
  /// **'Read /tts messages'**
  String get readTtsMessages;

  /// No description provided for @readTtsMessagesDetail.
  ///
  /// In en, this message translates to:
  /// **'Messages sent with /tts are read aloud while their channel is open'**
  String get readTtsMessagesDetail;

  /// No description provided for @sayWhoSentIt.
  ///
  /// In en, this message translates to:
  /// **'Say who sent it'**
  String get sayWhoSentIt;

  /// No description provided for @speakingRate.
  ///
  /// In en, this message translates to:
  /// **'Speed'**
  String get speakingRate;

  /// No description provided for @theSystemsVoice.
  ///
  /// In en, this message translates to:
  /// **'The system\'s own'**
  String get theSystemsVoice;

  /// No description provided for @tryIt.
  ///
  /// In en, this message translates to:
  /// **'Try it'**
  String get tryIt;

  /// No description provided for @readAloudSample.
  ///
  /// In en, this message translates to:
  /// **'This is how messages will sound.'**
  String get readAloudSample;

  /// No description provided for @readAloudRooms.
  ///
  /// In en, this message translates to:
  /// **'Read as they come'**
  String get readAloudRooms;

  /// No description provided for @noRoomsReadAloud.
  ///
  /// In en, this message translates to:
  /// **'None yet. Pick Read new messages aloud from a channel\'s or DM\'s menu.'**
  String get noRoomsReadAloud;

  /// No description provided for @stopReadingRoom.
  ///
  /// In en, this message translates to:
  /// **'Stop reading it'**
  String get stopReadingRoom;

  /// No description provided for @stopReading.
  ///
  /// In en, this message translates to:
  /// **'Stop reading'**
  String get stopReading;

  /// No description provided for @allLanguages.
  ///
  /// In en, this message translates to:
  /// **'All languages'**
  String get allLanguages;

  /// No description provided for @searchVoices.
  ///
  /// In en, this message translates to:
  /// **'Search voices'**
  String get searchVoices;

  /// No description provided for @noVoicesHere.
  ///
  /// In en, this message translates to:
  /// **'There are no voices to read with on this device.'**
  String get noVoicesHere;

  /// No description provided for @noVoicesLinux.
  ///
  /// In en, this message translates to:
  /// **'There are no voices to read with. Install speech-dispatcher (and a voice such as espeak-ng) from your distribution to read aloud.'**
  String get noVoicesLinux;

  /// No description provided for @noVoicesSailfish.
  ///
  /// In en, this message translates to:
  /// **'Sailfish OS has no voices Miscord can read with yet.'**
  String get noVoicesSailfish;

  /// No description provided for @signInOnAppsPage.
  ///
  /// In en, this message translates to:
  /// **'Sign in on {app}\'s own page, here in Miscord. Miscord collects what it needs from the page when you\'re done.'**
  String signInOnAppsPage(String app);

  /// No description provided for @openSignInPage.
  ///
  /// In en, this message translates to:
  /// **'Open the sign-in page'**
  String get openSignInPage;

  /// No description provided for @orPasteFromABrowser.
  ///
  /// In en, this message translates to:
  /// **'Or sign in in a browser and paste what it left:'**
  String get orPasteFromABrowser;

  /// No description provided for @completingAppsCheck.
  ///
  /// In en, this message translates to:
  /// **'Completing {app}\'s security check…'**
  String completingAppsCheck(String app);

  /// No description provided for @appsCheckDidntFinish.
  ///
  /// In en, this message translates to:
  /// **'{app}\'s security check didn\'t finish. Try again, or try again later.'**
  String appsCheckDidntFinish(String app);

  /// No description provided for @appsCheckNeedsPhone.
  ///
  /// In en, this message translates to:
  /// **'{app} asked for a security check that has to run in Miscord\'s own browser, which this device doesn\'t have yet. Sign in from Miscord on an Android phone, iPhone or Mac instead: it\'s done once for every device on your account.'**
  String appsCheckNeedsPhone(String app);

  /// No description provided for @installUpdate.
  ///
  /// In en, this message translates to:
  /// **'Install'**
  String get installUpdate;

  /// No description provided for @needsUntrustedSoftwareAllowed.
  ///
  /// In en, this message translates to:
  /// **'Sailfish asks first. If it won\'t install, turn on Settings → Untrusted software → Allow untrusted software.'**
  String get needsUntrustedSoftwareAllowed;

  /// No description provided for @catchingUpTitle.
  ///
  /// In en, this message translates to:
  /// **'Catching up'**
  String get catchingUpTitle;

  /// No description provided for @catchingUpIn.
  ///
  /// In en, this message translates to:
  /// **'Catching up in {place}'**
  String catchingUpIn(String place);

  /// No description provided for @catchingUpCount.
  ///
  /// In en, this message translates to:
  /// **'{messages, plural, =1{1 earlier message} other{{messages} earlier messages}} in {chats, plural, =1{1 chat} other{{chats} chats}}, unread, without a notification each'**
  String catchingUpCount(int messages, int chats);

  /// No description provided for @appsChatsLeftBehind.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 chat} other{{count} chats}} from {app} still in your lists, with nothing signed in to keep them going.'**
  String appsChatsLeftBehind(int count, String app);

  /// No description provided for @removeThem.
  ///
  /// In en, this message translates to:
  /// **'Remove them'**
  String get removeThem;

  /// No description provided for @removeAppsChatsTitle.
  ///
  /// In en, this message translates to:
  /// **'Remove {app}\'s chats?'**
  String removeAppsChatsTitle(String app);

  /// No description provided for @removeAppsChatsBody.
  ///
  /// In en, this message translates to:
  /// **'You\'ll leave {count, plural, =1{the chat} other{all {count} chats}} {app} brought in, and its space. They go from your lists on every device, and signing in again brings them back.'**
  String removeAppsChatsBody(int count, String app);

  /// No description provided for @leftAppsChats.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Left 1 chat.} other{Left {count} chats.}}'**
  String leftAppsChats(int count);

  /// No description provided for @uploadToThread.
  ///
  /// In en, this message translates to:
  /// **'Upload to “{thread}”'**
  String uploadToThread(String thread);

  /// No description provided for @appSettingsBeforeSigningIn.
  ///
  /// In en, this message translates to:
  /// **'These take effect once you\'ve signed in to {app} and its chats have come in.'**
  String appSettingsBeforeSigningIn(String app);

  /// No description provided for @whereItsChatsGo.
  ///
  /// In en, this message translates to:
  /// **'Where its chats go'**
  String get whereItsChatsGo;

  /// No description provided for @onTheServerList.
  ///
  /// In en, this message translates to:
  /// **'On the server list'**
  String get onTheServerList;

  /// No description provided for @appOnTheServerListDetail.
  ///
  /// In en, this message translates to:
  /// **'{app}\'s own icon on the left, holding all its chats. Off, its chats go to Direct Messages and Home instead.'**
  String appOnTheServerListDetail(String app);

  /// No description provided for @appChatsInDirectMessages.
  ///
  /// In en, this message translates to:
  /// **'In Direct Messages'**
  String get appChatsInDirectMessages;

  /// No description provided for @inDirectMessagesDetail.
  ///
  /// In en, this message translates to:
  /// **'Which of {app}\'s chats also show in Direct Messages. Pinned ones always do, and a chat\'s menu can move it in or out.'**
  String inDirectMessagesDetail(String app);

  /// No description provided for @inDirectMessagesOffTheList.
  ///
  /// In en, this message translates to:
  /// **'With {app} off the server list, all its chats show in Direct Messages.'**
  String inDirectMessagesOffTheList(String app);

  /// No description provided for @dmsNone.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get dmsNone;

  /// No description provided for @dmsPicked.
  ///
  /// In en, this message translates to:
  /// **'Ones I pick'**
  String get dmsPicked;

  /// No description provided for @dmsAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get dmsAll;

  /// No description provided for @noAppChatsToPick.
  ///
  /// In en, this message translates to:
  /// **'No chats from {app} yet.'**
  String noAppChatsToPick(String app);

  /// No description provided for @appNotificationsOnceSignedIn.
  ///
  /// In en, this message translates to:
  /// **'Once {app}\'s chats have come in, choose here what notifies you.'**
  String appNotificationsOnceSignedIn(String app);

  /// No description provided for @whatPeopleThereSee.
  ///
  /// In en, this message translates to:
  /// **'What people on {app} see'**
  String whatPeopleThereSee(String app);

  /// No description provided for @appReadReceiptsDetail.
  ///
  /// In en, this message translates to:
  /// **'People on {app} see how far you\'ve read. This only applies while read receipts are on in Privacy.'**
  String appReadReceiptsDetail(String app);

  /// No description provided for @appTypingDetail.
  ///
  /// In en, this message translates to:
  /// **'People on {app} see when you\'re typing. This only applies while typing is shown in Privacy.'**
  String appTypingDetail(String app);

  /// No description provided for @appSettingsFor.
  ///
  /// In en, this message translates to:
  /// **'{app} settings'**
  String appSettingsFor(String app);

  /// No description provided for @showInDirectMessages.
  ///
  /// In en, this message translates to:
  /// **'Show in Direct Messages'**
  String get showInDirectMessages;

  /// No description provided for @hideFromDirectMessages.
  ///
  /// In en, this message translates to:
  /// **'Hide from Direct Messages'**
  String get hideFromDirectMessages;

  /// No description provided for @naturalVoices.
  ///
  /// In en, this message translates to:
  /// **'Natural voices'**
  String get naturalVoices;

  /// No description provided for @naturalVoicesDetail.
  ///
  /// In en, this message translates to:
  /// **'Piper\'s voices sound more like people, and speak on this device too. English only for now; each is a download of about {size}.'**
  String naturalVoicesDetail(String size);

  /// No description provided for @piperVoiceDetail.
  ///
  /// In en, this message translates to:
  /// **'{language} · {licence} · {size}'**
  String piperVoiceDetail(String language, String licence, String size);

  /// No description provided for @getVoice.
  ///
  /// In en, this message translates to:
  /// **'Get'**
  String get getVoice;

  /// No description provided for @removeVoiceNamed.
  ///
  /// In en, this message translates to:
  /// **'Remove {name}'**
  String removeVoiceNamed(String name);

  /// No description provided for @couldntGetVoice.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t get {name}: {error}'**
  String couldntGetVoice(String name, String error);

  /// No description provided for @remix.
  ///
  /// In en, this message translates to:
  /// **'Remix'**
  String get remix;

  /// No description provided for @copyPicture.
  ///
  /// In en, this message translates to:
  /// **'Copy picture'**
  String get copyPicture;

  /// No description provided for @rotate.
  ///
  /// In en, this message translates to:
  /// **'Rotate'**
  String get rotate;

  /// No description provided for @pictureCopied.
  ///
  /// In en, this message translates to:
  /// **'Picture copied'**
  String get pictureCopied;

  /// No description provided for @couldntCopyPicture.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t copy the picture'**
  String get couldntCopyPicture;

  /// No description provided for @goToMessage.
  ///
  /// In en, this message translates to:
  /// **'Go to the message'**
  String get goToMessage;
}

class _LDelegate extends LocalizationsDelegate<L> {
  const _LDelegate();

  @override
  Future<L> load(Locale locale) {
    return SynchronousFuture<L>(lookupL(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en'].contains(locale.languageCode);

  @override
  bool shouldReload(_LDelegate old) => false;
}

L lookupL(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return LEn();
  }

  throw FlutterError(
    'L.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}

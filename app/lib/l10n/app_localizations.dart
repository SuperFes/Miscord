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

  /// In lib/src/screens/archive_reader.dart.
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
  /// **'A chime when someone joins or leaves, and when you mute or deafen.'**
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

  /// In lib/src/widgets/active_now.dart.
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

  /// In lib/src/widgets/automod.dart.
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

  /// In lib/src/widgets/discord_moving.dart.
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

  /// In lib/src/widgets/discord_moving.dart.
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

  /// In lib/src/widgets/handoff_banner.dart.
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

  /// In lib/src/widgets/moved_banner.dart.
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

  /// In lib/src/timeline/composer.dart.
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

  /// In lib/src/timeline/message_tile.dart.
  ///
  /// In en, this message translates to:
  /// **'Super reaction · '**
  String get superReaction2;

  /// In lib/src/timeline/message_tile.dart.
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

  /// In lib/src/timeline/typing.dart.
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

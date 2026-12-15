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

// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class LEn extends L {
  LEn([String locale = 'en']) : super(locale);

  @override
  String get languageSystem => 'The system\'s';

  @override
  String get language => 'Language';

  @override
  String get languageSubtitle => 'The system\'s, or one you pick';

  @override
  String get languageHelp =>
      'Miscord\'s words are translated by the people who use it. Missing words show in English.';

  @override
  String get languageTranslate => 'Help translate Miscord';

  @override
  String get oneFileWithYourProfileYour =>
      'One file with your profile, your settings, the servers, rooms and direct messages you\'re in, the keys to your encrypted messages, and the messages themselves if you like. Bring it into another account, on any Matrix server, to pick up where you left off.';

  @override
  String get includeMessageKeys => 'Include message keys';

  @override
  String get soTheOtherAccountCanRead =>
      'So the other account can read your encrypted history';

  @override
  String get keepYourDirectMessages => 'Keep your direct messages';

  @override
  String get keepChannelsMessagesToo => 'Keep channels\' messages too';

  @override
  String get passphraseToLockItWith => 'Passphrase to lock it with';

  @override
  String get thePassphraseAgain => 'The passphrase again';

  @override
  String get yourExportIsReady => 'Your export is ready.';

  @override
  String get saveIt => 'Save it';

  @override
  String get fromAFileDownloadedFromAnother =>
      'From a file downloaded from another account. Your profile and settings come over, Miscord joins the servers and rooms it can by itself, and tells you who to ask about the rest.';

  @override
  String get chooseAFile => 'Choose a file…';

  @override
  String get channelsToKeep => 'Channels to keep';

  @override
  String get theirMessagesAreSavedAsFar =>
      'Their messages are saved as far back as the server has them. A busy channel can take a while.';

  @override
  String get cancel => 'Cancel';

  @override
  String get done => 'Done';

  @override
  String get unlockYourData => 'Unlock your data';

  @override
  String get thePassphraseItWasLockedWith =>
      'The passphrase it was locked with';

  @override
  String couldnt(Object errorText) {
    return 'Couldn\'t: $errorText';
  }

  @override
  String get askBackIn => 'Ask back in';

  @override
  String get messageThem => 'Message them';

  @override
  String get stopBringingItIn => 'Stop bringing it in?';

  @override
  String get whatsBeenBroughtInSoFar =>
      'What\'s been brought in so far stays. The rest of the rooms you picked won\'t be, unless you open the export again.';

  @override
  String get bringInYourData => 'Bring in your data';

  @override
  String get bringItIn => 'Bring it in';

  @override
  String fromSaved(Object who, Object when) {
    return 'From $who, saved $when.';
  }

  @override
  String roomsOf(Object finished, Object total) {
    return 'Rooms: $finished of $total';
  }

  @override
  String get toReadHereOrKeepAs =>
      'To read here, or keep as a web page. They stay the old account\'s: they can\'t be posted again from this one.';

  @override
  String get saveAsAWebPage => 'Save as a web page';

  @override
  String get privateRoomsAndDirectMessagesTake =>
      'Private rooms and direct messages take an invite: the old account is a different person to them. Ask someone in each to invite you, or message the people you talked with from here.';

  @override
  String get searchTheseMessages => 'Search these messages';

  @override
  String get onlyTheLaterMessagesTheEarlier =>
      'Only the later messages: the earlier ones weren\'t saved.';

  @override
  String get edited => ' (edited)';

  @override
  String get auditLog => 'Audit log';

  @override
  String get refresh => 'Refresh';

  @override
  String couldntLoadTheAuditLog(Object error) {
    return 'Couldn\'t load the audit log: $error';
  }

  @override
  String get nothingHereYet => 'Nothing here yet.';

  @override
  String get fromTheRecentHistoryOfThe =>
      'From the recent history of the server and the channels you\'re in.';

  @override
  String couldntSaveThePermissions(Object errorText) {
    return 'Couldn\'t save the permissions: $errorText';
  }

  @override
  String get changeWhatARoleCanDo =>
      'Change what a role can do in this channel, over what it can do across the server. Matrix gives each person one power level here, so allowing something for a role allows it for the roles above it, and denying it denies the roles below.';

  @override
  String get youDontHavePermissionToChange =>
      'You don\'t have permission to change this.';

  @override
  String canStillHereBecauseARole(Object roleName, Object toLowerCase) {
    return '$roleName can still $toLowerCase here, because a role below it can.';
  }

  @override
  String permissions(Object channelName) {
    return 'Permissions — $channelName';
  }

  @override
  String get discover => 'Discover';

  @override
  String get findYourCommunityOnMatrix => 'Find your community on Matrix';

  @override
  String get fromGamingToMusicToLearning =>
      'From gaming to music to learning, there\'s a place for you.';

  @override
  String get exploreCommunities => 'Explore communities';

  @override
  String browsing(Object own) {
    return 'Browsing $own';
  }

  @override
  String get browseAnotherHomeserversDirectory =>
      'Browse another homeserver\'s directory';

  @override
  String couldntLoadSDirectory(Object own, Object errorText) {
    return 'Couldn\'t load $own\'s directory: $errorText';
  }

  @override
  String get tryAgain => 'Try again';

  @override
  String serversShowUpWhenTheirAdmins(Object own) {
    return 'Servers show up when their admins list them in $own\'s directory. Try another homeserver, like matrix.org.';
  }

  @override
  String get browseAHomeserver => 'Browse a homeserver';

  @override
  String get browse => 'Browse';

  @override
  String whichMiscordShowsButSomeOther(Object which, Object kinds) {
    return '$which $kinds, which Miscord shows but some other Matrix apps don\'t. A WebP copy shows everywhere; one that moves keeps only its first frame.';
  }

  @override
  String get keepAsItIs => 'Keep as it is';

  @override
  String add(Object packName) {
    return 'Add \"$packName\"?';
  }

  @override
  String get add2 => 'Add';

  @override
  String rename(Object shortcode) {
    return 'Rename :$shortcode:';
  }

  @override
  String get name => 'Name';

  @override
  String get renameThePack => 'Rename the pack';

  @override
  String remove(Object shortcode) {
    return 'Remove :$shortcode:?';
  }

  @override
  String get messagesThatAlreadyUseItKeep =>
      'Messages that already use it keep showing it.';

  @override
  String get remove2 => 'Remove';

  @override
  String get onlyPeopleWithPermissionToManage =>
      'Only people with permission to manage the server can change these.';

  @override
  String get noEmojiYet => 'No emoji yet';

  @override
  String get uploadAPictureToMakeThe =>
      'Upload a picture to make the first one.';

  @override
  String get findPacks => 'Find packs';

  @override
  String get upload => 'Upload';

  @override
  String get packOptions => 'Pack options';

  @override
  String get renamePack => 'Rename pack';

  @override
  String get changeIcon => 'Change icon';

  @override
  String get removeIcon => 'Remove icon';

  @override
  String get useInAllYourRooms => 'Use in all your rooms';

  @override
  String get onlyForYouTheseShowIn =>
      'Only for you: these show in your picker everywhere, not just in this server.';

  @override
  String remove3(Object shortcode) {
    return 'Remove :$shortcode:';
  }

  @override
  String get addEmoji => 'Add emoji';

  @override
  String get cropOrTurn => 'Crop or turn';

  @override
  String get emoji => 'Emoji';

  @override
  String addEmoji2(Object filesLength) {
    return 'Add $filesLength emoji';
  }

  @override
  String get aNewPack => 'A new pack';

  @override
  String get packName => 'Pack name';

  @override
  String add3(Object filesLength) {
    return 'Add $filesLength';
  }

  @override
  String get save => 'Save';

  @override
  String get withThisAccountStillSignedIn =>
      'With this account still signed in: it asks your new account into each server, channel and direct message it\'s in, and can give it your roles. The people there see the invite.';

  @override
  String get yourNewAccount => 'Your new account';

  @override
  String get chooseWhatToMove => 'Choose what to move…';

  @override
  String get stopMoving => 'Stop moving?';

  @override
  String get roomsAlreadyHandedOnStaySo =>
      'Rooms already handed on stay so. The rest stay with this account; you can move them later.';

  @override
  String get moveToAnotherAccount => 'Move to another account';

  @override
  String get move => 'Move';

  @override
  String fromToEachPlaceGetsAn(Object ownUserId, Object to) {
    return 'From $ownUserId to $to. Each place gets an invite saying you\'re moving, which the people there can see. Nothing is left: this account stays where it is until you leave.';
  }

  @override
  String get giveItYourRolesAndPower => 'Give it your roles and power';

  @override
  String get whereYouCanTheLevelYou =>
      'Where you can: the level you have in each place, and your roles in each server. Once it\'s level with you, this account can\'t take that back.';

  @override
  String get thisAccountIsntInAnythingYet =>
      'This account isn\'t in anything yet.';

  @override
  String nowOpenSwitchToItOr(Object to) {
    return 'Now open $to (switch to it, or sign in to it) and accept the invites. In Settings → Your data there, they can all be accepted at once.';
  }

  @override
  String leave(Object name) {
    return 'Leave $name';
  }

  @override
  String get askingToJoin => 'Asking to join…';

  @override
  String couldntOpen(Object room) {
    return 'Couldn\'t open $room';
  }

  @override
  String couldntFindACallIn(Object asked) {
    return 'Couldn\'t find a call in $asked';
  }

  @override
  String couldntJoinFromYourDiscordLink(Object errorText) {
    return 'Couldn\'t join from your Discord link: $errorText';
  }

  @override
  String get deleteChannel => 'Delete channel';

  @override
  String areYouSureYouWantTo(Object name) {
    return 'Are you sure you want to delete $name? Everyone you outrank is taken out of it and it closes for good, so it\'s gone for them too.';
  }

  @override
  String get deleteCategory => 'Delete category';

  @override
  String leave2(Object name) {
    return 'Leave \'$name\'';
  }

  @override
  String areYouSureYouWantTo2(Object name) {
    return 'Are you sure you want to leave $name? You\'ll need a new invite, or its link, to come back.';
  }

  @override
  String get leaveServer => 'Leave server';

  @override
  String get pickAChannelToStartChatting => 'Pick a channel to start chatting';

  @override
  String get reconnecting => 'Reconnecting…';

  @override
  String syncStopped(Object message) {
    return 'Sync stopped: $message';
  }

  @override
  String get decline => 'Decline';

  @override
  String get reportAsSpam => 'Report as spam';

  @override
  String get joiningAlsoJoinsTheServersSuggested =>
      'Joining also joins the server\'s suggested channels.';

  @override
  String get reportAsSpam2 => 'Report as spam?';

  @override
  String get yourHomeserversAdminsHearOfIt =>
      'Your homeserver\'s admins hear of it, and the request goes, its sender blocked.';

  @override
  String get whyOptional => 'Why (optional)';

  @override
  String get report => 'Report';

  @override
  String get linkedAccounts => 'LINKED ACCOUNTS';

  @override
  String get showThatAccountsAreTheSame =>
      'Show that accounts are the same person. Each one you pick shows the others on its profile, signed with a key kept on this device, and a new account can ask back into the old one\'s direct messages. An account you leave off shows nothing that ties it to the others.';

  @override
  String get signInWithYourMatrixAccount => 'Sign in with your Matrix account';

  @override
  String get back => 'Back';

  @override
  String get homeserver => 'Homeserver';

  @override
  String get continueLabel => 'Continue';

  @override
  String signsYouInOnItsOwn(Object hostOf) {
    return '$hostOf signs you in on its own page. Your password never passes through Miscord.';
  }

  @override
  String get signInWithAQrCode => 'Sign in with a QR code';

  @override
  String get useAPasswordInstead => 'Use a password instead';

  @override
  String get username => 'Username';

  @override
  String get password => 'Password';

  @override
  String get logIn => 'Log In';

  @override
  String get signInWithTheBrowserInstead => 'Sign in with the browser instead';

  @override
  String offersNoWayToSignIn(Object hostOf) {
    return '$hostOf offers no way to sign in that Miscord knows.';
  }

  @override
  String get createAnAccount => 'Create an account';

  @override
  String get proxy => 'Proxy';

  @override
  String get backToSigningIn => 'Back to signing in';

  @override
  String iAgreeToS(Object host) {
    return 'I agree to $host\'s';
  }

  @override
  String get createAccount => 'Create account';

  @override
  String get finishSigningInInYourBrowser =>
      'Finish signing in in your browser';

  @override
  String miscordCarriesOnOnceSendsYou(Object hostOf) {
    return 'Miscord carries on once $hostOf sends you back here.';
  }

  @override
  String get openTheBrowserAgain => 'Open the browser again';

  @override
  String get messageHeader => 'Message header';

  @override
  String get reset => 'Reset';

  @override
  String get clock => 'Clock';

  @override
  String get seconds => 'Seconds';

  @override
  String get moveUp => 'Move up';

  @override
  String get moveDown => 'Move down';

  @override
  String get dragToMove => 'Drag to move';

  @override
  String get moveToTheStart => 'Move to the start';

  @override
  String get moveToTheEnd => 'Move to the end';

  @override
  String get alwaysShown => 'Always shown';

  @override
  String couldntLookForPacks(Object errorText) {
    return 'Couldn\'t look for packs: $errorText';
  }

  @override
  String get emojiAndStickerPacksFromYour =>
      'Emoji and sticker packs from your servers and rooms. Use one in all your rooms, or copy it to your own emoji or a server you run. Packs made in Element, Cinny or FluffyChat work too.';

  @override
  String get pasteARoomsLinkOrAddress =>
      'Paste a room\'s link or address to see its packs';

  @override
  String get look => 'Look';

  @override
  String get searchPacksAndEmoji => 'Search packs and emoji';

  @override
  String get emojiPacks => 'Emoji packs';

  @override
  String get inYourPickerInEveryRoom => 'In your picker in every room';

  @override
  String get addToAServer => 'Add to a server';

  @override
  String get close => 'Close';

  @override
  String get useInAllMyRooms => 'Use in all my rooms';

  @override
  String onlyForYouAndNothingIs(Object roomName) {
    return 'Only for you, and nothing is copied: it stays $roomName\'s.';
  }

  @override
  String seeTheWholePack(Object imagesLength) {
    return 'See the whole pack ($imagesLength)';
  }

  @override
  String get preview => 'PREVIEW';

  @override
  String get profile => 'Profile';

  @override
  String get yourHomeserverDoesntSupportExtendedProfiles =>
      'Your homeserver doesn\'t support extended profiles yet, so only your name and avatar can be changed.';

  @override
  String get statusEmoji => 'Status emoji';

  @override
  String get clearStatus => 'Clear status';

  @override
  String get clearAfter => 'Clear after';

  @override
  String get showMyLocalTime => 'Show my local time';

  @override
  String get putsThisDevicesTimeZoneOn =>
      'Puts this device\'s time zone on your profile, so people can see what time it is for you. It follows you as you travel.';

  @override
  String get discardYourChanges => 'Discard your changes?';

  @override
  String get youHaventSavedThemAndTheyll =>
      'You haven\'t saved them, and they\'ll be lost.';

  @override
  String get keepEditing => 'Keep editing';

  @override
  String get discard => 'Discard';

  @override
  String get carefulYouHaveUnsavedChanges =>
      'Careful, you have unsaved changes!';

  @override
  String get saveChanges => 'Save changes';

  @override
  String couldntSignInThisWay(Object error) {
    return 'Couldn\'t sign in this way: $error';
  }

  @override
  String get signInAgain => 'Sign in again';

  @override
  String yourHomeserverEndedThisSessionEnter(Object userId) {
    return 'Your homeserver ended this session. Enter the password for $userId to carry on: this device keeps its messages and encryption keys.';
  }

  @override
  String get signIn => 'Sign in';

  @override
  String get signOutInstead => 'Sign out instead';

  @override
  String get useRolesToGroupTheServers =>
      'Use roles to group the server\'s members and give them permissions. A private channel can be opened to a role, so everyone with it can see it.';

  @override
  String get defaultPermissionsForEveryMember =>
      'Default permissions for every member';

  @override
  String get createRole => 'Create role';

  @override
  String get noRolesYet => 'No roles yet.';

  @override
  String get dragToOrderThemHigherRoles =>
      'Drag to order them: higher roles come first in the member list, and a role can do anything the roles below it can.';

  @override
  String get roles => 'Roles';

  @override
  String get moderator => 'Moderator';

  @override
  String get create => 'Create';

  @override
  String couldntSaveTheRole(Object errorText) {
    return 'Couldn\'t save the role: $errorText';
  }

  @override
  String addMembersTo(Object savedName) {
    return 'Add members to $savedName';
  }

  @override
  String delete(Object savedName) {
    return 'Delete $savedName?';
  }

  @override
  String get everyoneWithItLosesItAnd =>
      'Everyone with it loses it, and private channels it opened stay open only to the people and roles added to them.';

  @override
  String get delete2 => 'Delete';

  @override
  String get membersTakeTheColourOfTheir =>
      'Members take the colour of their highest role that has one.';

  @override
  String get allowAnyoneToMentionThisRole =>
      'Allow anyone to @mention this role';

  @override
  String get mentioningItNotifiesEveryoneWhoHas =>
      'Mentioning it notifies everyone who has it. People who can mention @room can mention any role.';

  @override
  String get addMembers => 'Add members';

  @override
  String get nobodyHasThisRoleYet => 'Nobody has this role yet.';

  @override
  String get deleteRole => 'Delete role';

  @override
  String get removeFromRole => 'Remove from role';

  @override
  String get searchMembers => 'Search members';

  @override
  String upgradeThe(Object what) {
    return 'Upgrade the $what';
  }

  @override
  String get upgrade => 'Upgrade';

  @override
  String get overview => 'Overview';

  @override
  String get joinNewMembersToThisChannel => 'Join new members to this channel';

  @override
  String get newcomersAreInItAsSoon =>
      'Newcomers are in it as soon as they join the server. Turned off, it waits in the channel list for them to join themselves. The welcome channel is always joined.';

  @override
  String get ageRestrictedChannel => 'Age-restricted channel';

  @override
  String get forAdultsMembersSayTheyre18 =>
      'For adults: members say they\'re 18 or over before it opens the first time, and its pictures and videos are blurred till tapped. Shown in Miscord; other Matrix apps don\'t know the mark.';

  @override
  String get noCategory => 'No category';

  @override
  String get itGoesAtTheBottomOf =>
      'It goes at the bottom of the category. Drag it in the channel list to put it somewhere else.';

  @override
  String get rolesThatCanSeeIt => 'Roles that can see it';

  @override
  String get everyoneWithTheseRolesIsLet =>
      'Everyone with these roles is let in, and anyone given one later.';

  @override
  String get rolePermissions => 'Role permissions';

  @override
  String get whatEachRoleCanDoHere =>
      'What each role can do here: who can post, react, mention @room and manage messages';

  @override
  String get linkPreviews => 'Link previews';

  @override
  String get showWhatLinkedPagesAreAbout =>
      'Show what linked pages are about, for everyone whose settings allow it here. Anyone can still choose for themselves from the channel\'s menu.';

  @override
  String get background => 'Background';

  @override
  String get aPictureBehindTheChannelsMessages =>
      'A picture behind the channel\'s messages, for everyone in Miscord. Anyone can set their own instead from the channel\'s menu, or turn them off in Settings → Appearance.';

  @override
  String get howLongEveryoneWaitsBetweenMessages =>
      'How long everyone waits between messages, unless they can manage messages. Miscord holds it; other Matrix apps don\'t know of it.';

  @override
  String get announcementChannel => 'Announcement channel';

  @override
  String get onlyRolesAllowedToPostHere =>
      'Only roles allowed to post here can, under Role permissions; everyone else reads.';

  @override
  String get aLineUnderTheServersName =>
      'A line under the server\'s name on its invites and guide.';

  @override
  String get whatTheServerIsAboutIn => 'What the server is about, in a line';

  @override
  String get behindTheServersGuideAndIts =>
      'Behind the server\'s guide, and its invites and links when anyone can read the server (Matrix shows others nothing more of a server they aren\'t in).';

  @override
  String get tintsTheServersChannelListFor =>
      'Tints the server\'s channel list for everyone using Miscord.';

  @override
  String upToLettersMembersCanWear(Object tagMax) {
    return 'Up to $tagMax letters members can wear beside their name everywhere, with a badge in the server\'s colours. Clear the letters to remove it.';
  }

  @override
  String get onlyPeopleInvited => 'Only people invited';

  @override
  String get membersInviteWhoeverTheyLikeNobody =>
      'Members invite whoever they like; nobody else gets in';

  @override
  String get anyoneCanAskToJoin => 'Anyone can ask to join';

  @override
  String get peopleWithTheLinkAskAnd =>
      'People with the link ask, and anyone who can invite lets them in';

  @override
  String get anyoneWithTheLink => 'Anyone with the link';

  @override
  String get theServersLinkOrAddressIs =>
      'The server\'s link or address is all anyone needs';

  @override
  String get showInDiscover => 'Show in Discover';

  @override
  String get theFirstChannel => 'The first channel';

  @override
  String get wherePeopleLandWhenTheyJoin =>
      'Where people land when they join, even if it isn\'t one everyone joins.';

  @override
  String get eachMembersOwnDefault => 'Each member\'s own default';

  @override
  String get allMessages => 'All messages';

  @override
  String get onlyMentions => 'Only @mentions';

  @override
  String get whatTheServersChannelsNotifyMembers =>
      'What the server\'s channels notify members for until they choose for themselves. Busy servers are quieter on mentions only.';

  @override
  String get groupMembersGiveThemPermissionsAnd =>
      'Group members, give them permissions and open private channels to them';

  @override
  String get bans => 'Bans';

  @override
  String get peopleBannedFromTheServerAnd =>
      'People banned from the server, and lifting a ban';

  @override
  String get automodAndJoinGate => 'AutoMod and join gate';

  @override
  String get blockedWordsLinksInvitesAndMass =>
      'Blocked words, links, invites and mass mentions; newcomers agree to the rules before posting';

  @override
  String get lockdown => 'Lockdown';

  @override
  String get duringARaidNobodyNewJoins =>
      'During a raid: nobody new joins, and newcomers can\'t post until it\'s lifted';

  @override
  String get movingFromDiscord => 'Moving from Discord';

  @override
  String get whoHasComeOverTellingEveryone =>
      'Who has come over, telling everyone how, and making Discord\'s side read only';

  @override
  String get bots => 'Bots';

  @override
  String get whoKickedBannedDeletedMessagesAnd =>
      'Who kicked, banned, deleted messages and changed roles and settings';

  @override
  String get emojiAndStickers => 'Emoji and stickers';

  @override
  String get transferOwnership => 'Transfer ownership';

  @override
  String get makeSomeoneElseAnOwnerOf =>
      'Make someone else an owner of the server, and step down if you like';

  @override
  String upgradeToRoomVersion(Object version) {
    return 'Upgrade to room version $version';
  }

  @override
  String itsOnVersionYourHomeserverMakes(Object version, Object version2) {
    return 'It\'s on version $version; your homeserver makes new rooms on $version2.';
  }

  @override
  String couldntTransferOwnership(Object errorText) {
    return 'Couldn\'t transfer ownership: $errorText';
  }

  @override
  String get weRecommendAnImageOfAt =>
      'We recommend an image of at least 512×512.';

  @override
  String get editGuide => 'Edit guide';

  @override
  String get noGuideYet => 'No guide yet';

  @override
  String get aGuideWelcomesNewcomersWithThe =>
      'A guide welcomes newcomers with the server\'s rules and the channels to start in.';

  @override
  String get setUpTheGuide => 'Set up the guide';

  @override
  String couldntSaveTheGuide(Object errorText) {
    return 'Couldn\'t save the guide: $errorText';
  }

  @override
  String get serverGuide => 'Server guide';

  @override
  String get welcomeHeresHowThingsWorkAround =>
      'Welcome! Here\'s how things work around here…';

  @override
  String get aRule => 'A rule';

  @override
  String get removeRule => 'Remove rule';

  @override
  String get addRule => 'Add rule';

  @override
  String get signOut => 'Sign out';

  @override
  String get sessions => 'Sessions';

  @override
  String get everywhereYourAccountIsSignedIn =>
      'Everywhere your account is signed in. Verified sessions can read your encrypted messages; sign out any you don\'t recognise.';

  @override
  String couldntLoadYourSessions(Object errorText) {
    return 'Couldn\'t load your sessions: $errorText';
  }

  @override
  String get youreNotSignedInAnywhereElse =>
      'You\'re not signed in anywhere else.';

  @override
  String get signOutOfAllOtherSessions => 'Sign out of all other sessions';

  @override
  String get linkANewDevice => 'Link a new device';

  @override
  String get signInOnAPhoneOr =>
      'Sign in on a phone or computer by scanning a code, already verified.';

  @override
  String get sessionsOnYourAccountPage => 'Sessions on your account page';

  @override
  String get yourHomeserverSignsSessionsOutThere =>
      'Your homeserver signs sessions out there, in the browser.';

  @override
  String get sessionOptions => 'Session options';

  @override
  String get rename2 => 'Rename';

  @override
  String get renameSession => 'Rename session';

  @override
  String get everyoneCheckingYourKeysCanSee =>
      'Everyone checking your keys can see this name.';

  @override
  String get confirmItsYou => 'Confirm it\'s you';

  @override
  String get settings => 'Settings';

  @override
  String get allAccountsDirectMessagesTogether =>
      'All accounts\' direct messages together';

  @override
  String get eachAccountsConversationsInOneList =>
      'Each account\'s conversations in one list, marked with whose they are. Opening one switches to its account.';

  @override
  String get nameAvatarBannerAccentColourStatus =>
      'Name, avatar, banner, accent colour, status and about me';

  @override
  String get yourEmoji => 'Your emoji';

  @override
  String get customEmojiAndStickersYouCan =>
      'Custom emoji and stickers you can use in every room';

  @override
  String get activity => 'Activity';

  @override
  String get shareWhatYoureListeningToAnd =>
      'Share what you\'re listening to and playing, and scrobble it';

  @override
  String get accountSecurity => 'Account & security';

  @override
  String get whereYoureSignedInSecureBackup =>
      'Where you\'re signed in, secure backup, your data, email and password';

  @override
  String get whereYoureSignedInVerifyRename =>
      'Where you\'re signed in: verify, rename or sign out';

  @override
  String get secureBackup => 'Secure backup';

  @override
  String get yourData => 'Your data';

  @override
  String get downloadItBringItInOr =>
      'Download it, bring it in, or move to another account';

  @override
  String get appearance => 'Appearance';

  @override
  String get themeAccentColourAppIconShapes =>
      'Theme, accent colour, app icon, shapes, chat font and accessibility';

  @override
  String get notifications => 'Notifications';

  @override
  String get howTheyArriveWhileMiscordIs =>
      'How they arrive while Miscord is closed, defaults, keywords and quiet hours';

  @override
  String get privacy => 'Privacy';

  @override
  String get typingReadReceiptsAndLinkPreviews =>
      'Typing, read receipts and link previews';

  @override
  String get aSocksOrHttpProxyOr =>
      'A SOCKS or HTTP proxy, or Tor, for networks that block Matrix';

  @override
  String get voiceVideo => 'Voice & Video';

  @override
  String get microphoneSpeakersAndCameraVolumesMic =>
      'Microphone, speakers and camera, volumes, mic test and noise suppression';

  @override
  String get startupTray => 'Startup & tray';

  @override
  String get openingMiscordWhenYouLogIn =>
      'Opening Miscord when you log in, and keeping it in the system tray';

  @override
  String get desktop => 'Desktop';

  @override
  String get scriptsAndShortcutsPhoneCallsStaying =>
      'Scripts and shortcuts, phone calls, staying awake and Do Not Disturb';

  @override
  String get messages => 'Messages';

  @override
  String get troubleshooting => 'Troubleshooting';

  @override
  String get theLogToSendAlongWhen =>
      'The log, to send along when something goes wrong';

  @override
  String get about => 'About';

  @override
  String get versionSourceCodeReleaseNotesAnd =>
      'Version, source code, release notes and open-source licences';

  @override
  String couldntChangeIt(Object errorText) {
    return 'Couldn\'t change it: $errorText';
  }

  @override
  String get chooseWhatNotifiesYouPerChannel =>
      'Choose what notifies you per channel, DM or server from its menu: right-click it, or long-press on a phone. Those choices are saved to your account, so other Matrix apps follow them too.';

  @override
  String get distributor => 'Distributor';

  @override
  String get callsRingAsAPopUp =>
      'Calls ring as a pop-up notification rather than full screen over the lock screen: Android hasn\'t allowed Miscord full-screen notifications.';

  @override
  String get allowFullScreenCalls => 'Allow full-screen calls';

  @override
  String get forConversationsYouHaventChosenA =>
      'For conversations you haven\'t chosen a level for.';

  @override
  String get whetherEachMessageAlertsOrA =>
      'Whether each message alerts, or a conversation\'s notification updates quietly once it\'s up. Mentions always get through. Servers and channels can have their own, from their menus.';

  @override
  String get messagesWithTheseWordsNotifyYou =>
      'Messages with these words notify you even where only @mentions do.';

  @override
  String get addAKeyword => 'Add a keyword';

  @override
  String get peopleAndConversationsThatAlwaysNotify =>
      'People and conversations that always notify you: even muted, in quiet hours, paused or set to Do Not Disturb, and every message. Your homeserver pushes them to all your devices, and other Matrix apps let them through too.';

  @override
  String get nobodyYetMakeSomeoneAVip =>
      'Nobody yet. Make someone a VIP from their profile or the member list, or a channel or DM from its menu.';

  @override
  String get quietWhileImAtTheComputer => 'Quiet while I\'m at the computer';

  @override
  String get notificationsHereWhileMiscordIsClosed =>
      'Notifications here, while Miscord is closed, don\'t make a sound when you were just active somewhere else. Needs your homeserver to share presence.';

  @override
  String get whatNotificationsShow => 'What notifications show';

  @override
  String get forScreensOthersCanSeeKept =>
      'For screens others can see. Kept on this device.';

  @override
  String get keepMessagesOffTheLockScreen =>
      'Keep messages off the lock screen';

  @override
  String get theyStillSoundAndShowOnce =>
      'They still sound, and show once your phone\'s unlocked.';

  @override
  String get toHideThemOnTheLock =>
      'To hide them on the lock screen, set Show Previews to When Unlocked in iOS Settings → Notifications → Miscord.';

  @override
  String get quietHours => 'Quiet hours';

  @override
  String get noNotificationsOnThisDeviceBetween =>
      'No notifications on this device between these times. Unread counts carry on.';

  @override
  String get from => 'From';

  @override
  String get syncWithDesktop => 'Sync with desktop';

  @override
  String get addThemeFile => 'Add theme file';

  @override
  String get openThemesFolder => 'Open themes folder';

  @override
  String get reloadThemes => 'Reload themes';

  @override
  String get theThemes => 'The theme\'s';

  @override
  String get yourDesktops => 'Your desktop\'s';

  @override
  String get yourOwn => 'Your own';

  @override
  String get messageDisplay => 'Message display';

  @override
  String get cozy => 'Cozy';

  @override
  String get compact => 'Compact';

  @override
  String get chatFont => 'Chat font';

  @override
  String get chatTextSize => 'Chat text size';

  @override
  String get spaceBetweenMessageGroups => 'Space between message groups';

  @override
  String get saturation => 'Saturation';

  @override
  String get reduceMotion => 'Reduce motion';

  @override
  String get messageEffects => 'Message effects';

  @override
  String get confettiSnowAndTheRestPlay =>
      'Confetti, snow and the rest play over the room as a message with them comes in, as sent with /confetti or a 🎉. Never while motion is reduced.';

  @override
  String get channelBackgrounds => 'Channel backgrounds';

  @override
  String get picturesBehindChannelsMessagesSetBy =>
      'Pictures behind channels\' messages: set by a server\'s admins, or by you from a channel\'s menu.';

  @override
  String get redditAppId => 'Reddit app ID';

  @override
  String get imgurClientId => 'Imgur Client ID';

  @override
  String get unblock => 'Unblock';

  @override
  String get theresNoSystemTrayHereSo =>
      'There\'s no system tray here, so closing the window quits Miscord. On GNOME, the AppIndicator extension adds one.';

  @override
  String get sendSmallerPictures => 'Send smaller pictures';

  @override
  String get bigPhotosGoAsASmaller =>
      'Big photos go as a smaller copy, at most 2048 pixels across, and without what\'s stored in them, such as where they were taken. Animated pictures stay as they are.';

  @override
  String get notChosenYetMiscordAsksOn =>
      'Not chosen yet: Miscord asks on your first download.';

  @override
  String get pickAnotherFolder => 'Pick another folder';

  @override
  String get systemLanguage => 'System language';

  @override
  String couldntReadTheLog(Object errorText) {
    return 'Couldn\'t read the log: $errorText';
  }

  @override
  String get miscordKeepsALogOfWhat =>
      'Miscord keeps a log of what it does, without your messages. If something goes wrong, sending it along helps find out why.';

  @override
  String get sendInAMessage => 'Send in a message';

  @override
  String get share => 'Share';

  @override
  String get openFolder => 'Open folder';

  @override
  String get pathCopied => 'Path copied';

  @override
  String get copyPath => 'Copy path';

  @override
  String get account => 'Account';

  @override
  String get emailAndPasswordOnYourHomeservers =>
      'Email and password, on your homeserver\'s page';

  @override
  String get finishOnYourAccountPageMiscord =>
      'Finish on your account page. Miscord signs out once it\'s done.';

  @override
  String get deleteAccount => 'Delete account';

  @override
  String get forGoodWhatGoesAndWhat =>
      'For good: what goes and what stays is said first';

  @override
  String couldntGetThoseEmoji(Object errorText) {
    return 'Couldn\'t get those emoji: $errorText';
  }

  @override
  String get howEmojiLookToYouOthers =>
      'How emoji look to you. Others see their own choice. Sets other than your device\'s are downloaded when picked.';

  @override
  String get thisDevicesEmojiArentAllIn =>
      'This device\'s emoji aren\'t all in colour here. Pick a set above to fix that.';

  @override
  String get voiceOnThisDeviceIsStill =>
      'Voice on this device is still to come: you can see who\'s in voice channels, but not join yet.';

  @override
  String get yourPhonePicksTheMicrophoneAnd =>
      'Your phone picks the microphone and speaker: a headset when one is connected, otherwise the speaker.';

  @override
  String couldntListDevices(Object errorText) {
    return 'Couldn\'t list devices: $errorText';
  }

  @override
  String get inputDevice => 'Input device';

  @override
  String get outputDevice => 'Output device';

  @override
  String get inputVolume => 'Input volume';

  @override
  String get outputVolume => 'Output volume';

  @override
  String get decideAutomatically => 'Decide automatically';

  @override
  String get voiceDetectionTellsYourSpeechFrom =>
      'Voice detection tells your speech from everything else.';

  @override
  String get youreHeardWhenTheMeterPasses =>
      'You\'re heard when the meter passes the line.';

  @override
  String db(Object round) {
    return '$round dB';
  }

  @override
  String get noiseSuppression => 'Noise suppression';

  @override
  String get takesOutFansKeyboardsAndBackground =>
      'Takes out fans, keyboards and background hum.';

  @override
  String get reduceRumbleAndPops => 'Reduce rumble and pops';

  @override
  String get filtersOutTheLowThumpsOf =>
      'Filters out the low thumps of desk knocks and breathing on the mic.';

  @override
  String get echoCancellation => 'Echo cancellation';

  @override
  String get keepsTheOthersFromHearingThemselves =>
      'Keeps the others from hearing themselves through your speakers.';

  @override
  String get automaticGainControl => 'Automatic gain control';

  @override
  String get evensOutYourVolumeWhenYoure =>
      'Evens out your volume when you\'re too quiet or too loud.';

  @override
  String get turnsOtherAppsDownWhileThe =>
      'Turns other apps down while the call is talking, such as music or a game.';

  @override
  String get turnDownBy => 'Turn down by';

  @override
  String get whenOthersSpeak => 'When others speak';

  @override
  String get whenISpeak => 'When I speak';

  @override
  String get callSounds => 'Call sounds';

  @override
  String get aChimeWhenSomeoneJoinsOr =>
      'A chime when someone joins or leaves, and when you mute or deafen.';

  @override
  String get holdTalkInTheCallBar => 'Hold Talk in the call bar to be heard.';

  @override
  String get clear => 'Clear';

  @override
  String couldntListCameras(Object errorText) {
    return 'Couldn\'t list cameras: $errorText';
  }

  @override
  String get theresNoCameraToUse => 'There\'s no camera to use.';

  @override
  String get camera => 'Camera';

  @override
  String get notConnected => 'Not connected';

  @override
  String get switchAccounts => 'Switch accounts';

  @override
  String get addAccount => 'Add account';

  @override
  String get dragToReorder => 'Drag to reorder';

  @override
  String get shareFromOtherAppsTo => 'Share from other apps to';

  @override
  String get theAccountsWhoseConversationsTheShare =>
      'The accounts whose conversations the share sheet offers.';

  @override
  String get itsQuietForNow => 'It\'s quiet for now';

  @override
  String get whenAFriendPlaysAGame =>
      'When a friend plays a game, listens to music or joins a voice channel, it shows here.';

  @override
  String get activeNow => 'Active now';

  @override
  String get open => 'Open';

  @override
  String get aGameOrPlayer => 'A game or player';

  @override
  String forget(Object gameName) {
    return 'Forget $gameName';
  }

  @override
  String get addAGame => 'Add a game';

  @override
  String get startItFirstAndItllBe =>
      'Start it first, and it\'ll be in the list';

  @override
  String get pickOneBelowOrTypeIts => 'Pick one below, or type its name';

  @override
  String get couldntSeeWhatsRunning => 'Couldn\'t see what\'s running';

  @override
  String get nothingRunningByThatName => 'Nothing running by that name';

  @override
  String get whatOthersSee => 'What others see';

  @override
  String privacyIn(Object serverName) {
    return 'Privacy in $serverName';
  }

  @override
  String get showWhatYourePlaying => 'Show what you\'re playing';

  @override
  String get membersCanShowWhatTheyrePlaying =>
      'Members can show what they\'re playing';

  @override
  String get forMembersWhoChooseServerBy =>
      'For members who choose server by server which servers see their music and games. Others show it on their profile, whatever this says';

  @override
  String get appLock => 'App lock';

  @override
  String get lock => 'Lock';

  @override
  String get unlockWithFingerprintOrFace => 'Unlock with fingerprint or face';

  @override
  String get changePin => 'Change PIN';

  @override
  String get lockNow => 'Lock now';

  @override
  String get chooseAPin => 'Choose a PIN';

  @override
  String toDigitsIfYouForgetIt(Object min, Object max) {
    return '$min to $max digits. If you forget it, Miscord can only sign you out.';
  }

  @override
  String get pin => 'PIN';

  @override
  String get again => 'Again';

  @override
  String get yourPin => 'Your PIN';

  @override
  String get ok => 'OK';

  @override
  String get serverRules => 'Server rules';

  @override
  String get readThemThenAgreeToPost => 'Read them, then agree to post here.';

  @override
  String get notNow => 'Not now';

  @override
  String get iAgree => 'I agree';

  @override
  String get automod => 'AutoMod';

  @override
  String get rulesForWhatMessagesMaySay =>
      'Rules for what messages may say, and for newcomers, enforced by your homeserver\'s AutoMod bot. Moderators are left alone. In encrypted channels it can\'t read messages, so only the join gate applies there.';

  @override
  String get checkMessagesAgainstTheRules => 'Check messages against the rules';

  @override
  String get rules => 'RULES';

  @override
  String get addARule => 'Add a rule';

  @override
  String get alerts => 'ALERTS';

  @override
  String get whereAutomodTellsModeratorsWhatIt =>
      'Where AutoMod tells moderators what it deleted or flagged';

  @override
  String get nowhere => 'Nowhere';

  @override
  String get joinGate => 'JOIN GATE';

  @override
  String get newcomersAgreeToTheRulesFirst =>
      'Newcomers agree to the rules first';

  @override
  String get untilTheyDoTheyCanRead =>
      'Until they do, they can read but not post. Changing the rules asks everyone again.';

  @override
  String get n1BeKind2NoSpam =>
      '1. Be kind.\n2. No spam or self-promotion.\n3. Keep it on topic.';

  @override
  String get markdownWorks => 'Markdown works';

  @override
  String get newcomersWaitBeforePosting => 'Newcomers wait before posting';

  @override
  String get then => 'THEN';

  @override
  String get yourHomeserverDoesntOfferAnyBots =>
      'Your homeserver doesn\'t offer any bots.';

  @override
  String botsYourHomeserverOffersForS(Object serverName) {
    return 'Bots your homeserver offers, for $serverName\'s channels.';
  }

  @override
  String get channels => 'Channels';

  @override
  String isOnItsWayToUse(Object bName) {
    return '$bName is on its way. To use it:';
  }

  @override
  String get theServerHasNoTextChannels =>
      'The server has no text channels yet.';

  @override
  String get subscribeInYourCalendar => 'Subscribe in your calendar';

  @override
  String get addToGoogleCalendar => 'Add to Google Calendar';

  @override
  String get openInMyCalendarApp => 'Open in my calendar app';

  @override
  String outlookThunderbirdAndOthersSubscribeFrom(Object name) {
    return 'Outlook, Thunderbird and others: subscribe \"from URL\" with this link. It\'s yours alone: anyone with it can see $name\'s events, so get a new one if it gets out.';
  }

  @override
  String get stopFeed => 'Stop feed';

  @override
  String get newLink => 'New link';

  @override
  String callLinkFor(Object channelName) {
    return 'Call link for $channelName';
  }

  @override
  String get anyoneWithTheLinkCanJoin =>
      'Anyone with the link can join this channel\'s call from a browser, without an account, as a guest. Share it only with people you\'d let in.';

  @override
  String get lasts => 'Lasts';

  @override
  String itWorksUntil(Object formatSendAt) {
    return 'It works until $formatSendAt.';
  }

  @override
  String get endTheLink => 'End the link';

  @override
  String get callSettings => 'Call settings';

  @override
  String get soundboard => 'Soundboard';

  @override
  String get volume => 'Volume';

  @override
  String get allVoiceVideoSettings => 'All voice & video settings';

  @override
  String get stop => 'Stop';

  @override
  String get notEndToEndEncryptedIt =>
      'Not end-to-end encrypted: it comes in through the server';

  @override
  String get notEndToEndEncrypted => 'Not end-to-end encrypted';

  @override
  String get muted => 'Muted';

  @override
  String get popOut => 'Pop out';

  @override
  String get backIntoMiscord => 'Back into Miscord';

  @override
  String get disconnect => 'Disconnect';

  @override
  String get theCallIsInItsOwn => 'The call is in its own window';

  @override
  String get showIt => 'Show it';

  @override
  String get bringItBack => 'Bring it back';

  @override
  String get backToTheCall => 'Back to the call';

  @override
  String get welcomeBack => 'Welcome back';

  @override
  String get dismiss => 'Dismiss';

  @override
  String get catchUp => 'Catch up';

  @override
  String couldntMarkRead(Object errorText) {
    return 'Couldn\'t mark read: $errorText';
  }

  @override
  String markedRead(Object name) {
    return 'Marked $name read';
  }

  @override
  String get undo => 'Undo';

  @override
  String get markAllRead => 'Mark all read';

  @override
  String get more => 'More';

  @override
  String get markReadAsIScrollPast => 'Mark read as I scroll past';

  @override
  String couldntLoadUnreads(Object errorText) {
    return 'Couldn\'t load unreads: $errorText';
  }

  @override
  String repliedIn(Object where) {
    return 'Replied in $where';
  }

  @override
  String get read => 'Read';

  @override
  String get markedUnread => 'Marked unread';

  @override
  String get earlierUnreadMessagesAreInThe =>
      'Earlier unread messages are in the channel';

  @override
  String get send => 'Send';

  @override
  String get inAThread => 'in a thread';

  @override
  String get pressAndDragChannelsAndCategories =>
      'Press and drag channels and categories to move them';

  @override
  String get serverGuide2 => 'Server Guide';

  @override
  String get events => 'Events';

  @override
  String get mentions => 'Mentions';

  @override
  String get search => 'Search';

  @override
  String get noChannelsYet => 'No channels yet';

  @override
  String get invitePeople => 'Invite people';

  @override
  String get requestsToJoin => 'Requests to join';

  @override
  String get createChannel => 'Create channel';

  @override
  String get ageRestricted => 'Age-restricted';

  @override
  String get join => 'Join';

  @override
  String get editChannel => 'Edit channel';

  @override
  String get all => 'All';

  @override
  String get workFamilyBots => 'Work, Family, Bots';

  @override
  String get findAConversation => 'Find a conversation';

  @override
  String get noConversationsYet => 'No conversations yet.';

  @override
  String get lookingForAGroup => 'Looking for a group';

  @override
  String get deleteYourAccount => 'Delete your account?';

  @override
  String goesForGoodThisCantBe(Object userId) {
    return '$userId goes for good. This can\'t be undone, by you or by your homeserver.';
  }

  @override
  String get wantACopyFirstSettingsYour =>
      'Want a copy first? Settings → Your data downloads it.';

  @override
  String get alsoHideMyMessagesFromAnyone =>
      'Also hide my messages from anyone who hasn\'t seen them';

  @override
  String get peopleWhoJoinLaterWontSee =>
      'People who join later won\'t see them. Those who already have them keep them.';

  @override
  String typeToConfirm(Object name) {
    return 'Type $name to confirm';
  }

  @override
  String get yourHomeserverDeletesAccountsOnIts =>
      'Your homeserver deletes accounts on its own page, which opens next. Miscord signs out here once it\'s done.';

  @override
  String get copy => 'Copy';

  @override
  String get copied => 'Copied';

  @override
  String get letProgramsHereControlMiscord =>
      'Let programs here control Miscord';

  @override
  String get findRoomsFromPlasmasSearch => 'Find rooms from Plasma\'s search';

  @override
  String get stayAwakeDuringCalls => 'Stay awake during calls';

  @override
  String get withKdeConnectMiscordHearsWhen =>
      'With KDE Connect, Miscord hears when your phone rings. What it does then:';

  @override
  String get itsPutBackWhenTheCalls =>
      'It\'s put back when the call\'s missed, or once it\'s over if KDE Connect\'s \"Pause media during calls\" is on (with resuming after) and Miscord shows in the media controls.';

  @override
  String get showInTheMediaControls => 'Show in the media controls';

  @override
  String get putPlasmasOnWithOurs => 'Put Plasma\'s on with ours';

  @override
  String get idleWhenTheScreenLocks => 'Idle when the screen locks';

  @override
  String get next => 'Next';

  @override
  String get changeBot => 'Change bot';

  @override
  String get openTheDeveloperPortal => 'Open the Developer Portal';

  @override
  String get theTokenGoesToYourMatrix =>
      'The token goes to your Matrix server\'s bridge, which signs in to Discord as the bot. Only a bot: never paste your own account\'s token.';

  @override
  String get addTheBotToADiscord => 'Add the bot to a Discord server';

  @override
  String get theBridgeIsntConnectedToDiscord =>
      'The bridge isn\'t connected to Discord just now. It keeps trying.';

  @override
  String get makingItsChannelsAndBringingIn =>
      'Making its channels and bringing in recent messages. A big server takes a minute.';

  @override
  String get broughtOverAlready => 'Brought over already';

  @override
  String whoHasComeOverToAnd(Object serverName) {
    return 'Who has come over to $serverName, and getting the rest here.';
  }

  @override
  String get couldntAskTheDiscordBridge => 'Couldn\'t ask the Discord bridge.';

  @override
  String isNow(Object userId) {
    return '  is now $userId';
  }

  @override
  String get postInDiscord => 'Post in Discord';

  @override
  String get dmEveryone => 'DM everyone';

  @override
  String get readOnlyOnDiscord => 'Read only on Discord';

  @override
  String get nobodyPostsThereButMiscordSo =>
      'Nobody posts there but Miscord, so everyone follows here. What\'s said here still shows there, and it\'s posted how to get your link.';

  @override
  String get yourInviteCodeIfItAsks => 'Your invite code, if it asks: ';

  @override
  String leave3(Object name) {
    return 'Leave $name?';
  }

  @override
  String get youWontGetItsMessagesAny =>
      'You won\'t get its messages any more, and someone will have to add you to come back.';

  @override
  String get leaveGroup => 'Leave group';

  @override
  String get renameGroup => 'Rename group';

  @override
  String get groupName => 'Group name';

  @override
  String get leaveItEmptyToNameIt =>
      'Leave it empty to name it after who\'s in it.';

  @override
  String mutualServers(Object mutualLength) {
    return 'MUTUAL SERVERS — $mutualLength';
  }

  @override
  String get noEmojiMatchThat => 'No emoji match that.';

  @override
  String get findThePerfectEmoji => 'Find the perfect emoji';

  @override
  String get skinTone => 'Skin tone';

  @override
  String get verifyByComparingEmoji => 'Verify by comparing emoji';

  @override
  String couldntVerify(Object errorText) {
    return 'Couldn\'t verify: $errorText';
  }

  @override
  String get accept => 'Accept';

  @override
  String get theyDontMatch => 'They don\'t match';

  @override
  String get theyMatch => 'They match';

  @override
  String get onDay => 'On day';

  @override
  String get onThe => 'On the';

  @override
  String get repeats => 'Repeats';

  @override
  String get every => 'Every';

  @override
  String get never => 'Never';

  @override
  String get onLabel => 'On';

  @override
  String get after => 'After';

  @override
  String get folderSettings => 'Folder settings';

  @override
  String get forwardTo => 'Forward to';

  @override
  String get searchChannelsAndConversations =>
      'Search channels and conversations';

  @override
  String get nowhereByThatName => 'Nowhere by that name.';

  @override
  String get addAMessageOptional => 'Add a message (optional)';

  @override
  String remove4(Object rowName) {
    return 'Remove $rowName?';
  }

  @override
  String get youllStopBeingFriendsOnBoth =>
      'You\'ll stop being friends on both sides. Your DM stays.';

  @override
  String get removeFriend => 'Remove friend';

  @override
  String get addFriend => 'Add friend';

  @override
  String get addFriend2 => 'ADD FRIEND';

  @override
  String get askSomeoneByTheirMatrixId =>
      'Ask someone by their Matrix ID. They\'ll get a DM invite marked as a friend request.';

  @override
  String get sendFriendRequest => 'Send friend request';

  @override
  String get friends => 'Friends';

  @override
  String get sent => 'Sent';

  @override
  String search2(Object searchName) {
    return 'Search $searchName';
  }

  @override
  String get favourites => 'Favourites';

  @override
  String get starAGifToKeepIt => 'Star a GIF to keep it here';

  @override
  String couldntReach(Object searchName) {
    return 'Couldn\'t reach $searchName';
  }

  @override
  String get retry => 'Retry';

  @override
  String get couldntLoadMoreRetry => 'Couldn\'t load more. Retry';

  @override
  String movedTo(Object who, Object new_) {
    return '$who moved to $new_';
  }

  @override
  String get andAsksBackIntoYourConversation =>
      ' and asks back into your conversation. Their accounts are linked by a signed key.';

  @override
  String get letThemIn => 'Let them in';

  @override
  String askedForSHistory(Object who, Object where) {
    return '$who asked for $where\'s history';
  }

  @override
  String get whatWasSaidThereBeforeThey =>
      ': what was said there before they joined.';

  @override
  String get sendIt => 'Send it';

  @override
  String get saved => 'Saved';

  @override
  String get upcoming => 'Upcoming';

  @override
  String invites2(Object invitesLength) {
    return 'Invites — $invitesLength';
  }

  @override
  String messageRequests(Object requestsLength) {
    return 'Message requests — $requestsLength';
  }

  @override
  String get makeAFolder => 'Make a folder';

  @override
  String get newMessage => 'New message';

  @override
  String get otherRooms => 'Other rooms';

  @override
  String get newFolderWithIt => 'New folder with it';

  @override
  String get leaveRoom => 'Leave room';

  @override
  String get findOrStartAConversation => 'Find or start a conversation';

  @override
  String onLabel2(Object userId) {
    return 'On $userId';
  }

  @override
  String couldntDoIt(Object errorText) {
    return 'Couldn\'t do it: $errorText';
  }

  @override
  String get onlySessionsTheirOwnersVerified =>
      'Only sessions their owners verified';

  @override
  String get noFriendsToAddYet => 'No friends to add yet.';

  @override
  String get anotherAppSetRulesOfIts =>
      'Another app set rules of its own. They stay as they are until you pick one of these.';

  @override
  String get nameExampleOrgOrExampleOrg => '@name:example.org or example.org';

  @override
  String get addMyFriends => 'Add my friends';

  @override
  String everyoneOn(Object myServer) {
    return 'Everyone on $myServer';
  }

  @override
  String get nobodyIsAskingToJoinRight => 'Nobody is asking to join right now.';

  @override
  String get turnAway => 'Turn away';

  @override
  String get letIn => 'Let in';

  @override
  String couldntLinkIt(Object errorText) {
    return 'Couldn\'t link it: $errorText';
  }

  @override
  String get openItAgain => 'Open it again';

  @override
  String linkPreviewsIn(Object room) {
    return 'Link previews in $room';
  }

  @override
  String get goByYourPrivacySettingsAnd =>
      'Go by your privacy settings and the room\'s';

  @override
  String get yourHomeserverFetchesEachLinkedPage =>
      'Your homeserver fetches each linked page, so it sees the links, even here if encrypted';

  @override
  String get off => 'Off';

  @override
  String get linksStayPlainLinks => 'Links stay plain links';

  @override
  String get whoCantPostWhileItLasts => 'Who can\'t post while it lasts';

  @override
  String get liftIt => 'Lift it';

  @override
  String get forgotYourPin => 'Forgot your PIN?';

  @override
  String get miscordCanSignEveryAccountOn =>
      'Miscord can sign every account on this device out and turn the lock off. Sign in again afterwards: with your recovery key or another device, your encrypted messages come back.';

  @override
  String get miscordIsLocked => 'Miscord is locked';

  @override
  String get fingerprintOrFace => 'Fingerprint or face';

  @override
  String get deleteADigit => 'Delete a digit';

  @override
  String get theyLeaveYourInboxForGood =>
      'They leave your inbox for good. The messages stay where they are.';

  @override
  String get clearAll => 'Clear all';

  @override
  String get loadOlderMentions => 'Load older mentions';

  @override
  String get jump => 'Jump';

  @override
  String get reasonOptional => 'Reason (optional)';

  @override
  String get theyAndTheServerSeeIt => 'They and the server see it';

  @override
  String get deleteTheirMessages => 'Delete their messages';

  @override
  String timeout(Object widgetName) {
    return 'Timeout $widgetName?';
  }

  @override
  String get theyCanReadButCantPost =>
      'They can read but can\'t post, react or join voice anywhere in the server until it ends. It ends by itself once someone who can manage roles has Miscord open.';

  @override
  String get theAuditLogKeepsIt => 'The audit log keeps it';

  @override
  String get timeout2 => 'Timeout';

  @override
  String get deleteMessage => 'Delete message?';

  @override
  String thisDeletesSMessageForEveryone(Object name) {
    return 'This deletes $name\'s message for everyone. It can\'t be undone.';
  }

  @override
  String get reportMessage => 'Report message?';

  @override
  String yourHomeserversAdminsGetTheMessage(Object name) {
    return 'Your homeserver\'s admins get the message and your reason. $name isn\'t told who reported it.';
  }

  @override
  String get nobodyIsBanned => 'Nobody is banned.';

  @override
  String peopleBannedFromLiftingABan(Object serverName) {
    return 'People banned from $serverName. Lifting a ban lets them back in by an invite or the link.';
  }

  @override
  String get unban => 'Unban';

  @override
  String thisMovedToANewVersion(Object what) {
    return 'This $what moved to a new version. ';
  }

  @override
  String pickOnePersonForADm(Object maxGroupDm) {
    return 'Pick one person for a DM, or up to $maxGroupDm for a group DM.';
  }

  @override
  String get nameOrUserServer => 'Name or @user:server';

  @override
  String get noteToSelf => 'Note to self';

  @override
  String get notesLinksAndDraftsOnlyYou =>
      'Notes, links and drafts only you can see';

  @override
  String get alwaysNotifyVip => 'Always notify (VIP)';

  @override
  String get notifyMeAbout => 'NOTIFY ME ABOUT';

  @override
  String delete3(Object widgetName) {
    return 'Delete \'$widgetName\'?';
  }

  @override
  String get everyoneIsTakenOutOfThe =>
      'Everyone is taken out of the server and all its channels, which close for good. Matrix keeps what was said on each member\'s homeserver, but nobody can get back in. This can\'t be undone.';

  @override
  String get typeTheServersNameToConfirm =>
      'Type the server\'s name to confirm';

  @override
  String get deleteServer => 'Delete server';

  @override
  String handTo(Object server, Object chosenName) {
    return 'Hand $server to $chosenName?';
  }

  @override
  String get stepDown => 'Step down';

  @override
  String get keepOnlyWhatYourRolesGive =>
      'Keep only what your roles give you. Unticked, you\'re both owners.';

  @override
  String whoShouldOwnTheyNeedTo(Object server) {
    return 'Who should own $server? They need to be in it.';
  }

  @override
  String get resize => 'Resize';

  @override
  String get listenAlong => 'Listen along';

  @override
  String onLabel3(Object site) {
    return 'On $site';
  }

  @override
  String get findIt => 'Find it';

  @override
  String get closeProfile => 'Close profile';

  @override
  String couldntKeepTheNote(Object errorText) {
    return 'Couldn\'t keep the note: $errorText';
  }

  @override
  String get clickToAddANote => 'Click to add a note';

  @override
  String get bothAccountsCarryAClaimSigned =>
      'Both accounts carry a claim signed by the same key';

  @override
  String get serverTag => 'Server tag';

  @override
  String copyUserId(Object userId) {
    return 'Copy user ID $userId';
  }

  @override
  String get copyUserId2 => 'Copy user ID';

  @override
  String get editProfile => 'Edit profile';

  @override
  String message(Object shown) {
    return 'Message $shown';
  }

  @override
  String get verified => 'Verified';

  @override
  String get notVerified => 'Not verified';

  @override
  String get addRole => 'Add role';

  @override
  String get setAStatus => 'Set a status';

  @override
  String couldntSaveIt(Object errorText) {
    return 'Couldn\'t save it: $errorText';
  }

  @override
  String get test => 'Test';

  @override
  String get whereWouldYouLikeToGo => 'Where would you like to go?';

  @override
  String get startWithForChannelsForPeople =>
      'Start with # for channels, @ for people, * for servers';

  @override
  String get reactionsToYourMessages => 'Reactions to your messages';

  @override
  String get neverInMutedConversationsYourHomeserver =>
      'Never in muted conversations. Your homeserver can\'t push these, so they come while Miscord is open or checking in the background.';

  @override
  String remove5(Object roleName) {
    return 'Remove $roleName';
  }

  @override
  String nobodyHereGoesBy(Object trim) {
    return 'Nobody here goes by “$trim”.';
  }

  @override
  String get message2 => 'Message';

  @override
  String unblock2(Object mName) {
    return 'Unblock $mName';
  }

  @override
  String get timedOut => 'Timed out';

  @override
  String get remindMe => 'Remind me';

  @override
  String couldntSaveThat(Object errorText) {
    return 'Couldn\'t save that: $errorText';
  }

  @override
  String get onAllYourDevices => 'On all your devices';

  @override
  String get nothingSavedYet => 'Nothing saved yet';

  @override
  String get saveAMessageFromItsMenu =>
      'Save a message from its menu to find it here on any of your devices, or have Miscord remind you of it later.';

  @override
  String remindsYou(Object formatSendAt) {
    return 'Reminds you $formatSendAt';
  }

  @override
  String get removeFromSaved => 'Remove from saved';

  @override
  String get listenbrainz => 'ListenBrainz';

  @override
  String get connect => 'Connect';

  @override
  String get lastFm => 'Last.fm';

  @override
  String get showWhatYourScrobblerSays => 'Show what your scrobbler says';

  @override
  String get aPlayerAsItNamesItself => 'A player, as it names itself';

  @override
  String get connectListenbrainz => 'Connect ListenBrainz';

  @override
  String get yourTokenIsOnListenbrainzOrg =>
      'Your token is on listenbrainz.org, under Settings';

  @override
  String get pasteItHere => 'Paste it here';

  @override
  String get forMalojaKoitoOrAnotherServer =>
      'For Maloja, Koito or another server that takes ListenBrainz\'s scrobbles, its API\'s address.';

  @override
  String get stopConnectingLastFm => 'Stop connecting Last.fm?';

  @override
  String get ifYouveApprovedMiscordOnLast =>
      'If you\'ve approved Miscord on Last.fm, it won\'t be connected; you\'ll have to start again.';

  @override
  String get connectLastFm => 'Connect Last.fm';

  @override
  String couldntAnswer(Object errorText) {
    return 'Couldn\'t answer: $errorText';
  }

  @override
  String cancel2(Object title) {
    return 'Cancel $title?';
  }

  @override
  String get itStaysOnEveryonesListFor =>
      'It stays on everyone\'s list for a day, marked cancelled, so nobody turns up for nothing.';

  @override
  String get keepIt => 'Keep it';

  @override
  String get cancelEvent => 'Cancel event';

  @override
  String skipOn(Object title, Object at) {
    return 'Skip $title on $at?';
  }

  @override
  String justIsLeftOutTheTimes(Object when) {
    return 'Just $when is left out. The times after it stay as they are.';
  }

  @override
  String get skipThisOne => 'Skip this one';

  @override
  String get createEvent => 'Create event';

  @override
  String get couldntLoadTheEvents => 'Couldn\'t load the events';

  @override
  String get nothingPlannedYet => 'Nothing planned yet';

  @override
  String get live => 'LIVE';

  @override
  String get addToCalendar => 'Add to calendar';

  @override
  String get editEvent => 'Edit event';

  @override
  String get interested => 'Interested';

  @override
  String get going => 'Going';

  @override
  String get custom => 'Custom…';

  @override
  String get noEndTime => 'No end time';

  @override
  String get voice => 'Voice';

  @override
  String get place => 'Place';

  @override
  String get link => 'Link';

  @override
  String get joesPlaceThePark => 'Joe\'s place, the park…';

  @override
  String get gameNight => 'Game night';

  @override
  String get whatsHappeningWhatToBringOptional =>
      'What\'s happening, what to bring (optional)';

  @override
  String get dontAnnounceIt => 'Don\'t announce it';

  @override
  String get postsTheEventThereAsA =>
      'Posts the event there as a card people can answer; other Matrix apps show it as text.';

  @override
  String get previousMonth => 'Previous month';

  @override
  String get nextMonth => 'Next month';

  @override
  String get eventsInAllYourServers => 'Events in all your servers';

  @override
  String get nothingComingUp => 'Nothing coming up';

  @override
  String get useYourProfiles => 'Use your profile\'s';

  @override
  String get serverProfile => 'Server profile';

  @override
  String howYouLookInAnythingLeft(Object serverName) {
    return 'How you look in $serverName. Anything left unset comes from your profile.';
  }

  @override
  String get wear => 'Wear';

  @override
  String couldntMoveIt(Object errorText) {
    return 'Couldn\'t move it: $errorText';
  }

  @override
  String couldntChangeTheFolder(Object errorText) {
    return 'Couldn\'t change the folder: $errorText';
  }

  @override
  String get home => 'Home';

  @override
  String get doneArranging => 'Done arranging';

  @override
  String get addAServer => 'Add a server';

  @override
  String sServer(Object ownerName) {
    return '$ownerName\'s server';
  }

  @override
  String get joinServer => 'Join server';

  @override
  String get createMyOwn => 'Create my own';

  @override
  String get startsWithGeneralAndAVoice =>
      'Starts with #general and a voice channel';

  @override
  String get haveAnInviteAlready => 'Have an invite already?';

  @override
  String get joinAServer => 'Join a server';

  @override
  String get bringOverADiscordServer => 'Bring over a Discord server';

  @override
  String get itsChannelsAndHistoryStillTalking =>
      'Its channels and history, still talking with Discord while people move';

  @override
  String get startFromATemplate => 'START FROM A TEMPLATE';

  @override
  String get upload2 => 'UPLOAD';

  @override
  String get onlyPeopleIInvite => 'Only people I invite';

  @override
  String get channelsAreEndToEndEncrypted =>
      'Channels are end-to-end encrypted';

  @override
  String get forCommunitiesChannelsArentEncrypted =>
      'For communities: channels aren\'t encrypted';

  @override
  String get orYourOwnLinkFromMiscord =>
      'or your own link from /miscord, in a Discord server that moved here';

  @override
  String get text => 'Text';

  @override
  String get sendMessagesImagesGifsEmojiOpinions =>
      'Send messages, images, GIFs, emoji, opinions and puns';

  @override
  String get hangOutTogetherByVoiceVideo =>
      'Hang out together by voice, video and screen sharing';

  @override
  String get privateChannel => 'Private channel';

  @override
  String get onlyPeopleYouAddWillBe =>
      'Only people you add will be able to see and join this channel.';

  @override
  String get createCategory => 'Create category';

  @override
  String get newCategory => 'New Category';

  @override
  String get privateCategory => 'Private category';

  @override
  String get onlyPeopleYouAddWillBe2 =>
      'Only people you add will be able to see this category and the channels you make in it.';

  @override
  String joinOnMatrix(Object name, Object link) {
    return 'Join $name on Matrix: $link';
  }

  @override
  String linkToCopied(Object name) {
    return 'Link to $name copied';
  }

  @override
  String get searchForFriendsOrUserServer =>
      'Search for friends, or @user:server';

  @override
  String get onDiscordSpeakingHereThroughThe =>
      'On Discord, speaking here through the bridge';

  @override
  String get discord => 'DISCORD';

  @override
  String get tag => 'TAG';

  @override
  String get noTag => 'no tag';

  @override
  String get noneOfYourServersHasA =>
      'None of your servers has a tag yet. A server\'s admins can make one in its settings.';

  @override
  String get shareTo => 'Share to';

  @override
  String get searchPeopleChannelsAndRooms =>
      'Search people, channels and rooms';

  @override
  String get setACustomStatus => 'Set a custom status';

  @override
  String get whatsUp => 'What\'s up?';

  @override
  String get putMyStatusOnMyMessages => 'Put my status on my messages';

  @override
  String get eachMessageKeepsTheStatusYou =>
      'Each message keeps the status you had when you sent it. Miscord shows it beside the time.';

  @override
  String get streamFromObs => 'Stream from OBS';

  @override
  String goLiveInYourStreamShows(Object channelName) {
    return 'Go live in $channelName: your stream shows in its call as your screen.';
  }

  @override
  String get inObs30OrNewerSettings =>
      'In OBS 30 or newer: Settings → Stream, Service WHIP, then paste the server and the key (as the bearer token). Start Streaming to go live, and stop it to stop.';

  @override
  String get yourStreamGoesOutAsObs =>
      'Your stream goes out as OBS encodes it, so set the encoder (H.264 is the safe choice) and a bitrate the people watching can keep up with. Keep the key to yourself: anyone with it can stream here as you.';

  @override
  String get removeKey => 'Remove key';

  @override
  String get newKey => 'New key';

  @override
  String get userSettings => 'User settings';

  @override
  String get verify => 'Verify';

  @override
  String verifying(Object other) {
    return 'Verifying $other';
  }

  @override
  String get putAside => 'Put aside';

  @override
  String get thisSessionsEncryptionKeysChangedSo =>
      'This session\'s encryption keys changed, so your other sessions can\'t trust it again. Sign in again to start a new session.';

  @override
  String get setUpBackup => 'Set up backup';

  @override
  String get sessionVerifiedOlderMessagesWillDecrypt =>
      'Session verified. Older messages will decrypt as they load.';

  @override
  String get verifyThisSession => 'Verify this session';

  @override
  String get enterTheRecoveryKeyElementCalls =>
      'Enter the recovery key (Element calls it the Security Key) or the recovery passphrase you set up for this account.';

  @override
  String get recoveryKeyOrPassphrase => 'Recovery key or passphrase';

  @override
  String get lostYourRecoveryKeyAndEvery =>
      'Lost your recovery key and every other session?';

  @override
  String get useAnotherDevice => 'Use another device';

  @override
  String get resetYourIdentity => 'Reset your identity';

  @override
  String get confirm => 'Confirm';

  @override
  String get openAccountPage => 'Open account page';

  @override
  String get passphraseOptional => 'Passphrase (optional)';

  @override
  String get somethingYoullRememberToUseInstead =>
      'Something you\'ll remember, to use instead of the key';

  @override
  String get iveSavedIt => 'I\'ve saved it';

  @override
  String newSignInToYourAccount(Object name) {
    return 'New sign-in to your account: $name. Was this you?';
  }

  @override
  String get yesVerifyIt => 'Yes, verify it';

  @override
  String get reviewSessions => 'Review sessions';

  @override
  String get itWasMe => 'It was me';

  @override
  String get mutedForYou => 'Muted for you';

  @override
  String get deafened => 'Deafened';

  @override
  String get endToEndEncrypted => 'End-to-end encrypted';

  @override
  String get shareYourScreen => 'SHARE YOUR SCREEN';

  @override
  String get holdToTalk => 'Hold to talk';

  @override
  String get talk => 'Talk';

  @override
  String get youNeedARoleWithThe =>
      'You need a role with the Connect permission to join. Ask a moderator for one.';

  @override
  String get leave4 => 'Leave';

  @override
  String get needsTheConnectPermission => 'Needs the Connect permission';

  @override
  String get joinVoice => 'Join voice';

  @override
  String get download => 'Download';

  @override
  String get playVideo => 'Play video';

  @override
  String get playingWithoutSoundTapForSound =>
      'Playing without sound · Tap for sound';

  @override
  String get gif => 'GIF';

  @override
  String get sendSilently => 'Send silently';

  @override
  String get sendLater => 'Send later…';

  @override
  String get uploadAFile => 'Upload a file';

  @override
  String get createAPoll => 'Create a poll';

  @override
  String get writeFullScreen => 'Write full screen';

  @override
  String get gifsAndStickers => 'GIFs and stickers';

  @override
  String get stickers => 'Stickers';

  @override
  String get recordAVoiceMessage => 'Record a voice message';

  @override
  String get replyingTo => 'Replying to ';

  @override
  String get readTheRules => 'Read the rules';

  @override
  String get backToTheChat => 'Back to the chat';

  @override
  String couldntLoadItsEarlierVersions(Object errorText) {
    return 'Couldn\'t load its earlier versions: $errorText';
  }

  @override
  String get itsEarlierVersionsArentToBe =>
      'Its earlier versions aren\'t to be had.';

  @override
  String get editHistory => 'Edit history';

  @override
  String picture(Object url) {
    return 'Picture: $url';
  }

  @override
  String get removeEmbeds => 'Remove embeds';

  @override
  String get coordinatesCopied => 'Coordinates copied';

  @override
  String get reportedToYourHomeserversAdminsThanks =>
      'Reported to your homeserver\'s admins. Thanks for letting them know.';

  @override
  String savedYoullBeReminded(Object formatSendAt) {
    return 'Saved. You\'ll be reminded $formatSendAt.';
  }

  @override
  String get couldntLoadOlderMessages => 'Couldn\'t load older messages';

  @override
  String get youreViewingOlderMessages => 'You\'re viewing older messages';

  @override
  String get jumpToPresent => 'Jump to present';

  @override
  String get newLabel => 'NEW';

  @override
  String get itWasUpgradedSeeTheMessages =>
      'It was upgraded: see the messages from before';

  @override
  String get selectText => 'Select text';

  @override
  String get addReaction => 'Add reaction';

  @override
  String sProfile(Object name) {
    return '$name\'s profile';
  }

  @override
  String get goToTheMessageItAnswers => 'Go to the message it answers';

  @override
  String get selectAll => 'Select all';

  @override
  String reactWith(Object r) {
    return 'React with $r';
  }

  @override
  String get superLabel => 'Super';

  @override
  String get superReaction => 'Super reaction';

  @override
  String get superReactionWithAnyEmoji => 'Super reaction with any emoji';

  @override
  String get encryption => 'Encryption';

  @override
  String get waveToSayHi => 'Wave to say hi';

  @override
  String failedToSend(Object message) {
    return 'Failed to send: $message';
  }

  @override
  String get description => 'Description';

  @override
  String get alt => 'ALT';

  @override
  String get editedSeeEarlierVersions => 'Edited: see earlier versions';

  @override
  String get seeEarlierVersions => 'See earlier versions';

  @override
  String sticker(Object body) {
    return '[sticker] $body';
  }

  @override
  String askedToVerify(Object to) {
    return 'Asked $to to verify';
  }

  @override
  String get messageDeleted => 'Message deleted';

  @override
  String get superReaction2 => 'Super reaction · ';

  @override
  String get reactedBy => 'reacted by ';

  @override
  String sticker2(Object filename) {
    return 'Sticker: $filename';
  }

  @override
  String picture2(Object filename) {
    return 'Picture: $filename';
  }

  @override
  String get couldntLoadTheImage => 'Couldn\'t load the image';

  @override
  String uploadingOf(Object formatBytes, Object formatBytes2) {
    return 'Uploading… $formatBytes of $formatBytes2';
  }

  @override
  String theirTimeWhenTheySentIt(Object theirs, Object theirs2, Object where) {
    return 'Their time when they sent it: $theirs, $theirs2 ($where)';
  }

  @override
  String get playbackSpeed => 'Playback speed';

  @override
  String get copyLink => 'Copy link';

  @override
  String get leavingMiscord => 'Leaving Miscord';

  @override
  String get thisLinkGoesTo => 'This link goes to';

  @override
  String get areYouSureYouWantTo3 => 'Are you sure you want to go there?';

  @override
  String get goBack => 'Go back';

  @override
  String get visitSite => 'Visit site';

  @override
  String get noPinnedMessages => 'No pinned messages';

  @override
  String get pinAMessageFromItsMenu =>
      'Pin a message from its menu to keep it here.';

  @override
  String get couldntLoadPinnedMessages => 'Couldn\'t load pinned messages';

  @override
  String get pinnedMessagesUnavailable => 'Pinned messages unavailable';

  @override
  String get theyMayHaveBeenDeletedOr =>
      'They may have been deleted, or sent before you joined.';

  @override
  String get pinnedMessages => 'Pinned messages';

  @override
  String get unpin => 'Unpin';

  @override
  String get endPoll => 'End poll';

  @override
  String get question => 'QUESTION';

  @override
  String get answers => 'ANSWERS';

  @override
  String get removeAnswer => 'Remove answer';

  @override
  String get addAnotherAnswer => 'Add another answer';

  @override
  String get duration => 'DURATION';

  @override
  String get allowMoreThanOneAnswer => 'Allow more than one answer';

  @override
  String get showResultsOnlyWhenItEnds => 'Show results only when it ends';

  @override
  String get anonymous => 'Anonymous';

  @override
  String get yourServerCountsTheVotesAnd =>
      'Your server counts the votes and shows only the totals. Votes from apps other than Miscord won\'t count.';

  @override
  String get comingSoon => 'Coming soon';

  @override
  String sale(Object saleEnds) {
    return 'Sale $saleEnds';
  }

  @override
  String steamDeck(Object deck) {
    return 'Steam Deck: $deck';
  }

  @override
  String metacritic(Object score) {
    return 'Metacritic $score';
  }

  @override
  String get verifiedByTheStore => 'Verified by the store';

  @override
  String get sensitiveMediaShow => 'Sensitive media · Show';

  @override
  String get fullScreen => 'Full screen';

  @override
  String openOn(Object site) {
    return 'Open on $site';
  }

  @override
  String get couldntLoadThePicture => 'Couldn\'t load the picture';

  @override
  String readBy(Object userIdsLength) {
    return 'Read by $userIdsLength';
  }

  @override
  String get couldntFindThatMessage => 'Couldn\'t find that message.';

  @override
  String get closeMemberList => 'Close member list';

  @override
  String couldntOpenThisRoom(Object errorText) {
    return 'Couldn\'t open this room: $errorText';
  }

  @override
  String youBlockedTheirMessagesDontReach(Object partnerName) {
    return 'You blocked $partnerName: their messages don\'t reach you.';
  }

  @override
  String get threads => 'Threads';

  @override
  String get searchCtrlF => 'Search (Ctrl+F)';

  @override
  String get searchMessages => 'Search messages';

  @override
  String get thatTimeHasAlreadyGone => 'That time has already gone.';

  @override
  String get seeAll => 'See all';

  @override
  String get sendingLater => 'Sending later';

  @override
  String get yourHomeserverCantHoldItSo =>
      'Your homeserver can\'t hold it, so this device sends it: Miscord has to be running then.';

  @override
  String get sendNow => 'Send now';

  @override
  String get edit => 'Edit';

  @override
  String get dontSend => 'Don\'t send';

  @override
  String get changeMessage => 'Change message';

  @override
  String sends(Object formatSendAt) {
    return 'Sends $formatSendAt';
  }

  @override
  String get changeTime => 'Change time';

  @override
  String get unreadMentions => 'Unread mentions';

  @override
  String couldntOpenThisThread(Object errorText) {
    return 'Couldn\'t open this thread: $errorText';
  }

  @override
  String get noThreadsYet => 'No threads yet';

  @override
  String get startOneFromAnyMessageWith =>
      'Start one from any message with \"Create thread\".';

  @override
  String get newReplies => 'New replies';

  @override
  String get severalPeople => 'Several people';

  @override
  String get areTyping => ' are typing…';

  @override
  String uploadTo(Object roomName) {
    return 'Upload to #$roomName';
  }

  @override
  String get addACommentBeforeSendingIf =>
      'Add a comment before sending, if you like.';

  @override
  String get describeThePicture => 'Describe the picture';

  @override
  String get forPeopleWhoCantSeeIt =>
      'For people who can\'t see it: screen readers read it out, and it shows when the picture\'s hovered or held.';

  @override
  String get whatsInIt => 'What\'s in it';

  @override
  String couldntOpenIt(Object message) {
    return 'Couldn\'t open it: $message';
  }

  @override
  String get slideToCancelUpToLock => 'Slide to cancel · up to lock';

  @override
  String get sendVoiceMessage => 'Send voice message';

  @override
  String get miscord => 'Miscord';

  @override
  String get copyVersion => 'Copy version';

  @override
  String get versionCopiedReadyToPasteIn =>
      'Version copied, ready to paste in a report';

  @override
  String get aMatrixChatClientWithDiscord =>
      'A Matrix chat client with Discord-style servers. Free and open source, under the MIT licence.';

  @override
  String get changelog => 'Changelog';

  @override
  String get sourceCode => 'Source code';

  @override
  String get miscordOnGithub => 'Miscord on GitHub';

  @override
  String get reportAProblem => 'Report a problem';

  @override
  String get orAskForSomethingTheLog =>
      'Or ask for something. The log, from Troubleshooting, helps';

  @override
  String get openSourceLicences => 'Open-source licences';

  @override
  String get ofTheLibrariesFontsAndData =>
      'Of the libraries, fonts and data Miscord is built from';

  @override
  String miscord2(Object label, Object platform) {
    return 'Miscord $label\n$platform';
  }

  @override
  String block(Object name) {
    return 'Block $name?';
  }

  @override
  String get theirMessagesAndInvitesWontReach =>
      'Their messages and invites won\'t reach you, anywhere you sign in, and nothing of theirs will notify you. They aren\'t told. You can unblock them in Settings → Privacy.';

  @override
  String get block2 => 'Block';

  @override
  String get none => 'None';

  @override
  String get messagesReadLikeThis => 'Messages read like this';

  @override
  String get tone => 'Tone';

  @override
  String get whereShouldDownloadsGo => 'Where should downloads go?';

  @override
  String get youCanChangeThisInSettings =>
      'You can change this in Settings → Messages.';

  @override
  String get keepGoing => 'Keep going';

  @override
  String get sensitiveTapToShow => 'Sensitive · tap to show';

  @override
  String isAgeRestricted(Object name) {
    return '$name is age-restricted';
  }

  @override
  String get theServersAdminsMarkedItFor =>
      'The server\'s admins marked it for adults: it may have content that isn\'t for everyone. Its pictures and videos stay blurred till you tap them.';

  @override
  String get im18OrOverOpenIt => 'I\'m 18 or over, open it';

  @override
  String get notForMe => 'Not for me';

  @override
  String get keyboardShortcuts => 'Keyboard shortcuts';

  @override
  String miscordIsOut(Object version) {
    return 'Miscord $version is out.';
  }

  @override
  String get whatsNew => 'What\'s new';

  @override
  String get stopDownloading => 'Stop downloading';

  @override
  String get restartNow => 'Restart now?';

  @override
  String get youllLeaveTheCallYoureIn =>
      'You\'ll leave the call you\'re in. Miscord opens again straight away, updated.';

  @override
  String get restart => 'Restart';

  @override
  String couldntUpdate(Object reason) {
    return 'Couldn\'t update: $reason.';
  }

  @override
  String whatsNewIn(Object version) {
    return 'What\'s new in $version';
  }

  @override
  String get checkForUpdates => 'Check for updates';

  @override
  String get onceADayMiscordAsksGithub =>
      'Once a day, Miscord asks GitHub for its latest release and shows a banner when there\'s a newer one. Nothing about you is sent, though GitHub sees your IP address.';

  @override
  String get checkNow => 'Check now';

  @override
  String get yourTagsOpenOnceThisDevice =>
      'Your tags open once this device has their key: verify it, or open Miscord on another of your devices.';

  @override
  String tagsFor(Object widgetName) {
    return 'Tags for $widgetName';
  }

  @override
  String get onlyYouSeeThemBesideTheir =>
      'Only you see them, beside their name. They\'re kept encrypted in your account.';

  @override
  String remove6(Object label) {
    return 'Remove $label';
  }

  @override
  String get addTag => 'Add tag';

  @override
  String get leaveFullScreen => 'Leave full screen';

  @override
  String get nice => 'Nice';

  @override
  String get thisVersion => 'This version';

  @override
  String edit2(Object label) {
    return 'Edit $label';
  }

  @override
  String get turnLeft => 'Turn left';

  @override
  String get turnRight => 'Turn right';

  @override
  String get flip => 'Flip';

  @override
  String get wholePicture => 'Whole picture';

  @override
  String get ink => 'Ink';

  @override
  String get dragOverWhatToHide => 'Drag over what to hide:';

  @override
  String get blur => 'Blur';

  @override
  String get blackOut => 'Black out';

  @override
  String get resetTone => 'Reset tone';
}

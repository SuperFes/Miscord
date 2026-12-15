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
}

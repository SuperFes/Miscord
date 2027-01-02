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
  String get otherServer => 'Other…';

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
  String get windowTitle => 'Window title';

  @override
  String get whatTheWindowsTitleSays =>
      'What Miscord\'s title says in Alt-Tab, the taskbar and window lists. \"Miscord\" always ends it.';

  @override
  String get titleUnreadCount => 'Unread count';

  @override
  String get titleChannel => 'Channel';

  @override
  String get titleServer => 'Server';

  @override
  String get titleCall => 'Call you\'re in';

  @override
  String get titleAccount => 'Account, with more than one';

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
      'A chime when someone joins or leaves or raises a hand, a sound for reactions, and when you mute or deafen.';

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
  String get linkedRole => 'Linked role';

  @override
  String get linkedRoleAbout =>
      'Give this role to whoever has a Connection of a kind on their profile that names their Matrix ID back, and take it when it stops. Your Miscord checks every few hours while it\'s open, asking each site as a profile\'s ✓ does; it gives and takes the role by itself, so it can\'t also be handed out by hand.';

  @override
  String get linkedRoleNone => 'Not linked';

  @override
  String linkedRoleFor(String site) {
    return 'A $site that links back';
  }

  @override
  String get coreNotALinkableKind =>
      'A role can\'t be linked to that kind of account.';

  @override
  String get membersLive => 'Live';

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
  String peopleInVoice(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count people in voice',
      one: '1 person in voice',
    );
    return '$_temp0';
  }

  @override
  String get webhooksAndFeeds => 'Webhooks and feeds';

  @override
  String get webhooksAndFeedsExplained =>
      'Post what other services send, and new entries of feeds';

  @override
  String get webhooks => 'Webhooks';

  @override
  String get webhooksExplained =>
      'Anything that can send a web request (CI, monitoring, a game server, a script) posts in this channel through a webhook\'s URL. Keep it secret: whoever has it can post here.';

  @override
  String get newWebhook => 'New webhook';

  @override
  String get webhookName => 'Name, shown on what it posts';

  @override
  String get noWebhooksYet => 'No webhooks yet.';

  @override
  String get webhookUrlCopied => 'Webhook URL copied';

  @override
  String get copyWebhookUrl => 'Copy URL';

  @override
  String get renameWebhook => 'Rename webhook';

  @override
  String get webhookUrlSecret =>
      'Its URL is secret: copy it into the service that posts';

  @override
  String get webhookUrlHidden =>
      'Only those who can change the channel see its URL';

  @override
  String get feeds => 'Feeds';

  @override
  String get feedsExplained =>
      'New entries of an RSS or Atom feed (a blog, a repo\'s releases, a status page) are posted in this channel, checked every ten minutes.';

  @override
  String get followAFeed => 'Follow a feed';

  @override
  String get noFeedsYet => 'No feeds yet.';

  @override
  String get renameFeed => 'Rename feed';

  @override
  String get feedLabel => 'Label';

  @override
  String get feedLabelOptional => 'Label (optional)';

  @override
  String get feedUrl => 'Feed address';

  @override
  String get feedUrlExplained =>
      'The address of an RSS or Atom feed. A GitHub repo\'s releases are at https://github.com/OWNER/REPO/releases.atom.';

  @override
  String get stopFollowing => 'Stop following';

  @override
  String get deleteWebhookBody =>
      'Its URL stops working, so whatever posts with it can\'t any more. Messages it posted stay.';

  @override
  String get stopFollowingFeedBody =>
      'Its new entries won\'t be posted here any more. Those already posted stay.';

  @override
  String get noHookshot =>
      'Your homeserver doesn\'t run hookshot, which keeps webhooks and feeds. A Miscord server in a box has it with HOOKSHOT=true.';

  @override
  String get webhookMadeExplained =>
      'Paste this URL into the service that should post here. It\'s shown to you and others who can change the channel; anyone who has it can post.';

  @override
  String followingFeed(String name) {
    return 'Following $name';
  }

  @override
  String deleteWebhookTitle(String name) {
    return 'Delete $name?';
  }

  @override
  String stopFollowingFeedTitle(String name) {
    return 'Stop following $name?';
  }

  @override
  String webhookMade(String name) {
    return '$name is ready';
  }

  @override
  String get workflowWhenGameServer => 'Game server status';

  @override
  String get workflowGameServerExplained =>
      'A card in the channel below shows whether your game server is up, who\'s playing and on which map, kept up to date every minute and pinned where the bot may. Only servers on the internet can be asked.';

  @override
  String get gameMinecraft => 'Minecraft';

  @override
  String get gameSteam => 'Steam (A2S)';

  @override
  String get gameServerAddress => 'Server address';

  @override
  String get gameServerAddressHintMinecraft =>
      'Its host, and :port if it isn\'t 25565. Java edition.';

  @override
  String get gameServerAddressHintSteam =>
      'Its host and query port (27015 if left out). Valve\'s games and most others on Steam answer.';

  @override
  String get gameServerName => 'Name on the card (optional)';

  @override
  String get gameServerUp => 'Up';

  @override
  String get gameServerDown => 'Not answering';

  @override
  String get copyServerAddress => 'Copy address';

  @override
  String get serverAddressCopied => 'Address copied';

  @override
  String workflowGameServer(String name) {
    return 'Status of $name';
  }

  @override
  String gameServerPlayers(String players, String max) {
    return '$players of $max playing';
  }

  @override
  String gameServerSince(String time) {
    return 'since $time';
  }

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

  @override
  String get atLeast8Characters => 'At least 8 characters';

  @override
  String get theTwoDontMatch => 'The two don\'t match';

  @override
  String savedToYourProfileSettingsKeep(
    Object where,
    Object settings,
    Object said,
  ) {
    return 'Saved to $where: your profile, $settings settings, $said. Keep the passphrase: the file can\'t be opened without it.';
  }

  @override
  String get gettingItReady => 'Getting it ready…';

  @override
  String savingMessagesConversationOfSoFar(
    Object conversation,
    Object conversations,
    Object number,
  ) {
    return 'Saving messages: conversation $conversation of $conversations, $number so far';
  }

  @override
  String get downloadYourData => 'Download your data';

  @override
  String get nonePicked => 'None picked';

  @override
  String get unlock => 'Unlock';

  @override
  String get setLabel => 'Set';

  @override
  String get unnamedRoom => 'Unnamed room';

  @override
  String get alreadyIn => 'Already in';

  @override
  String get askedThemToLetYouBack => 'Asked them to let you back in';

  @override
  String get askedThemToANewConversation => 'Asked them to a new conversation';

  @override
  String get takesAnInviteFromThem => 'Takes an invite from them';

  @override
  String get takesAnInviteAskSomeoneIn => 'Takes an invite: ask someone in it';

  @override
  String get profileNameAvatarAboutMe => 'Profile: name, avatar, about me';

  @override
  String settingsOfThemFromNotificationsTo(Object settings) {
    return 'Settings: $settings of them, from notifications to emoji';
  }

  @override
  String linkThisAccountWithToShow(Object userId) {
    return 'Link this account with $userId, to show they\'re the same person';
  }

  @override
  String get messageKeysToReadYourEncrypted =>
      'Message keys, to read your encrypted history';

  @override
  String get serversRoomsAndDirectMessages =>
      'Servers, rooms and direct messages';

  @override
  String get messagesKept => 'Messages kept';

  @override
  String get stopSearching => 'Stop searching';

  @override
  String get noMessages => 'No messages';

  @override
  String get nothingMatches => 'Nothing matches';

  @override
  String get asTheRoleHasIt => 'As the role has it';

  @override
  String get noPublicServersHereYet => 'No public servers here yet';

  @override
  String nothingMatches2(Object term) {
    return 'Nothing matches \"$term\"';
  }

  @override
  String get unnamedServer => 'Unnamed server';

  @override
  String get askToJoin => 'Ask to join';

  @override
  String get addAWebpCopyInstead => 'Add a WebP copy instead?';

  @override
  String get addWebpCopiesInstead => 'Add WebP copies instead?';

  @override
  String get useAWebpCopy => 'Use a WebP copy';

  @override
  String get useWebpCopies => 'Use WebP copies';

  @override
  String leftOut(Object s) {
    return 'Left out $s';
  }

  @override
  String get everyoneCanUseTheseInThe =>
      'Everyone can use these in the server\'s channels, as emoji in messages and reactions, or as stickers. Other Matrix apps that support image packs show them too.';

  @override
  String get yoursToUseInEveryRoom =>
      'Yours to use in every room, on all your devices.';

  @override
  String get emojiAndSticker => 'Emoji and sticker';

  @override
  String get alreadyUsedAbove => 'Already used above';

  @override
  String joinedCouldntBeTheyreStillIn(Object joined, Object failed) {
    return 'Joined $joined; $failed couldn\'t be. They\'re still in your invites.';
  }

  @override
  String get invitesFromYourOtherAccount => 'Invites from your other account';

  @override
  String get acceptThemAll => 'Accept them all';

  @override
  String alreadyThere(Object extra) {
    return 'Already there$extra';
  }

  @override
  String get onlySomeMembersMayInviteHere =>
      'Only some members may invite here: ask one';

  @override
  String get serversChannelsAndDirectMessages =>
      'Servers, channels and direct messages';

  @override
  String get startingNow => 'Starting now';

  @override
  String startsInHours(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Starts in $count hours',
      one: 'Starts in an hour',
    );
    return '$_temp0';
  }

  @override
  String get startsTomorrow => 'Starts tomorrow';

  @override
  String get noReminder => 'No reminder';

  @override
  String get remindAtStart => 'When it starts';

  @override
  String remindMinutesBefore(int count) {
    return '$count minutes before';
  }

  @override
  String remindHoursBefore(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count hours before',
      one: 'An hour before',
    );
    return '$_temp0';
  }

  @override
  String get remindDayBefore => 'A day before';

  @override
  String get eventReminders => 'Event reminders';

  @override
  String get eventRemindersHelp =>
      'For events you\'re going to or interested in, on this device. An event\'s card can pick differently for it.';

  @override
  String get plusLocation => 'Location';

  @override
  String get shareYourLocation => 'Share your location';

  @override
  String get sendWhereIAmNow => 'Send where I am now';

  @override
  String get sendWhereIAmNowHelp => 'One place, as it is now';

  @override
  String liveForMinutes(int count) {
    return 'Live for $count minutes';
  }

  @override
  String liveForHours(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Live for $count hours',
      one: 'Live for an hour',
    );
    return '$_temp0';
  }

  @override
  String get shareLiveHelp =>
      'A pin that moves as you do, until it runs out or you stop';

  @override
  String get findingWhereYouAre => 'Finding where you are…';

  @override
  String sharingLiveUntil(String time) {
    return 'Sharing your location live until $time';
  }

  @override
  String get stopSharingLocation => 'Stop sharing';

  @override
  String sharingLocationIn(String place) {
    return 'Sharing your location in $place';
  }

  @override
  String get channelLasts => 'Lasts';

  @override
  String get channelLastsHelp =>
      'A temporary channel goes away for everyone when its time is up';

  @override
  String get lastsForGood => 'For good';

  @override
  String lastsHours(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count hours',
      one: '1 hour',
    );
    return '$_temp0';
  }

  @override
  String lastsDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days',
      one: '1 day',
    );
    return '$_temp0';
  }

  @override
  String get lastsWeek => '1 week';

  @override
  String temporaryChannelEnds(String time) {
    return 'Temporary: goes away $time';
  }

  @override
  String startsInMinutes(Object inMinutes) {
    return 'Starts in $inMinutes minutes';
  }

  @override
  String areYouSureYouWantTo4(Object name) {
    return 'Are you sure you want to leave $name? It\'s private, so you\'ll need to be added again to come back.';
  }

  @override
  String areYouSureYouWantTo5(Object name) {
    return 'Are you sure you want to leave $name? It goes from your list, and unless anyone can join it, you\'ll need a new invite to come back.';
  }

  @override
  String get leaveChannel => 'Leave channel';

  @override
  String get call => 'Call';

  @override
  String get server => 'Server';

  @override
  String get conversation => 'Conversation';

  @override
  String get theServer => 'The server';

  @override
  String get unnamedCategory => 'Unnamed category';

  @override
  String get thisServer => 'This server';

  @override
  String declineAndBlock(Object inviter) {
    return 'Decline and block $inviter';
  }

  @override
  String youWereInvited(Object what) {
    return 'You were invited $what';
  }

  @override
  String get openItOnceToLinkIt => 'Open it once to link it';

  @override
  String get linkedWithAKeyThatIsnt =>
      'Linked with a key that isn\'t on this device; turning it on links it with this one\'s';

  @override
  String get pickAnotherToLinkItTo => 'Pick another to link it to';

  @override
  String signInDidntFinish(Object errorText) {
    return 'Sign-in didn\'t finish: $errorText';
  }

  @override
  String couldntAskAboutSigningUp(Object hostOf, Object errorText) {
    return 'Couldn\'t ask $hostOf about signing up: $errorText';
  }

  @override
  String couldntOpenABrowserOpenThis(Object url) {
    return 'Couldn\'t open a browser. Open this address yourself:\n$url';
  }

  @override
  String get welcomeToMiscord => 'Welcome to Miscord';

  @override
  String get addAnAccount => 'Add an account';

  @override
  String get continueInBrowser => 'Continue in browser';

  @override
  String continueWith(Object providerName) {
    return 'Continue with $providerName';
  }

  @override
  String get proxyOn => 'Proxy: on';

  @override
  String get useAProxyOrTor => 'Use a proxy or Tor';

  @override
  String isntTakingNewAccounts(Object host) {
    return '$host isn\'t taking new accounts.';
  }

  @override
  String asksForSomethingWhenSigningUp(Object host) {
    return '$host asks for something when signing up (such as a captcha or an email) that only its website does.';
  }

  @override
  String aNewAccountOn(Object host) {
    return 'A new account on $host.';
  }

  @override
  String inUse(Object name) {
    return '$name (in use)';
  }

  @override
  String get whatShowsInOrder => 'What shows, in order';

  @override
  String get offWhileServerTagsAreHidden =>
      'Off while server tags are hidden, under Other people\'s flair';

  @override
  String get theTime => 'The time';

  @override
  String get forEveryTimeInMiscordCozy =>
      'For every time in Miscord, cozy or compact.';

  @override
  String get fromTheLink => 'From the link';

  @override
  String get fromYourServers => 'From your servers';

  @override
  String get fromYourRooms => 'From your rooms';

  @override
  String get noPacksInYourRoomsYet => 'No packs in your rooms yet';

  @override
  String get noPacksMatch => 'No packs match';

  @override
  String get copyToMyEmoji => 'Copy to my emoji';

  @override
  String get oneOfYourOwn => 'One of your own';

  @override
  String fromIn(Object pName, Object w) {
    return 'From $pName in $w';
  }

  @override
  String get changeBanner => 'Change banner';

  @override
  String get changeAvatar => 'Change avatar';

  @override
  String get removeBanner => 'Remove banner';

  @override
  String get removeAvatar => 'Remove avatar';

  @override
  String get displayName => 'DISPLAY NAME';

  @override
  String get aWidePictureAcrossTheTop =>
      'A wide picture across the top of your card';

  @override
  String get accentColour => 'ACCENT COLOUR';

  @override
  String get tintsYourCard => 'Tints your card';

  @override
  String get nameColour => 'NAME COLOUR';

  @override
  String get yourNameInChatsUnlessA =>
      'Your name in chats, unless a role colours it';

  @override
  String get profileTheme => 'PROFILE THEME';

  @override
  String get twoColoursDownYourCard => 'Two colours down your card';

  @override
  String get avatarDecoration => 'AVATAR DECORATION';

  @override
  String get playsWhenSomeoneOpensYourCard =>
      'Plays when someone opens your card';

  @override
  String get profileEffect => 'PROFILE EFFECT';

  @override
  String get playsAcrossYourCardWhenSomeone =>
      'Plays across your card when someone opens it';

  @override
  String get behindYourNameInMemberLists => 'Behind your name in member lists';

  @override
  String get serverTag2 => 'SERVER TAG';

  @override
  String get besideYourNameEverywhere => 'Beside your name everywhere';

  @override
  String get aboutMe => 'ABOUT ME';

  @override
  String get tellPeopleALittleAboutYourself =>
      'Tell people a little about yourself';

  @override
  String get start => 'Start';

  @override
  String get top => 'Top';

  @override
  String get end => 'End';

  @override
  String get bottom => 'Bottom';

  @override
  String get noColour => 'No colour';

  @override
  String get onDark => 'On dark';

  @override
  String get onLight => 'On light';

  @override
  String get noDecoration => 'No decoration';

  @override
  String get noEffect => 'No effect';

  @override
  String get noNameplate => 'No nameplate';

  @override
  String get onADeviceYoureSignedIn =>
      'On a device you\'re signed in on, scan this: in Miscord on a phone, Settings → Scan a QR code; in Element X, link a new device.';

  @override
  String get typeTheTwoDigitsYourOther =>
      'Type the two digits your other device shows.';

  @override
  String get approveThisDeviceOnYourOther =>
      'Approve this device on your other one.';

  @override
  String get bringingOverYourKeysAndVerification =>
      'Bringing over your keys and verification…';

  @override
  String couldntSignIn(Object errorText) {
    return 'Couldn\'t sign in: $errorText';
  }

  @override
  String get roleName => 'Role name';

  @override
  String editRole(Object savedName) {
    return 'Edit role — $savedName';
  }

  @override
  String get roleColour => 'Role colour';

  @override
  String get whatEveryMemberOfTheServer =>
      'What every member of the server can do, whatever their roles.';

  @override
  String get matrixGivesEachPersonOnePower =>
      'Matrix gives each person one power level, so a role can also do anything the roles below it can.';

  @override
  String get everyoneAlreadyHasIt => 'Everyone already has it.';

  @override
  String get nobodyMatches => 'Nobody matches.';

  @override
  String add4(Object chosenLength) {
    return 'Add $chosenLength';
  }

  @override
  String get whoCanJoin => 'Who can join';

  @override
  String get inviteSplash => 'Invite splash';

  @override
  String get accentColour2 => 'Accent colour';

  @override
  String get callQuality => 'Call quality';

  @override
  String get voiceQuality => 'Voice';

  @override
  String get streamQuality => 'Shared screens';

  @override
  String get standardVoiceQuality => 'Standard (about 32 kbps)';

  @override
  String get noLimit => 'No limit';

  @override
  String get callQualityHint =>
      'Voice is what everyone in a call here sends at, from when they next join; a shared screen goes at the quality its sharer picks, up to the most set here. Higher takes more from everyone\'s connection. Element sends at its own.';

  @override
  String get serverCallQualityHint =>
      'The most this server\'s voice channels can be set to, as it\'s the server\'s bandwidth they use.';

  @override
  String kbpsValue(int n) {
    return '$n kbps';
  }

  @override
  String mbpsValue(int n) {
    return '$n Mbps';
  }

  @override
  String get slowMode => 'Slow mode';

  @override
  String get welcomeChannel => 'Welcome channel';

  @override
  String get defaultNotifications => 'Default notifications';

  @override
  String get serverSettings => 'Server settings';

  @override
  String get categorySettings => 'Category settings';

  @override
  String get channelSettings => 'Channel settings';

  @override
  String get serverName => 'Server name';

  @override
  String get categoryName => 'Category name';

  @override
  String get channelName => 'Channel name';

  @override
  String get channelTopic => 'Channel topic';

  @override
  String get whatsThisServerAbout => 'What\'s this server about?';

  @override
  String get letEveryoneKnowHowToUse =>
      'Let everyone know how to use this channel';

  @override
  String get onlyPeopleYouAddAndThe =>
      'Only people you add, and the roles you pick, can see this category and its channels that aren\'t private themselves.';

  @override
  String get onlyPeopleYouAddAndThe2 =>
      'Only people you add, and the roles you pick, can see and join this channel.';

  @override
  String get peopleAlreadyInItKeepIt =>
      'People already in it keep it. Add anyone else who should see it once it\'s saved.';

  @override
  String get everyoneInTheServerWillBe =>
      'Everyone in the server will be able to see and join it.';

  @override
  String get shownAboveTheChannels => 'Shown above the channels';

  @override
  String get shownBehindInvites => 'Shown behind invites';

  @override
  String get channelsMadeFromNowOnWont =>
      'Channels made from now on won\'t be encrypted. Ones that already are stay that way.';

  @override
  String get channelsMadeFromNowOnWill =>
      'Channels made from now on will be encrypted. Ones that aren\'t stay that way.';

  @override
  String get listItInYourHomeserversDirectory =>
      'List it in your homeserver\'s directory, where anyone can find it. Some homeservers only let their admins do this.';

  @override
  String get onlyServersAnyoneCanJoinOr =>
      'Only servers anyone can join, or ask to, can be listed.';

  @override
  String get peopleCanJoinByThisAddress =>
      'People can join by this address, and the server\'s link uses it. Leave it empty for none.';

  @override
  String change(Object noun) {
    return 'Change $noun';
  }

  @override
  String upload3(Object noun) {
    return 'Upload $noun';
  }

  @override
  String get uploadIcon => 'Upload icon';

  @override
  String get speaker => 'Speaker';

  @override
  String get getStarted => 'Get started';

  @override
  String get whatNewcomersReadFirstLeaveEverything =>
      'What newcomers read first. Leave everything empty to have no guide.';

  @override
  String upToChannelsForNewcomersTo(Object channelsMax) {
    return 'Up to $channelsMax channels for newcomers to start in, each with a line.';
  }

  @override
  String signOut2(Object deviceLabel) {
    return 'Sign out $deviceLabel?';
  }

  @override
  String noneOfThemHasBeenUsed(Object inDays) {
    return 'None of them has been used for $inDays days. Each will need to sign in again to read your messages.';
  }

  @override
  String get itWillNeedToSignIn =>
      'It will need to sign in again to read your messages. If it isn\'t verified, encrypted messages only it could read are lost.';

  @override
  String get eachOfThemWillNeedTo =>
      'Each of them will need to sign in again to read your messages.';

  @override
  String signedOut(Object deviceLabel) {
    return 'Signed out $deviceLabel.';
  }

  @override
  String signedOutSessions(Object devicesLength) {
    return 'Signed out $devicesLength sessions.';
  }

  @override
  String get finishSigningOutOnYourAccount =>
      'Finish signing out on your account page.';

  @override
  String get thisSession => 'This session';

  @override
  String otherSessions(Object othersLength) {
    return 'Other sessions — $othersLength';
  }

  @override
  String get signOutOfTheInactiveSession => 'Sign out of the inactive session';

  @override
  String signOutOfInactiveSessions(Object inactiveLength) {
    return 'Sign out of $inactiveLength inactive sessions';
  }

  @override
  String get noEncryption => 'No encryption';

  @override
  String lastActive(Object ago) {
    return 'Last active $ago';
  }

  @override
  String get pushNotifications => 'Push notifications';

  @override
  String get thatPasswordIsntRight => 'That password isn\'t right.';

  @override
  String get offSetItUpToKeep =>
      'Off: set it up to keep your encrypted messages when you sign in somewhere new';

  @override
  String get checkingForABackup =>
      'Checking whether your account has a backup…';

  @override
  String get onMakeANewRecoveryKey =>
      'On. Make a new recovery key if you lost yours or think someone else has it';

  @override
  String get appSettings => 'App settings';

  @override
  String get uploadsWhereDownloadsGoAndSpelling =>
      'Uploads, where downloads go, and spelling and grammar in the message box';

  @override
  String get uploadsAndSpellingAndGrammarIn =>
      'Uploads, and spelling and grammar in the message box';

  @override
  String get whenMiscordIsClosed => 'When Miscord is closed';

  @override
  String get onIphoneMessagesNotifyYouWhile =>
      'On iPhone, messages notify you while Miscord is open, and for a little while after you leave it, until iOS puts it to sleep. Event reminders still come, as they\'re set ahead of time.';

  @override
  String get onThisDeviceNotificationsShowWhile =>
      'On this device notifications show while Miscord is running.';

  @override
  String get installAUnifiedpushDistributorSuchAs =>
      'Install a UnifiedPush distributor, such as ntfy from F-Droid or Google Play, to use this.';

  @override
  String get directMessages => 'Direct messages';

  @override
  String get groupDmsAndChannels => 'Group DMs and channels';

  @override
  String get howOften => 'How often';

  @override
  String activeInTheLastMin(Object m) {
    return 'Active in the last $m min';
  }

  @override
  String get darkOrLightAsYourDesktop =>
      'Dark or light as your desktop is. Pick a theme for each.';

  @override
  String get turnOnToGoDarkOr =>
      'Turn on to go dark or light with your desktop.';

  @override
  String get whenItsDark => 'When it\'s dark';

  @override
  String get dark => 'Dark';

  @override
  String get whenItsLight => 'When it\'s light';

  @override
  String get light => 'Light';

  @override
  String get addYourOwnThemesAsJson =>
      'Add your own themes as JSON files in the themes folder: a name and colours, at least background, foreground and accent, or a gradient.';

  @override
  String get yourDesktopDoesntShareAnAccent =>
      'Your desktop doesn\'t share an accent colour.';

  @override
  String get appIcon => 'App icon';

  @override
  String get howMiscordLooksInYourApp =>
      'How Miscord looks in your app menu and launcher.';

  @override
  String get howIconsAvatarsButtonsAndPanels =>
      'How icons, avatars, buttons and panels are cut, on this device.';

  @override
  String get howMessagesAreLaidOutOn =>
      'How messages are laid out, on this device.';

  @override
  String get avatarsWithNamesAboveTheMessages =>
      'Avatars, with names above the messages.';

  @override
  String get moreOnScreenALineEach =>
      'More on screen: a line each, with the time and name beside it.';

  @override
  String get otherPeoplesFlair => 'Other people\'s flair';

  @override
  String get whatPeopleChooseToStandOut =>
      'What people choose to stand out with. Turned off, it isn\'t shown to you, anywhere in Miscord.';

  @override
  String get lessColourEverywhereInMiscordNames =>
      'Less colour everywhere in Miscord: names, roles, themes and pictures.';

  @override
  String get onBecauseYourSystemAsksFor =>
      'On, because your system asks for less motion.';

  @override
  String get avatarDecorationsAndOtherFlairStay =>
      'Avatar decorations and other flair stay still, and fewer things slide and fade.';

  @override
  String get onlyMine => 'Only mine';

  @override
  String get screenSecurity => 'Screen security';

  @override
  String get noScreenshotsOrScreenRecordingsOf =>
      'No screenshots or screen recordings of Miscord, and a blank card for it in the app switcher.';

  @override
  String get incognitoKeyboard => 'Incognito keyboard';

  @override
  String get asksTheKeyboardNotToLearn =>
      'Asks the keyboard not to learn from or suggest what you type in messages and searches. Most keyboards go along with it.';

  @override
  String get blurPicturesFromStrangers => 'Blur pictures from strangers';

  @override
  String get inDmsFromPeopleYouShare =>
      'In DMs from people you share no server with, pictures and videos stay blurred till you tap them. Kept on this device.';

  @override
  String get sendReadReceipts => 'Send read receipts';

  @override
  String get othersSeeHowFarYouveRead =>
      'Others see how far you\'ve read. Turned off, your receipts are private: your other devices still know what you\'ve read, nobody else does.';

  @override
  String get showReadReceipts => 'Show read receipts';

  @override
  String get littleFacesBesideMessagesShowWho =>
      'Little faces beside messages show who has read up to there. Just on this device; it doesn\'t change what others see of you.';

  @override
  String get showWhenYoureTyping => 'Show when you\'re typing';

  @override
  String get othersSeeTypingWhileYouWrite =>
      'Others see \"typing…\" while you write a message.';

  @override
  String get seeTheGifsOthersSend => 'See the GIFs others send.';

  @override
  String searchGifsAndStickersAndSee(Object label) {
    return 'Search GIFs and stickers, and see the ones others send. What you search for goes to $label.';
  }

  @override
  String gifsFrom(Object label) {
    return 'GIFs from $label';
  }

  @override
  String theSiteAGifComesFrom(Object what) {
    return '$what The site a GIF comes from sees your device\'s address when it loads. Turned off, GIFs show as links.';
  }

  @override
  String get searchGifsOn => 'Search GIFs on';

  @override
  String get cardsForLinksToCode => 'Cards for links to code';

  @override
  String get issuesPullRequestsCommitsAndLines =>
      'Issues, pull requests, commits and lines of code on GitHub, GitLab and Codeberg show as cards. Miscord asks the site about each link itself, so it sees your device\'s address and the link.';

  @override
  String get playLinkedVideosAndSongs => 'Play linked videos and songs';

  @override
  String get linksStraightToAVideoOr =>
      'Links straight to a video or audio file (.mp4, .webm, .mp3…) get a player in the message. Nothing is fetched until you press play; then the site sees your device\'s address.';

  @override
  String get playVideosInPostsByThemselves =>
      'Play videos in posts by themselves';

  @override
  String get videosPlayOnceAndGifsLoop =>
      'Videos play once and GIFs loop, without sound, while they\'re on screen; tap one for sound. Store trailers wait for play. Off, nothing is fetched until you press play.';

  @override
  String get blueskyPosts => 'Bluesky posts';

  @override
  String get linksToBlueskyPostsShowThe =>
      'Links to Bluesky posts show the post, its pictures and video. Miscord asks Bluesky about each link itself, so it sees your device\'s address and the link.';

  @override
  String get fediversePostsMastodonLemmyMisskeyPixelfed =>
      'Fediverse posts: Mastodon, Lemmy, Misskey, Pixelfed, PeerTube';

  @override
  String get linksToPostsOnMastodonLemmy =>
      'Links to posts on Mastodon, Lemmy, PieFed, Misskey, Pixelfed and servers like them, and to PeerTube videos, show the post, its pictures and video. Miscord asks the post\'s server about each link itself, so it sees your device\'s address and the link.';

  @override
  String get streamableVideos => 'Streamable videos';

  @override
  String get linksToStreamableVideosPlayIn =>
      'Links to Streamable videos play in the message. Miscord asks Streamable about each link itself, so it sees your device\'s address and the link.';

  @override
  String get youtubeVimeoTiktokTwitchMedalSpotify =>
      'YouTube, Vimeo, TikTok, Twitch, Medal, Spotify, SoundCloud and Bandcamp';

  @override
  String get embedSitesEach =>
      'Each site can be turned off by itself: its links then get an ordinary preview, and nothing is asked of it.';

  @override
  String get linksShowTheVideoOrSongs =>
      'Links show the video or song\'s picture, title and who made it; play opens it on the site. Miscord asks the site about each link itself, so it sees your device\'s address and the link.';

  @override
  String get playThemInMiscord => 'Play them in Miscord';

  @override
  String get playStartsTheSitesOwnPlayer =>
      'Play starts the site\'s own player in the message instead of opening the site. The site sees your device\'s address, as it would in a browser; nothing it stores is kept from one play to the next.';

  @override
  String get xTwitterPosts => 'X (Twitter) posts';

  @override
  String get linksToXPostsShowWho =>
      'Links to X posts show who wrote them and what they say. Miscord asks about each link itself, so whoever it asks sees your device\'s address and the link.';

  @override
  String get picturesAndVideoThroughFxtwitter =>
      'Pictures and video through FxTwitter';

  @override
  String get xOnlySharesAPostsText =>
      'X only shares a post\'s text for free. FxTwitter, a third-party service, has its pictures, video and counts, so Miscord asks it first; off, only X is asked.';

  @override
  String get instagramPosts => 'Instagram posts';

  @override
  String get linksToInstagramPostsAndReels =>
      'Links to Instagram posts and reels show who posted them, the caption, pictures and video, from the page Instagram makes for other sites to show a post on. Miscord asks Instagram about each link itself, so Instagram sees your device\'s address and the link.';

  @override
  String get tumblrPosts => 'Tumblr posts';

  @override
  String get linksToTumblrPostsShowThe =>
      'Links to Tumblr posts show the post, its pictures and video. Miscord asks Tumblr about each link itself, so it sees your device\'s address and the link.';

  @override
  String get pinterestDeviantartAndPixiv => 'Pinterest, DeviantArt and pixiv';

  @override
  String get linksToPinsAndArtworkShow =>
      'Links to pins and artwork show the picture, its title and who made it. Miscord asks the site about each link itself, so it sees your device\'s address and the link.';

  @override
  String get pixivOnlyShowsItsPicturesOn =>
      'pixiv only shows its pictures on its own pages. pixiv.re, a third-party service, fetches them for other apps, so it sees your device\'s address and the picture; off, pixiv cards have no pictures.';

  @override
  String get gameStores => 'Game stores';

  @override
  String get linksToGamesOnSteamEpic =>
      'Links to games on Steam, Epic, GOG, Xbox, PlayStation, Nintendo, Humble, itch.io and GamersGate show the price where you are, a sale and when it ends, the reviews and where it plays. Miscord asks the store about each link itself, so it sees your device\'s address and the link.';

  @override
  String get appStores => 'App stores';

  @override
  String get linksToAppsOnTheApp =>
      'Links to apps on the App Store, Flathub, the Snap Store, F-Droid, IzzyOnDroid, Homebrew, the AUR, Open VSX and JetBrains Marketplace show the app\'s icon, who makes it, its version, rating and screenshots, and how to install it. Miscord asks the store about each link itself, so it sees your device\'s address and the link. Microsoft Store apps come with the game stores.';

  @override
  String get redditAndImgurOnlyAnswerApps =>
      'Reddit and Imgur only answer apps with a key of their own. Bring yours and their posts show as cards too, asked from your device with your key; without one, their links get the ordinary preview.';

  @override
  String get whoCanInviteYou => 'Who can invite you';

  @override
  String get blockedPeople => 'Blocked people';

  @override
  String get nobodyBlockSomeoneFromTheirProfile =>
      'Nobody. Block someone from their profile, the member list or one of their messages.';

  @override
  String get historyForNewcomers => 'History for newcomers';

  @override
  String get someoneWhoJoinsAChannelAfter =>
      'Someone who joins a channel after you can\'t read what was said before. Their Miscord asks the people who were there for it, and yours can send it: only for channels that share history with new members, and only to a device its owner has verified.';

  @override
  String get openMiscordWhenYouLogIn => 'Open Miscord when you log in';

  @override
  String get soMessagesAndCallsReachYou =>
      'So messages and calls reach you without opening it.';

  @override
  String get startInTheTray => 'Start in the tray';

  @override
  String get whenItOpensAtLoginMiscord =>
      'When it opens at login, Miscord waits in the system tray instead of opening a window.';

  @override
  String get whenItOpensAtLoginMiscord2 =>
      'When it opens at login, Miscord waits in the system tray instead of opening a window, once there\'s a tray.';

  @override
  String get systemTray => 'System tray';

  @override
  String get closeToTheTray => 'Close to the tray';

  @override
  String get closingTheWindowKeepsMiscordRunning =>
      'Closing the window keeps Miscord running in the system tray, for notifications and calls. Quit from the tray\'s menu.';

  @override
  String get inYourDownloadsWhereYourFile =>
      'In your Downloads, where your file manager finds them';

  @override
  String get aFolderYouPick => 'A folder you pick';

  @override
  String get everyDownloadGoesThere => 'Every download goes there';

  @override
  String get theFolderIsGoneOrMiscord =>
      'The folder is gone, or Miscord may no longer use it: pick another';

  @override
  String get askEachTime => 'Ask each time';

  @override
  String get chooseThePlaceForEveryFile => 'Choose the place for every file';

  @override
  String get checkSpelling => 'Check spelling';

  @override
  String get misspelledWordsAreUnderlinedAsYou =>
      'Misspelled words are underlined as you type, by your keyboard\'s spell checker.';

  @override
  String get noDictionariesAreInstalledInstallHunspell =>
      'No dictionaries are installed. Install Hunspell dictionaries for your language (often a package called hunspell-en or similar), then restart Miscord.';

  @override
  String get misspelledWordsAreUnderlinedInRed =>
      'Misspelled words are underlined in red as you type; right-click one for suggestions.';

  @override
  String get checkGrammar => 'Check grammar';

  @override
  String get grammarAndStyleAreUnderlinedIn =>
      'Grammar and style are underlined in blue, by Harper, in English. It runs on this computer; nothing is sent anywhere.';

  @override
  String get installHarperHarperLsToHave =>
      'Install Harper (harper-ls) to have grammar checked too, in English. It runs on this computer; nothing is sent anywhere.';

  @override
  String notSetLinksGetTheOrdinary(Object site) {
    return 'Not set: $site links get the ordinary preview';
  }

  @override
  String setPostsShowAsCards(Object site) {
    return 'Set: $site posts show as cards';
  }

  @override
  String get change2 => 'Change';

  @override
  String get micTest => 'Mic test';

  @override
  String get miscordIsntAllowedToUseThe =>
      'Miscord isn\'t allowed to use the microphone. Allow it in Android\'s settings for the app.';

  @override
  String get youreHearingYourselfAsOthersWill =>
      'You\'re hearing yourself as others will, filters and all.';

  @override
  String get saySomethingTheBarLightsUp =>
      'Say something: the bar lights up when you\'d be heard.';

  @override
  String get stopHearingMyself => 'Stop hearing myself';

  @override
  String get hearMyself => 'Hear myself';

  @override
  String get inputMode => 'Input mode';

  @override
  String get voiceActivity => 'Voice activity';

  @override
  String get pushToTalk => 'Push to talk';

  @override
  String get inputSensitivity => 'Input sensitivity';

  @override
  String get voiceProcessing => 'Voice processing';

  @override
  String get shortcutAnywhere => 'Shortcut anywhere';

  @override
  String get notSetYourDesktopAsksFor =>
      'Not set: your desktop asks for the keys, or set them in its shortcut settings.';

  @override
  String get keyInAnyApp => 'Key, in any app';

  @override
  String get keyWhileMiscordIsFocused => 'Key while Miscord is focused';

  @override
  String get pressAKeyEscToCancel => 'Press a key… (Esc to cancel)';

  @override
  String couldntUseTheCamera(Object errorText) {
    return 'Couldn\'t use the camera: $errorText';
  }

  @override
  String get seeHowYouLookBeforeYou =>
      'See how you look before you turn it on.';

  @override
  String get stopVideoTest => 'Stop video test';

  @override
  String get testVideo => 'Test video';

  @override
  String get defaultLabel => 'Default';

  @override
  String get microphoneSpeaking => 'Microphone: speaking';

  @override
  String get microphoneQuiet => 'Microphone: quiet';

  @override
  String get aVoiceChannel => 'A voice channel';

  @override
  String get shareWhatYourePlaying => 'Share what you\'re playing';

  @override
  String get yourComputersSayWhatMusicOr =>
      'Your computers say what music or game is on, beside your status, on your profile and in other apps that show rich presence. Each device says only what it sees: a song paused on one doesn\'t hide one playing on another.';

  @override
  String get fromThePlayersOnYourComputer =>
      'From the players on your computer (Linux and Windows): Spotify, Elisa, foobar2000 and the like';

  @override
  String get musicInWebBrowsers => 'Music in web browsers';

  @override
  String get aBrowsersTabMayBeA =>
      'A browser\'s tab may be a video or a call rather than music, so it\'s off unless you want it';

  @override
  String get startedFromSteamLinuxAndWindows =>
      'Started from Steam (Linux and Windows), Lutris or Heroic on Linux, or one you\'ve added below. Games that tell Discord what they\'re doing are heard too, while no Discord is open';

  @override
  String get hearGamesWhileDiscordIsOpen =>
      'Hear games while Discord is open too';

  @override
  String get miscordKeepsListeningWhenDiscordOr =>
      'Miscord keeps listening when Discord (or Vesktop and the like) starts, and passes each game on to it just as the game said it, so both show what you\'re doing. Miscord has to start before Discord: when Discord was there first, games go to it alone.';

  @override
  String get onYourMessagesToo => 'On your messages too';

  @override
  String get eachMessageYouSendKeepsWhat =>
      'Each message you send keeps what was on as you sent it, for those who show it beside your name. It stays on the message after the song or game ends';

  @override
  String get whereItsShown => 'Where it\'s shown';

  @override
  String get serversYouChoose => 'Servers you choose';

  @override
  String get eachServerTurnedOnBelowSees =>
      'Each server turned on below sees it, in Miscord. Other apps, such as Element, see only your profile.';

  @override
  String get onYourProfileWhichEveryoneIn =>
      'On your profile, which everyone in a server or DM with you can see, in Miscord and in other apps such as Element.';

  @override
  String get yourProfile => 'Your profile';

  @override
  String get forDmsAndAnyoneWhoLooks =>
      'For DMs, and anyone who looks you up, in any app. Off, other apps don\'t see it at all';

  @override
  String get serversYouJoinLater => 'Servers you join later';

  @override
  String get whetherAServerYouJoinIs =>
      'Whether a server you join is shown it until you choose';

  @override
  String get itsAdminsHaventLetMembersShow =>
      'Its admins haven\'t let members show this there yet: it\'s in its server settings';

  @override
  String get neverShow => 'Never show';

  @override
  String get gamesAndPlayersByNameSuch =>
      'Games and players by name, such as \"Firefox\" or a game you\'d rather keep to yourself.';

  @override
  String showAgain(Object name) {
    return 'Show $name again';
  }

  @override
  String get gamesYouAdd => 'Games you add';

  @override
  String get aGameNoLauncherTellsUs =>
      'A game no launcher tells us about, known by its program. While it runs, it\'s shown by the name you give it, on each of your computers.';

  @override
  String get nameIt => 'Name it';

  @override
  String get youDontShareWhatYourePlaying =>
      'You don\'t share what you\'re playing: that\'s in Settings → Activity';

  @override
  String get itsAdminsHaventLetMembersShow2 =>
      'Its admins haven\'t let members show this here yet: it\'s in its server settings';

  @override
  String get musicAndGamesToThisServers =>
      'Music and games, to this server\'s members, in Miscord';

  @override
  String get turningItOffHereShowsIt =>
      'Turning it off here shows it only in the servers you choose, from Settings → Activity';

  @override
  String get turnTheLockOff => 'Turn the lock off';

  @override
  String get changeYourPin => 'Change your PIN';

  @override
  String get asSoonAsILeave => 'As soon as I leave';

  @override
  String get afterAnHourAway => 'After an hour away';

  @override
  String get afterAMinuteAway => 'After a minute away';

  @override
  String afterMinutesAway(Object m) {
    return 'After $m minutes away';
  }

  @override
  String get useYourFingerprintOrFaceFor =>
      'Use your fingerprint or face for Miscord';

  @override
  String atLeastDigits(Object min) {
    return 'At least $min digits';
  }

  @override
  String get thatsNotIt => 'That\'s not it';

  @override
  String couldntAgree(Object errorText) {
    return 'Couldn\'t agree: $errorText';
  }

  @override
  String couldntLoadAutomod(Object errorText) {
    return 'Couldn\'t load AutoMod: $errorText';
  }

  @override
  String couldntAddAutomod(Object errorText) {
    return 'Couldn\'t add AutoMod: $errorText';
  }

  @override
  String get writeTheRulesNewcomersAgreeTo =>
      'Write the rules newcomers agree to, or turn the join gate off.';

  @override
  String couldntSave(Object errorText) {
    return 'Couldn\'t save: $errorText';
  }

  @override
  String get yourHomeserverDoesntOfferAutomodsBot =>
      'Your homeserver doesn\'t offer AutoMod\'s bot, so these rules are kept but nothing enforces them.';

  @override
  String get automodIsntInThisServerYet => 'AutoMod isn\'t in this server yet.';

  @override
  String automodIsInOfThisServers(Object channelsLength) {
    return 'AutoMod is in $channelsLength of this server\'s rooms.';
  }

  @override
  String get addAutomod => 'Add AutoMod';

  @override
  String get addToEveryChannel => 'Add to every channel';

  @override
  String get noWait => 'No wait';

  @override
  String notAPattern(Object p) {
    return 'Not a pattern: $p';
  }

  @override
  String get addAtLeastOne => 'Add at least one.';

  @override
  String get nameOptional => 'Name (optional)';

  @override
  String get oneALineBadwordScamFree =>
      'One a line: badword, scam*, free nitro';

  @override
  String get allowedDomainsOneALineExample =>
      'Allowed domains, one a line: example.org';

  @override
  String get theirSubdomainsAreAllowedToo => 'Their subdomains are allowed too';

  @override
  String get mentionsAllowedInOneMessageRoom =>
      'Mentions allowed in one message (@room counts as one)';

  @override
  String get notInAnyChannel => 'Not in any channel';

  @override
  String add5(Object botName) {
    return 'Add $botName';
  }

  @override
  String get pickTheChannelsItsInUnticking =>
      'Pick the channels it\'s in. Unticking one takes it out.';

  @override
  String get nothingOnThisDeviceOpensThat =>
      'Nothing on this device opens that kind of link. Copy it instead.';

  @override
  String theFeedIsStoppedCalendarsSubscribed(Object name) {
    return 'The feed is stopped. Calendars subscribed to it stop getting $name\'s events.';
  }

  @override
  String yourCalendarAppShowsSEvents(Object name) {
    return 'Your calendar app shows $name\'s events and keeps them up to date: new ones, changes and cancellations show up there by themselves, within a few hours.';
  }

  @override
  String get startAgain => 'Start again';

  @override
  String couldntEndIt(Object errorText) {
    return 'Couldn\'t end it: $errorText';
  }

  @override
  String get makeALink => 'Make a link';

  @override
  String get speakers => 'Speakers';

  @override
  String get sound => 'Sound';

  @override
  String get takesOutFansKeyboardsAndHum => 'Takes out fans, keyboards and hum';

  @override
  String get deskKnocksAndBreathingOnThe =>
      'Desk knocks and breathing on the mic';

  @override
  String get othersDontHearThemselvesThroughYour =>
      'Others don\'t hear themselves through your speakers';

  @override
  String get automaticGain => 'Automatic gain';

  @override
  String get goLiveQuality => 'Quality';

  @override
  String goLiveQualityIs(String quality) {
    return 'Quality: $quality';
  }

  @override
  String goLiveResolution(int height, int fps) {
    return '${height}p, $fps fps';
  }

  @override
  String goLiveSource(int fps) {
    return 'Source, $fps fps';
  }

  @override
  String get musicMode => 'Music mode';

  @override
  String get musicModeHint =>
      'For an instrument or a game\'s sound: your microphone as it is, in stereo, without the processing below, at 128 kbps or better. Wear headphones';

  @override
  String get evensOutAQuietOrLoud => 'Evens out a quiet or loud voice';

  @override
  String unmute(Object name) {
    return 'Unmute $name';
  }

  @override
  String muteForYou(Object name) {
    return 'Mute $name for you';
  }

  @override
  String get everyoneInTheCallHearsIt => 'Everyone in the call hears it.';

  @override
  String get undeafenToPlaySounds => 'Undeafen to play sounds.';

  @override
  String get unmuteToPlaySoundsTheOthers =>
      'Unmute to play sounds: the others wouldn\'t hear them.';

  @override
  String get joinACallToPlaySounds => 'Join a call to play sounds.';

  @override
  String screensSound(Object errorText) {
    return 'Screen\'s sound: $errorText';
  }

  @override
  String couldntOpenAWindowForThe(Object errorText) {
    return 'Couldn\'t open a window for the call: $errorText';
  }

  @override
  String get yourStream => 'Your stream';

  @override
  String get yourScreen => 'Your screen';

  @override
  String get yourCamera => 'Your camera';

  @override
  String get streamVolume => 'Stream volume';

  @override
  String get unmute2 => 'Unmute';

  @override
  String get mute => 'Mute';

  @override
  String get undeafen => 'Undeafen';

  @override
  String get deafen => 'Deafen';

  @override
  String get everywhere => 'Everywhere';

  @override
  String get nothingNewHere => 'Nothing new here';

  @override
  String get youreAllCaughtUp => 'You\'re all caught up';

  @override
  String get pickAllToSeeTheRest => 'Pick All to see the rest.';

  @override
  String get newMessagesInYourChannelsAnd =>
      'New messages in your channels and DMs show up here until you\'ve read them. Muted ones stay out.';

  @override
  String message3(Object placeName) {
    return 'Message $placeName';
  }

  @override
  String get live2 => 'Live';

  @override
  String get unnamed => 'Unnamed';

  @override
  String get editCategory => 'Edit category';

  @override
  String get asTheServer => 'As the server';

  @override
  String get getACallLink => 'Get a call link';

  @override
  String get unknownChannel => 'Unknown channel';

  @override
  String get shareServer => 'Share server';

  @override
  String get copyServerLink => 'Copy server link';

  @override
  String get arrangeChannels => 'Arrange channels';

  @override
  String get serverActivity => 'Server activity';

  @override
  String get copyServerId => 'Copy server ID';

  @override
  String get newFolder => 'New folder';

  @override
  String get changeFolder => 'Change folder';

  @override
  String get everyOneOfThese => 'EVERY ONE OF THESE';

  @override
  String get oneToOneMessages => 'One-to-one messages';

  @override
  String get groupMessages => 'Group messages';

  @override
  String get roomsInNoServer => 'Rooms in no server';

  @override
  String get leaveOut => 'LEAVE OUT';

  @override
  String get makeIt => 'Make it';

  @override
  String get isAnyoneUpForAGame => 'Is anyone up for a game tonight?';

  @override
  String get thinkingAroundEight => 'Thinking around eight.';

  @override
  String get countMeInIllBringSnacks => 'Count me in! I\'ll bring snacks 🍿';

  @override
  String get theCrunch => 'The Crunch';

  @override
  String get enterYourPasswordToDeleteYour =>
      'Enter your password to delete your account. This is the last step.';

  @override
  String couldntDeleteIt(Object errorText) {
    return 'Couldn\'t delete it: $errorText';
  }

  @override
  String get whatGoes => 'What goes';

  @override
  String get youreSignedOutOnEveryDevice =>
      'You\'re signed out on every device, and Miscord forgets the account here.';

  @override
  String get youLeaveEveryServerChannelGroup =>
      'You leave every server, channel, group and DM.';

  @override
  String nobodyCanTakeAgainYouIncluded(Object userId) {
    return 'Nobody can take $userId again, you included.';
  }

  @override
  String get whatStays => 'What stays';

  @override
  String get messagesPicturesAndFilesYouSent =>
      'Messages, pictures and files you sent stay with everyone who has them, under your name. Deleting them one by one first is the only way to take them back.';

  @override
  String get serversCarryOnWithoutYouWhere =>
      'Servers carry on without you. Where you\'re the only admin, make someone else one first, or nobody can manage it afterwards.';

  @override
  String get continueOnYourAccountPage => 'Continue on your account page';

  @override
  String get scriptsAndShortcuts => 'Scripts and shortcuts';

  @override
  String get yourOwnProgramsOnThisComputer =>
      'Your own programs on this computer can mute and deafen, push to talk, leave the call, set your status and what you\'re playing, and open rooms; and see unread counts and whether you\'re in a call. Never your messages. For desktop shortcuts, Stream Deck and scripts.';

  @override
  String get programsCanAlsoUseDBus =>
      'Programs can also use D-Bus: app.miscord.miscord.Api on the session bus.';

  @override
  String get doNotDisturb => 'Do Not Disturb';

  @override
  String get yourChannelsDmsAndRoomsCome =>
      'Your channels, DMs and rooms come up in KRunner by name, and open here when picked.';

  @override
  String get theScreenDoesntDimLockOr =>
      'The screen doesn\'t dim, lock or sleep while you\'re in a call.';

  @override
  String get yourPhonesCalls => 'Your phone\'s calls';

  @override
  String get voiceMessagesAndVideosPlayingHere =>
      'Voice messages and videos playing here answer media keys and the desktop\'s media controls. So does your call: pausing it deafens you, playing it hears again, and KDE Connect pauses it while your phone rings.';

  @override
  String get followWindowsQuietTimes => 'Follow Windows\' quiet times';

  @override
  String get followTheDesktopsDoNotDisturb =>
      'Follow the desktop\'s Do Not Disturb';

  @override
  String get yourStatusTurnsToDoNot =>
      'Your status turns to Do Not Disturb while you present, or in Windows\' quiet hours, and back after.';

  @override
  String get yourStatusTurnsToDoNot2 =>
      'Your status turns to Do Not Disturb while Plasma\'s or GNOME\'s is on, and back after.';

  @override
  String get whileYoureOnDoNotDisturb =>
      'While you\'re on Do Not Disturb in Miscord, Plasma keeps its notifications quiet too.';

  @override
  String get othersSeeYouAsIdleAs =>
      'Others see you as idle as soon as you lock the screen, not ten minutes later.';

  @override
  String get serverMembersIntent => 'Server Members Intent';

  @override
  String get messageContentIntent => 'Message Content Intent';

  @override
  String couldntReachTheDiscordBridge(Object errorText) {
    return 'Couldn\'t reach the Discord bridge: $errorText';
  }

  @override
  String couldntTakeTheBotBack(Object errorText) {
    return 'Couldn\'t take the bot back: $errorText';
  }

  @override
  String couldntBringOver(Object guildName, Object errorText) {
    return 'Couldn\'t bring $guildName over: $errorText';
  }

  @override
  String couldntOpen2(Object url) {
    return 'Couldn\'t open $url';
  }

  @override
  String get pickTheServer => 'Pick the server';

  @override
  String get itArrivesWithItsChannelsAnd =>
      'It arrives with its channels and recent messages, and Discord\'s side keeps talking with this one while people move. First, the server needs a bot of its own: whoever owns it on Discord makes one, once.';

  @override
  String get openIt => 'Open it';

  @override
  String get bringOver => 'Bring over';

  @override
  String get inDiscordsDeveloperPortalMakeA =>
      'In Discord\'s Developer Portal, make a ';

  @override
  String get newApplication => 'New Application';

  @override
  String get namedForYourCommunity => ', named for your community.';

  @override
  String get andSave => ', and save.';

  @override
  String get stillUnderBot => 'Still under Bot, ';

  @override
  String get resetToken => 'Reset Token';

  @override
  String get copyItAndPasteItHere => ', copy it, and paste it here.';

  @override
  String get botToken => 'Bot token';

  @override
  String get serversTheBotIsIn => 'Servers the bot is in';

  @override
  String get waitingForTheBotToJoin =>
      'Waiting for the bot to join one: open the link above, pick your server in Discord and authorize it.';

  @override
  String get waitingForTheBotToJoin2 =>
      'Waiting for the bot to join one. Add it to your Discord server from its page in the Developer Portal (OAuth2, then URL Generator, with the bot scope), and it shows here.';

  @override
  String get postedInDiscord => 'Posted in Discord.';

  @override
  String get everyoneOnDiscordHasTheirLink =>
      'Everyone on Discord has their link already.';

  @override
  String get nobodyHasAskedForTheirLink =>
      'Nobody has asked for their link yet.';

  @override
  String get tellEveryone => 'TELL EVERYONE';

  @override
  String get dmsGoToEveryoneWhoHasnt =>
      'DMs go to everyone who hasn\'t moved or had one yet, a second apart.';

  @override
  String get discordsSide => 'DISCORD\'S SIDE';

  @override
  String get thisLinkHasBeenUsed => 'This link has been used';

  @override
  String joiningAs(Object guild, Object infoName) {
    return 'Joining $guild as $infoName';
  }

  @override
  String signInWithTheAccountThat(Object guild) {
    return 'Sign in with the account that used it, and $guild is there.';
  }

  @override
  String signInOrMakeAnAccount(Object guild) {
    return 'Sign in, or make an account, and you\'ll be in $guild with your roles.';
  }

  @override
  String get acceptFriendRequest => 'Accept friend request';

  @override
  String get ignoreFriendRequest => 'Ignore friend request';

  @override
  String get cancelFriendRequest => 'Cancel friend request';

  @override
  String get unpinFromSidebar => 'Unpin from sidebar';

  @override
  String get pinToSidebar => 'Pin to sidebar';

  @override
  String get closeDm => 'Close DM';

  @override
  String get frequentlyUsed => 'Frequently Used';

  @override
  String waitingForToAcceptTheRequest(Object other) {
    return 'Waiting for $other to accept. The request is in your DM with them.';
  }

  @override
  String openMiscordOrElementOnAnd(Object other) {
    return 'Open Miscord, or Element, on $other and accept the request there. It\'s waiting for you.';
  }

  @override
  String get anotherOfYourSessionsAsksTo =>
      'Another of your sessions asks to be verified, but this one can\'t vouch for it: it doesn\'t hold your account\'s keys, so matching emoji here wouldn\'t verify it. Accept on a session verified with your recovery key instead, or verify this one with the key first (Element calls it the Security Key).';

  @override
  String wantsToVerifyYouCompareThe(Object other) {
    return '$other wants to verify you. Compare the emoji together, in person or on a call, so you know nobody\'s in between.';
  }

  @override
  String get anotherOfYourSessionsAsksTo2 =>
      'Another of your sessions asks to be verified. Accept on this device only if you just asked for it.';

  @override
  String get gettingTheEmoji => 'Getting the emoji…';

  @override
  String checkThatSeesTheseEmojiIn(Object other) {
    return 'Check that $other sees these emoji, in this order.';
  }

  @override
  String checkThatShowsTheseEmojiIn(Object other) {
    return 'Check that $other shows these emoji, in this order.';
  }

  @override
  String waitingForToSayTheyMatch(Object other) {
    return 'Waiting for $other to say they match too…';
  }

  @override
  String get theyMatchWaitingForYourOther =>
      'They match. Waiting for your other session to vouch for this one…';

  @override
  String get theEmojiMatchedButThisSession =>
      'The emoji matched, but this session still isn\'t trusted. Your other session vouches for it only if it holds your account\'s keys: a session verified with the recovery key does, one verified by matching emoji doesn\'t. If yours was verified with the key, make sure both are on the latest Miscord and try again, and send the logs from both (Settings → Troubleshooting) if it still fails. Verifying here with your recovery key (Element calls it the Security Key) always works.';

  @override
  String isVerifiedTheirSessionsAreTrusted(Object other) {
    return '$other is verified. Their sessions are trusted, and you\'ll be told if that changes.';
  }

  @override
  String get verifiedYourSessionsTrustEachOther =>
      'Verified. Your sessions trust each other, and encrypted messages will decrypt here.';

  @override
  String get last => 'Last';

  @override
  String get folderName => 'Folder name';

  @override
  String get folderColour => 'Folder colour';

  @override
  String forwardedToPlaces(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Forwarded to $countString places.',
      one: 'Forwarded.',
    );
    return '$_temp0';
  }

  @override
  String couldntForwardIt(Object errorText) {
    return 'Couldn\'t forward it: $errorText';
  }

  @override
  String pickUpTo(Object maxTargets) {
    return 'Pick up to $maxTargets';
  }

  @override
  String get couldntAccept => 'Couldn\'t accept';

  @override
  String get couldntCancelIt => 'Couldn\'t cancel it';

  @override
  String get couldntIgnoreIt => 'Couldn\'t ignore it';

  @override
  String allFriends(Object listLength) {
    return 'All friends — $listLength';
  }

  @override
  String get pending => 'Pending';

  @override
  String get wantsToBeFriends => 'Wants to be friends';

  @override
  String get friendRequestSent => 'Friend request sent';

  @override
  String get ignore => 'Ignore';

  @override
  String get nobodysAround => 'Nobody\'s around';

  @override
  String get friendsWhoAreOnlineShowUp =>
      'Friends who are online show up here.';

  @override
  String get noFriendRequests => 'No friend requests';

  @override
  String get requestsYouSendOrGetWait =>
      'Requests you send or get wait here until they\'re answered.';

  @override
  String get noFriendsYet => 'No friends yet';

  @override
  String get addSomeoneByTheirMatrixId =>
      'Add someone by their Matrix ID, or from their profile or your DM with them.';

  @override
  String get trendingGifs => 'Trending GIFs';

  @override
  String get trendingStickers => 'Trending stickers';

  @override
  String noFor(Object what, Object query) {
    return 'No $what for “$query”';
  }

  @override
  String get removeFromFavourites => 'Remove from favourites';

  @override
  String get addToFavourites => 'Add to favourites';

  @override
  String get noConversationsYetStartOneWith =>
      'No conversations yet. Start one with +.';

  @override
  String nothingInNowPutConversationsIn(Object openName) {
    return 'Nothing in $openName now. Put conversations in it from their menu, or change it with a right click on its name.';
  }

  @override
  String inLabel(Object fName) {
    return 'In $fName';
  }

  @override
  String putIn(Object fName) {
    return 'Put in $fName';
  }

  @override
  String get withdrawVerification => 'Withdraw verification';

  @override
  String get encryptedMessagesGoOnlyToSessions =>
      'Encrypted messages go only to sessions their owner verified, and ones from unverified sessions aren\'t opened, so a session someone else added to an account can\'t read along. Accounts that never set up verification, as some bots and bridges, can\'t read what you send.';

  @override
  String get takesEffectWhenMiscordNextStarts =>
      'Takes effect when Miscord next starts.';

  @override
  String couldntLoadIt(Object errorText) {
    return 'Couldn\'t load it: $errorText';
  }

  @override
  String get keptWithYourAccountWhereYour =>
      'Kept with your account, where your homeserver can turn other invites away before they reach you. Any it still lets through wait with your message requests, without a notification.';

  @override
  String get strangersInvitesStillWaitApartAs =>
      'Strangers\' invites still wait apart, as message requests.';

  @override
  String get onlyPeopleAndServersIChoose => 'Only people and servers I choose';

  @override
  String get turnedAwayByHomeserversThatHave =>
      'Turned away by homeservers that have it (MSC4155); on others Miscord holds the rest back.';

  @override
  String get noNewDmsServersOrFriend =>
      'No new DMs, servers or friend requests by invite. Your homeserver\'s admins still can.';

  @override
  String everyoneOn2(Object s) {
    return 'Everyone on $s';
  }

  @override
  String get nobodyYetAddSomeoneBelow => 'Nobody yet: add someone below.';

  @override
  String get onTheNewDeviceChooseTo =>
      'On the new device, choose to sign in with a QR code, and scan this.';

  @override
  String get scanTheNewDevicesCodeInstead =>
      'Scan the new device\'s code instead';

  @override
  String get onTheNewDeviceSignInWith =>
      'On the new device, choose to sign in with a QR code, and point the camera at the code it shows.';

  @override
  String get showACodeInstead => 'Show a code instead';

  @override
  String get onTheNewDeviceEnterThese =>
      'On the new device, enter these two digits.';

  @override
  String get typeTheTwoDigitsTheNew =>
      'Type the two digits the new device shows.';

  @override
  String get approveTheNewDeviceOnThe =>
      'Approve the new device on the page that opened in your browser.';

  @override
  String get handingOverYourKeysAndVerification =>
      'Handing over your keys and verification…';

  @override
  String couldntLockItDown(Object errorText) {
    return 'Couldn\'t lock it down: $errorText';
  }

  @override
  String couldntLiftIt(Object errorText) {
    return 'Couldn\'t lift it: $errorText';
  }

  @override
  String get forARaidNobodyNewCan =>
      'For a raid: nobody new can join, by the server\'s link or by asking, and only moderators can invite. Those who joined just before it can\'t post until it\'s lifted. When it ends, who could join and invite goes back to how it was.';

  @override
  String get changeIt => 'Change it';

  @override
  String get howLong => 'How long';

  @override
  String get moderatorsCanAlwaysPostMembersWho =>
      'Moderators can always post. Members who were already here aren\'t affected.';

  @override
  String get onlyThoseWhoCanChangeWho =>
      'Only those who can change who joins the server and its roles can lock it down.';

  @override
  String get lockItDown => 'Lock it down';

  @override
  String tooManyTriesTryAgainIn(Object seconds) {
    return 'Too many tries. Try again in ${seconds}s.';
  }

  @override
  String get thatsNotIt2 => 'That\'s not it.';

  @override
  String get enterYourPin => 'Enter your PIN';

  @override
  String get clear1Mention => 'Clear 1 mention?';

  @override
  String clearMentions(Object count) {
    return 'Clear $count mentions?';
  }

  @override
  String get showAllMentions => 'Show all mentions';

  @override
  String get showUnreadOnly => 'Show unread only';

  @override
  String get noMentionsYet => 'No mentions yet';

  @override
  String get everyMentionHereHasBeenRead => 'Every mention here has been read.';

  @override
  String get whenSomeoneMentionsYouItShows =>
      'When someone @mentions you, it shows up here, even in encrypted channels.';

  @override
  String theyreTakenOutOfAndEvery(Object server) {
    return 'They\'re taken out of $server and every channel in it, and can\'t come back until the ban is lifted.';
  }

  @override
  String theyreTakenOutOfAndEvery2(Object server) {
    return 'They\'re taken out of $server and every channel in it. They can come back if invited, or by its link.';
  }

  @override
  String get ban => 'Ban';

  @override
  String get kick => 'Kick';

  @override
  String get onlyTheAdminsSeeIt => 'Only the admins see it';

  @override
  String get whatsSaidNowIsSaidThere => 'What\'s said now is said there.';

  @override
  String get itsAdminsUpgradedItJoinThe =>
      'Its admins upgraded it; join the new one to carry on.';

  @override
  String get goThere => 'Go there';

  @override
  String get joinTheNewVersion => 'Join the new version';

  @override
  String couldntStartTheConversation(Object errorText) {
    return 'Couldn\'t start the conversation: $errorText';
  }

  @override
  String couldntOpenYourNoteToSelf(Object errorText) {
    return 'Couldn\'t open your note to self: $errorText';
  }

  @override
  String get createGroupDm => 'Create group DM';

  @override
  String get searchPeopleYouShareARoom =>
      'Search people you share a room with, or type someone\'s full Matrix ID.';

  @override
  String get nobodyFoundTryTheirFullMatrix =>
      'Nobody found. Try their full Matrix ID, like @name:example.org.';

  @override
  String get markAsUnread => 'Mark as unread';

  @override
  String get markAsRead => 'Mark as read';

  @override
  String unmute3(Object noun) {
    return 'Unmute $noun';
  }

  @override
  String mute2(Object noun) {
    return 'Mute $noun';
  }

  @override
  String get linkPreviews2 => 'Link previews…';

  @override
  String becomesAnOwnerWithEveryPower(Object chosenName) {
    return '$chosenName becomes an owner, with every power over the server, its channels and roles. You created it, so Matrix keeps you an owner too.';
  }

  @override
  String becomesAnOwnerWithEveryPower2(Object chosenName) {
    return '$chosenName becomes an owner, with every power over the server, its channels and roles, including deleting it.';
  }

  @override
  String get nobodyElseIsInTheServer => 'Nobody else is in the server yet.';

  @override
  String get youtubeMusic => 'YouTube Music';

  @override
  String couldntGive(Object roleName, Object errorText) {
    return 'Couldn\'t give $roleName: $errorText';
  }

  @override
  String couldntTakeAway(Object roleName, Object errorText) {
    return 'Couldn\'t take $roleName away: $errorText';
  }

  @override
  String get localTime => 'LOCAL TIME';

  @override
  String get memberSince => 'MEMBER SINCE';

  @override
  String get alsoThem => 'ALSO THEM';

  @override
  String get nowOnMiscord => 'NOW ON MISCORD';

  @override
  String openProfileOf(Object name) {
    return 'Open $name\'s profile';
  }

  @override
  String nowKnownAs(Object name) {
    return 'now $name';
  }

  @override
  String get movedOverFromDiscord =>
      'Moved over from Discord: this is who they are here now';

  @override
  String get tagsOnlyYouCanSeeThem => 'TAGS (ONLY YOU CAN SEE THEM)';

  @override
  String get noteOnlyYouCanSeeIt => 'NOTE (ONLY YOU CAN SEE IT)';

  @override
  String get editCustomStatus => 'Edit custom status';

  @override
  String get makeVip => 'Make VIP';

  @override
  String get savedRestartMiscordToUseIt =>
      'Saved. Restart Miscord to use it: the connection to your homeserver was made without it.';

  @override
  String get everythingMiscordSendsCanGoThrough =>
      'Everything Miscord sends can go through a proxy: for networks that block Matrix, or to use Tor. Your homeserver then sees the proxy\'s address instead of yours.';

  @override
  String get connectDirectly => 'Connect directly.';

  @override
  String get throughTorRunningOnThisDevice =>
      'Through Tor running on this device: the Tor service, or Orbot on Android. Tor Browser\'s port is 9150.';

  @override
  String get anotherProxy => 'Another proxy';

  @override
  String get aSocks5OrHttpProxy => 'A SOCKS5 or HTTP proxy.';

  @override
  String get torsPort => 'Tor\'s port';

  @override
  String get usernameIfItAsksForOne => 'Username (if it asks for one)';

  @override
  String get letCallsConnectDirectly => 'Let calls connect directly';

  @override
  String get callsCantGoThroughAProxy =>
      'Calls can\'t go through a proxy. Off, they don\'t connect while it\'s on; on, the call server sees your device\'s address.';

  @override
  String get whileItsOnTheSitesOwn =>
      'While it\'s on, the sites\' own players don\'t play in messages (play opens the site), and pages that open in your browser, such as signing in, go the browser\'s own way.';

  @override
  String get typePartOfAChannelPerson =>
      'Type part of a channel, person or server name.';

  @override
  String get nowhereCalledThat => 'Nowhere called that.';

  @override
  String get removeTimeout => 'Remove timeout';

  @override
  String get notAVip => 'Not a VIP';

  @override
  String get makeVipAlwaysNotify => 'Make VIP: always notify';

  @override
  String get thisMessageCantBeFoundDeleted =>
      'This message can\'t be found: deleted, or in a room you left.';

  @override
  String get changeTheReminder => 'Change the reminder';

  @override
  String get whatThisComputerPlaysToldTo =>
      'What this computer plays, told to ListenBrainz or Last.fm as you listen, whether or not it\'s shared. Each of your devices tells what it plays itself, so nothing counts twice. A track counts once it\'s played for half its length or four minutes; ones under 30 seconds don\'t. What you connect is kept encrypted in your account, for your other devices.';

  @override
  String get yourComputersTellListenbrainzOrLast =>
      'Your computers tell ListenBrainz or Last.fm what they play. This phone can\'t see what other apps play, so it doesn\'t scrobble, but it can show what your scrobbler says you\'re playing. What you connect is kept encrypted in your account, for your other devices.';

  @override
  String get thisDeviceDoesntHaveTheKey =>
      'This device doesn\'t have the key to your scrobbling yet: open Miscord on another of your devices, or enter your recovery key, and it gets it.';

  @override
  String get theTokenStoppedWorkingConnectAgain =>
      'The token stopped working: connect again';

  @override
  String get lastFmStoppedTakingItConnect =>
      'Last.fm stopped taking it: connect again';

  @override
  String get leftToThePlayer => 'Left to the player';

  @override
  String get playersThatScrobbleOnTheirOwn =>
      'Players that scrobble on their own, such as Amarok or Spotify when they\'re connected themselves.';

  @override
  String scrobbleHere(Object name) {
    return 'Scrobble $name here';
  }

  @override
  String get serverIfNotListenbrainz => 'Server (if not ListenBrainz)';

  @override
  String get withAnApiKeyOfYour => 'With an API key of your own';

  @override
  String get approveMiscordOnLastFm => 'Approve Miscord on Last.fm';

  @override
  String get lastFmsPageIsOpenIn =>
      'Last.fm\'s page is open in your browser: choose \"Yes, allow access\" there, and this finishes by itself.';

  @override
  String get waitingForLastFm => 'Waiting for Last.fm';

  @override
  String get apiKey => 'API key';

  @override
  String get sharedSecret => 'Shared secret';

  @override
  String get serverIfNotLastFm => 'Server (if not Last.fm)';

  @override
  String get forLibreFmOrAnotherServer =>
      'For Libre.fm or another server that speaks Last.fm\'s API, its API\'s address.';

  @override
  String get planAGameNightAWatch =>
      'Plan a game night, a watch party or a meetup: everyone sees it here, and can say they\'re going.';

  @override
  String get whenSomethingsPlannedItShowsHere =>
      'When something\'s planned it shows here, and you can say you\'re going.';

  @override
  String get voiceChannel => 'Voice channel';

  @override
  String get doesntRepeat => 'Doesn\'t repeat';

  @override
  String get giveItAName => 'Give it a name.';

  @override
  String get itHasToEndAfterIt => 'It has to end after it starts.';

  @override
  String get endsOptional => 'Ends (optional)';

  @override
  String get announceIn => 'Announce in';

  @override
  String get newEvent => 'New event';

  @override
  String get eventsPlannedInYourServersShow =>
      'Events planned in your servers show here, soonest first.';

  @override
  String couldntLoadYourServerProfile(Object errorText) {
    return 'Couldn\'t load your server profile: $errorText';
  }

  @override
  String couldntSaveYourServerProfile(Object errorText) {
    return 'Couldn\'t save your server profile: $errorText';
  }

  @override
  String get aboutMe2 => 'About me';

  @override
  String get whatPeopleInThisServerShould =>
      'What people in this server should know about you';

  @override
  String get nameColour2 => 'Name colour';

  @override
  String get yourProfilesColour => 'Your profile\'s colour';

  @override
  String get besideYourNameEverywhereInPlace =>
      'Beside your name everywhere, in place of the tag you wear now.';

  @override
  String get besideYourNameEverywhereForEveryone =>
      'Beside your name everywhere, for everyone to see.';

  @override
  String get arrangeServers => 'Arrange servers';

  @override
  String get removeFromFolder => 'Remove from folder';

  @override
  String get ungroupFolder => 'Ungroup folder';

  @override
  String get directMessage => 'Direct message';

  @override
  String get couldntCreateTheServer => 'Couldn\'t create the server';

  @override
  String get couldntJoin4 => 'Couldn\'t join';

  @override
  String get customizeYourServer => 'Customize your server';

  @override
  String get yourServerIsWhereYouAnd =>
      'Your server is where you and your friends hang out. Make your own, or join one you\'ve been sent.';

  @override
  String giveItANameAndAn(Object title, Object channels) {
    return '$title: $channels. Give it a name and an icon.';
  }

  @override
  String get giveYourNewServerAPersonality =>
      'Give your new server a personality with a name and an icon.';

  @override
  String get enterAnInviteLinkOrA =>
      'Enter an invite link or a server\'s address.';

  @override
  String get chooseAnIcon => 'Choose an icon';

  @override
  String get changeTheIcon => 'Change the icon';

  @override
  String get inviteLinkOrAddress => 'Invite link or address';

  @override
  String get theyLookLike => 'They look like';

  @override
  String couldntCreateTheChannel(Object errorText) {
    return 'Couldn\'t create the channel: $errorText';
  }

  @override
  String get channelType => 'Channel type';

  @override
  String get newChannel => 'New Channel';

  @override
  String couldntCreateTheCategory(Object errorText) {
    return 'Couldn\'t create the category: $errorText';
  }

  @override
  String onlyPeopleWhoAreInvitedCan(Object name) {
    return 'Only people who are invited can join $name.';
  }

  @override
  String couldntGetItsLink(Object errorText) {
    return 'Couldn\'t get its link: $errorText';
  }

  @override
  String addMembersTo2(Object name) {
    return 'Add members to $name';
  }

  @override
  String inviteFriendsTo(Object name) {
    return 'Invite friends to $name';
  }

  @override
  String onlyPeopleYouAddCanSee(Object name) {
    return 'Only people you add can see $name.';
  }

  @override
  String onlyPeopleYouInviteCanJoin(Object name) {
    return 'Only people you invite can join $name.';
  }

  @override
  String get orSendItsLink => 'Or send its link';

  @override
  String orSendALinkTo(Object name) {
    return 'Or send a link to $name';
  }

  @override
  String get orSendAServerInviteLink => 'Or send a server invite link';

  @override
  String get findPeopleYouShareARoom =>
      'Find people you share a room with, or type someone\'s full Matrix ID.';

  @override
  String get added => 'Added';

  @override
  String get invited => 'Invited';

  @override
  String get invite => 'Invite';

  @override
  String get noBadge => 'No badge';

  @override
  String get appAccent => 'App accent';

  @override
  String get recent => 'Recent';

  @override
  String couldntSetYourStatus(Object errorText) {
    return 'Couldn\'t set your status: $errorText';
  }

  @override
  String couldntGetAStreamKey(Object errorText) {
    return 'Couldn\'t get a stream key: $errorText';
  }

  @override
  String couldntRemoveIt(Object errorText) {
    return 'Couldn\'t remove it: $errorText';
  }

  @override
  String get hideLabel => 'Hide';

  @override
  String get showLabel => 'Show';

  @override
  String get streamKey => 'Stream key';

  @override
  String get sessionNotVerified => 'Session not verified';

  @override
  String pausedUntil(Object formatSendAt) {
    return 'Paused until $formatSendAt';
  }

  @override
  String get logOut => 'Log out';

  @override
  String get resumeNow => 'Resume now';

  @override
  String get pickATime => 'Pick a time…';

  @override
  String get pauseNotifications => 'Pause notifications';

  @override
  String get notificationsPaused => 'Notifications paused';

  @override
  String youAskedToVerify(Object name) {
    return 'You asked $name to verify';
  }

  @override
  String get compareEmojiTogetherInPersonOr =>
      'Compare emoji together, in person or on a call, so you know nobody\'s in between.';

  @override
  String get byComparingEmojiSoTheyKnow =>
      'By comparing emoji, so they know nobody\'s in between.';

  @override
  String get wantsToVerifyYou => 'Wants to verify you';

  @override
  String get compareTheEmoji => 'Compare the emoji';

  @override
  String get waitingForThem => 'Waiting for them…';

  @override
  String get waitingToAccept => 'Waiting to accept…';

  @override
  String get yourAccountHasNoSecureBackup =>
      'Your account has no secure backup, so older encrypted messages can\'t be recovered here.';

  @override
  String get verifyThisSessionToReadYour =>
      'Verify this session to read your encrypted messages.';

  @override
  String get showTheKey => 'Show the key';

  @override
  String get hideTheKey => 'Hide the key';

  @override
  String thatPasswordDidntWork(Object errorText) {
    return 'That password didn\'t work. ($errorText)';
  }

  @override
  String get onlyDoThisIfYouHave =>
      'Only do this if you have no other signed-in session and no recovery key or passphrase. You\'ll get a new identity and a new recovery key:';

  @override
  String get encryptedMessagesFromBeforeCantBe =>
      '• Encrypted messages from before can\'t be read again, here or on new sessions.\n• People who verified you will see your identity changed, and can verify you again.\n• Your other sessions, if any turn up, will need verifying again.';

  @override
  String get enterYourAccountsPasswordToConfirm =>
      'Enter your account\'s password to confirm it\'s you.';

  @override
  String get yourHomeserverWantsYouToApprove =>
      'Your homeserver wants you to approve this on your account\'s page. Open it, approve the reset, and come back: Miscord carries on by itself.';

  @override
  String get yourHomeserverConfirmsItsYouIn =>
      'Your homeserver confirms it\'s you in a way Miscord can\'t offer here. Your old backup is gone already; reset your identity from another Matrix app, then verify this session with its new recovery key.';

  @override
  String get waitingForYouToApproveIt =>
      'Waiting for you to approve it on your account\'s page…';

  @override
  String get makingYourNewIdentity => 'Making your new identity…';

  @override
  String get saveYourRecoveryKey => 'Save your recovery key';

  @override
  String get makeANewRecoveryKey => 'Make a new recovery key';

  @override
  String get yourIdentityIsNewSetUp => 'Your identity is new: set up backup';

  @override
  String get setUpSecureBackup => 'Set up secure backup';

  @override
  String get yourCurrentRecoveryKeyAndPassphrase =>
      'Your current recovery key and passphrase will stop working. Sessions already signed in keep their messages.';

  @override
  String get yourMessageKeysAreStoredOn =>
      'Your message keys are stored on your homeserver, encrypted, so you can read your history when you sign in somewhere new. You\'ll get a recovery key to unlock them.';

  @override
  String get makeNewKey => 'Make new key';

  @override
  String get setUp => 'Set up';

  @override
  String get userVolume => 'User volume';

  @override
  String get resetVolume => 'Reset volume';

  @override
  String get resetStreamVolume => 'Reset stream volume';

  @override
  String get connectedNoMicrophone => 'Connected, no microphone';

  @override
  String get connectedNoSound => 'Connected, no sound';

  @override
  String get voiceConnected => 'Voice connected';

  @override
  String get couldntConnect => 'Couldn\'t connect';

  @override
  String get turnOffCamera => 'Turn off camera';

  @override
  String get turnOnCamera => 'Turn on camera';

  @override
  String get withoutSound => 'Without sound';

  @override
  String get withThePhonesSound => 'With the phone\'s sound';

  @override
  String get withAllSound => 'With all sound';

  @override
  String stopSharingYourScreenItsSound(Object soundError) {
    return 'Stop sharing your screen (its sound couldn\'t be shared: $soundError)';
  }

  @override
  String couldntShareYourScreen(Object errorText) {
    return 'Couldn\'t share your screen: $errorText';
  }

  @override
  String get shareYourScreen2 => 'Share your screen';

  @override
  String get youreInTheCall => 'You\'re in the call';

  @override
  String get youreInVoice => 'You\'re in voice';

  @override
  String get inACall => 'In a call';

  @override
  String get noOnesInVoice => 'No one\'s in voice';

  @override
  String get switchHere => 'Switch here';

  @override
  String get joinCall => 'Join call';

  @override
  String get inThisCall => 'In this call';

  @override
  String get joinTheCall => 'Join the call';

  @override
  String get startACall => 'Start a call';

  @override
  String get incomingCall => 'Incoming call…';

  @override
  String incomingCallIn(Object where) {
    return 'Incoming call in $where…';
  }

  @override
  String couldntPlay(Object filename, Object errorText) {
    return 'Couldn\'t play $filename: $errorText';
  }

  @override
  String get pause => 'Pause';

  @override
  String get play => 'Play';

  @override
  String get couldntPlayIt => 'Couldn\'t play it';

  @override
  String get notifyThe1PersonWithThis => 'Notify the 1 person with this role';

  @override
  String notifyThePeopleWithThisRole(Object membersLength) {
    return 'Notify the $membersLength people with this role';
  }

  @override
  String get notifyEveryoneInThisRoom => 'Notify everyone in this room';

  @override
  String get mergeRequest => 'Merge request';

  @override
  String get pullRequest => 'Pull request';

  @override
  String yourHomeserverCantSendItLater(Object formatSendAt) {
    return 'Your homeserver can\'t send it later, so this device will, $formatSendAt: keep Miscord running until then.';
  }

  @override
  String message4(Object roomPrefix, Object roomName) {
    return 'Message $roomPrefix$roomName';
  }

  @override
  String get editingMessage => 'Editing message';

  @override
  String get uploadAFileOrMakeA => 'Upload a file or make a poll';

  @override
  String get keyboard => 'Keyboard';

  @override
  String get sendRightClickToSendLater => 'Send (right-click to send later)';

  @override
  String get editingMessageEscapeToCancelEnter =>
      'Editing message · Escape to cancel · Enter to save';

  @override
  String get thisServerIsLockedDownFor =>
      'This server is locked down for now. Newcomers can post once a moderator lifts it.';

  @override
  String thisServerIsLockedDownUntil(Object lockdownEnd) {
    return 'This server is locked down until $lockdownEnd. Newcomers can post once it\'s lifted.';
  }

  @override
  String get thisServerAsksYouToAgree =>
      'This server asks you to agree to its rules before you post.';

  @override
  String youreTimedOutUntilYouCan(Object formatStamp) {
    return 'You\'re timed out until $formatStamp. You can still read.';
  }

  @override
  String youCantPostInOnlySome(Object roomPrefix, Object roomName) {
    return 'You can\'t post in $roomPrefix$roomName. Only some roles can.';
  }

  @override
  String liveUntil(Object formatSendAt) {
    return 'Live until $formatSendAt';
  }

  @override
  String get liveLocationEnded => 'Live location ended';

  @override
  String get noPlaceSentYet => 'No place sent yet';

  @override
  String lastSent(Object formatSendAt) {
    return 'Last sent $formatSendAt';
  }

  @override
  String get openInMaps => 'Open in maps';

  @override
  String get openMap => 'Open map';

  @override
  String welcomeTo(Object name) {
    return 'Welcome to $name!';
  }

  @override
  String welcomeTo2(Object name) {
    return 'Welcome to #$name!';
  }

  @override
  String thisIsTheStartOfS(Object name) {
    return 'This is the start of $name\'s chat.';
  }

  @override
  String thisIsTheStartOfThe(Object name) {
    return 'This is the start of the #$name channel.';
  }

  @override
  String get createThread => 'Create thread';

  @override
  String get openThread => 'Open thread';

  @override
  String get unpinMessage => 'Unpin message';

  @override
  String get pinMessage => 'Pin message';

  @override
  String get saveForLater => 'Save for later';

  @override
  String get remindMe2 => 'Remind me…';

  @override
  String get copyText => 'Copy text';

  @override
  String get copyMessageLink => 'Copy message link';

  @override
  String get reportMessage2 => 'Report message';

  @override
  String unblock3(Object displayName) {
    return 'Unblock $displayName';
  }

  @override
  String get waitingForTheKeyToDecrypt =>
      'Waiting for the key to decrypt this message';

  @override
  String get sentBeforeYouJoinedWaitingFor =>
      'Sent before you joined. Waiting for someone who was here to share it';

  @override
  String get sentBeforeYouJoinedAndNot =>
      'Sent before you joined, and not marked as history for newcomers, so nobody can share it';

  @override
  String get sentBeforeYouJoinedHistoryHere =>
      'Sent before you joined. History here isn\'t shared with newcomers';

  @override
  String get sentBeforeYouJoinedThoseWho =>
      'Sent before you joined. Those who were here no longer have the keys to share it';

  @override
  String get sentBeforeYouJoinedNobodyWho =>
      'Sent before you joined. Nobody who was here is around to share it yet';

  @override
  String get verifyThisSessionToReadMessages =>
      'Verify this session to read messages from before it signed in';

  @override
  String get fromBeforeThisSessionSignedIn =>
      'From before this session signed in. Set up key backup on another session to read history here';

  @override
  String get theSenderOnlySharesKeysWith =>
      'The sender only shares keys with verified sessions: verify this one to read new messages';

  @override
  String get theSenderDidntShareThisMessage =>
      'The sender didn\'t share this message with you';

  @override
  String get hiddenSentFromADeviceIts =>
      'Hidden: sent from a device its owner hasn\'t verified';

  @override
  String get hiddenNotFromItsSender =>
      'Hidden: its key isn\'t its sender\'s, so it may not be from them';

  @override
  String get loadingMessage => 'Loading message…';

  @override
  String get sticker3 => 'Sticker';

  @override
  String forwardedFrom(Object who) {
    return 'Forwarded from $who';
  }

  @override
  String forwardedFromIn(Object who, Object room) {
    return 'Forwarded from $who in #$room';
  }

  @override
  String get playing2 => 'Playing';

  @override
  String get listeningTo2 => 'Listening to';

  @override
  String get thatLinkIsntAValidAddress => 'That link isn\'t a valid address.';

  @override
  String nothingOnThisDeviceOpensLinks(Object scheme) {
    return 'Nothing on this device opens $scheme: links.';
  }

  @override
  String get pickOne => 'Pick one';

  @override
  String pickUpTo2(Object maxSelections) {
    return 'Pick up to $maxSelections';
  }

  @override
  String get finalResults => 'Final results';

  @override
  String ends(Object formatSendAt) {
    return 'Ends $formatSendAt';
  }

  @override
  String get ending => 'Ending';

  @override
  String couldntSendThePoll(Object errorText) {
    return 'Couldn\'t send the poll: $errorText';
  }

  @override
  String get whatDoYouWantToAsk => 'What do you want to ask?';

  @override
  String get post => 'Post';

  @override
  String coming(Object release) {
    return 'Coming $release';
  }

  @override
  String get earlyAccess => 'Early Access';

  @override
  String get audio => 'Audio';

  @override
  String get video => 'Video';

  @override
  String get picture3 => 'Picture';

  @override
  String playOn(Object site) {
    return 'Play on $site';
  }

  @override
  String readBy2(Object readersSummary) {
    return 'Read by $readersSummary';
  }

  @override
  String couldntLoadNewMessages(Object errorText) {
    return 'Couldn\'t load new messages: $errorText';
  }

  @override
  String couldntLoadThatMessage(Object errorText) {
    return 'Couldn\'t load that message: $errorText';
  }

  @override
  String get messagePinned => 'Message pinned';

  @override
  String get messageUnpinned => 'Message unpinned';

  @override
  String get joinsRenamesAndServerChangesOnce =>
      'Joins, renames and server changes, once instead of in every channel';

  @override
  String get onlyYouCanSeeThisNotes =>
      'Only you can see this: notes, links and drafts, on all your devices';

  @override
  String get hideUserProfile => 'Hide user profile';

  @override
  String get showUserProfile => 'Show user profile';

  @override
  String get hideMemberList => 'Hide member list';

  @override
  String get showMemberList => 'Show member list';

  @override
  String get cantSearchThat => 'Can\'t search that';

  @override
  String get narrowItDownWithFromIn =>
      'Narrow it down with from:, in:, has:, before:, after: or during:. Encrypted channels are searched on this device, as far back as it has loaded.';

  @override
  String get searchDidntWork => 'Search didn\'t work';

  @override
  String get nothingFound => 'Nothing found';

  @override
  String get tryOtherWordsOrAWider => 'Try other words, or a wider search.';

  @override
  String get pickADayAndTime => 'Pick a day and time…';

  @override
  String get thisDeviceCantReadItBut =>
      'This device can\'t read it, but it will still be sent.';

  @override
  String get couldntSendIt2 => 'Couldn\'t send it';

  @override
  String get replyInThread => 'Reply in thread';

  @override
  String get unfollowThread => 'Unfollow thread';

  @override
  String get followThreadEveryReplyNotifies =>
      'Follow thread: every reply notifies';

  @override
  String get isTyping => ' is typing…';

  @override
  String get editCropDrawHideAPart => 'Edit: crop, draw, hide a part';

  @override
  String get describeItAltText => 'Describe it (alt text)';

  @override
  String get changeItsDescription => 'Change its description';

  @override
  String get removeAttachment => 'Remove attachment';

  @override
  String version(Object label) {
    return 'Version $label';
  }

  @override
  String get whatsNewInEachVersion => 'What\'s new in each version';

  @override
  String whatsNewInAndEachVersion(Object version) {
    return 'What\'s new in $version, and each version before';
  }

  @override
  String get copyright2026AaronNixonAndContributors =>
      'Copyright © 2026 Aaron Nixon and contributors. MIT licence.';

  @override
  String get backgroundForEveryone => 'Background for everyone';

  @override
  String get yourBackground => 'Your background';

  @override
  String shownBehindSMessagesForEveryone(Object roomName) {
    return 'Shown behind $roomName\'s messages for everyone in Miscord, unless they set their own or turn backgrounds off.';
  }

  @override
  String shownBehindSMessagesForYou(Object roomName) {
    return 'Shown behind $roomName\'s messages for you, over the server\'s, on each of your devices.';
  }

  @override
  String get chooseAPicture => 'Choose a picture';

  @override
  String get changePicture => 'Change picture';

  @override
  String get inYourDownloadsWhereYourFile2 =>
      'In your Downloads, where your file manager and other apps find them';

  @override
  String yesterdayAt(Object at) {
    return 'Yesterday at $at';
  }

  @override
  String get justNow => 'Just now';

  @override
  String get aMinuteAgo => 'A minute ago';

  @override
  String get anHourAgo => 'An hour ago';

  @override
  String get restartToUpdate => 'Restart to update';

  @override
  String get update => 'Update';

  @override
  String get yourTagsOnlyYouSeeThem => 'Your tags: only you see them';

  @override
  String get addATag => 'Add a tag';

  @override
  String couldntSaveYourTags(Object errorText) {
    return 'Couldn\'t save your tags: $errorText';
  }

  @override
  String get onlyInAnotherServer => 'Only in another server';

  @override
  String get thatsAsManyAsOnePerson => 'That\'s as many as one person can have';

  @override
  String get aNewTagSuchAsKnows => 'A new tag, such as \"Knows Rust\"';

  @override
  String get interFont => 'Inter (font)';

  @override
  String get someLaunchersMoveOrRemoveMiscords =>
      'Some launchers move or remove Miscord\'s home screen shortcut when it changes.';

  @override
  String couldntChangeTheIcon(Object errorText) {
    return 'Couldn\'t change the icon: $errorText';
  }

  @override
  String get unlockMiscord => 'Unlock Miscord';

  @override
  String get miscordOnAndroid => 'Miscord on Android';

  @override
  String couldntUnblock(Object name, Object errorText) {
    return 'Couldn\'t unblock $name: $errorText';
  }

  @override
  String couldntBlock(Object name, Object errorText) {
    return 'Couldn\'t block $name: $errorText';
  }

  @override
  String get room => 'Room';

  @override
  String get notoColorEmoji => 'Noto Color Emoji';

  @override
  String miscordEmoji(Object name) {
    return 'Miscord Emoji $name';
  }

  @override
  String get segoeUiEmoji => 'Segoe UI Emoji';

  @override
  String get appleColorEmoji => 'Apple Color Emoji';

  @override
  String get thatWasStillLoadingTryAgain =>
      'That was still loading. Try again.';

  @override
  String get thatTookTooLongTryAgain => 'That took too long. Try again.';

  @override
  String get couldntReachYourServerCheckYour =>
      'Couldn\'t reach your server. Check your connection and try again.';

  @override
  String get youreDoingThatTooFastWait =>
      'You\'re doing that too fast. Wait a moment and try again.';

  @override
  String get thatsTooLargeForThisServer => 'That\'s too large for this server.';

  @override
  String get thatCouldntBeFoundItMay =>
      'That couldn\'t be found. It may have been deleted.';

  @override
  String get youveBeenSignedOutSignIn =>
      'You\'ve been signed out. Sign in again.';

  @override
  String get thisAccountHasBeenDeactivated =>
      'This account has been deactivated.';

  @override
  String get yourServerHasReachedALimit =>
      'Your server has reached a limit. Try again later, or ask its admin.';

  @override
  String get thatUsernameIsTaken => 'That username is taken.';

  @override
  String get thatUsernameIsntAllowed => 'That username isn\'t allowed.';

  @override
  String get thatAddressIsTaken => 'That address is taken.';

  @override
  String get thatEmailAddressIsAlreadyIn =>
      'That email address is already in use.';

  @override
  String get thatPasswordIsTooWeak => 'That password is too weak.';

  @override
  String get thatNameIsReservedOnThis =>
      'That name is reserved on this server.';

  @override
  String get guestsCantDoThatHere => 'Guests can\'t do that here.';

  @override
  String get youArentAllowedToDoThat => 'You aren\'t allowed to do that.';

  @override
  String get yourServerHadAProblemTry =>
      'Your server had a problem. Try again in a moment.';

  @override
  String get yourServerRefusedThat => 'Your server refused that.';

  @override
  String get thisServerDoesntSupportThat =>
      'This server doesn\'t support that.';

  @override
  String get somethingWentWrong => 'Something went wrong.';

  @override
  String get poweredByKlipy => 'Powered by KLIPY';

  @override
  String get poweredByGiphy => 'Powered By GIPHY';

  @override
  String get poweredByGifbox => 'Powered by Gifbox';

  @override
  String get yourDesktopDoesntOfferGlobalShortcuts =>
      'Your desktop doesn\'t offer global shortcuts';

  @override
  String get newInvite => 'New invite';

  @override
  String get reminder => 'Reminder';

  @override
  String get reply => 'Reply';

  @override
  String replyTo(Object senderName) {
    return 'Reply to $senderName';
  }

  @override
  String get incomingCall2 => 'Incoming call';

  @override
  String incomingCallIn2(Object place) {
    return 'Incoming call in $place';
  }

  @override
  String get messagesSentJustToYou => 'Messages sent just to you';

  @override
  String get messagesThatMentionYouOrYour =>
      'Messages that mention you or your keywords';

  @override
  String get peopleAndConversationsYouMadeVips =>
      'People and conversations you made VIPs. To let them through Do Not Disturb too, allow this category to override it';

  @override
  String get otherMessagesInChannelsSetTo =>
      'Other messages in channels set to notify for everything';

  @override
  String get eventsYoureGoingToOrInterested =>
      'Events you\'re going to or interested in, a little before they start';

  @override
  String get someoneCallingYouWhileMiscordIs =>
      'Someone calling you while Miscord is closed';

  @override
  String get invitationsToServersChannelsAndConversations =>
      'Invitations to servers, channels and conversations';

  @override
  String get untilTomorrow => 'Until tomorrow';

  @override
  String lastSeen(Object ago) {
    return 'Last seen $ago';
  }

  @override
  String get torsPortIsANumberUp => 'Tor\'s port is a number up to 65535.';

  @override
  String get fillInTheProxysAddress => 'Fill in the proxy\'s address.';

  @override
  String get fillInTheProxysPort => 'Fill in the proxy\'s port.';

  @override
  String get callsCantGoThroughYourProxy =>
      'Calls can\'t go through your proxy. To connect them directly, allow it in Settings → Proxy.';

  @override
  String get yourAccountExportIsReadySave =>
      'Your account export is ready. Save it from Settings → Account data.';

  @override
  String savedTo(Object where) {
    return 'Saved to $where';
  }

  @override
  String get nothingToSet => 'Nothing to set';

  @override
  String get couldntThisDeviceAlreadyHasA =>
      'Couldn\'t: this device already has a linking key of its own';

  @override
  String linkedWith(Object userId) {
    return 'Linked with $userId';
  }

  @override
  String readyButDoesntShowTheLink(Object userId) {
    return 'Ready, but $userId doesn\'t show the link: link it from its own Your data';
  }

  @override
  String get picturesAndEmojiPacks => 'Pictures and emoji packs';

  @override
  String couldntAdd(Object shortcode, Object errorText) {
    return 'Couldn\'t add :$shortcode:: $errorText';
  }

  @override
  String couldntRead(Object filename, Object errorText) {
    return 'Couldn\'t read $filename: $errorText';
  }

  @override
  String get youHaveAllOfThemAlready => 'You have all of them already';

  @override
  String couldntAdd2(Object packName, Object errorText) {
    return 'Couldn\'t add $packName: $errorText';
  }

  @override
  String couldntAdd3(Object shortcode, Object error) {
    return 'Couldn\'t add :$shortcode:: $error';
  }

  @override
  String couldntAddThem(Object errorText) {
    return 'Couldn\'t add them: $errorText';
  }

  @override
  String couldntRename(Object shortcode, Object errorText) {
    return 'Couldn\'t rename :$shortcode:: $errorText';
  }

  @override
  String couldntRenameThePack(Object errorText) {
    return 'Couldn\'t rename the pack: $errorText';
  }

  @override
  String couldntChangeThePacksIcon(Object errorText) {
    return 'Couldn\'t change the pack\'s icon: $errorText';
  }

  @override
  String couldntChangeWhereYouUseIt(Object errorText) {
    return 'Couldn\'t change where you use it: $errorText';
  }

  @override
  String couldntRemove(Object shortcode, Object errorText) {
    return 'Couldn\'t remove :$shortcode:: $errorText';
  }

  @override
  String get aMessageYouSaved => 'A message you saved';

  @override
  String youveBeenLetInto(Object inviteName) {
    return 'You\'ve been let into $inviteName';
  }

  @override
  String couldntJoin(Object inviteName, Object errorText) {
    return 'Couldn\'t join $inviteName: $errorText';
  }

  @override
  String couldntAcceptTheInvite(Object errorText) {
    return 'Couldn\'t accept the invite: $errorText';
  }

  @override
  String couldntDeclineTheInvite(Object errorText) {
    return 'Couldn\'t decline the invite: $errorText';
  }

  @override
  String couldntReportIt(Object errorText) {
    return 'Couldn\'t report it: $errorText';
  }

  @override
  String get reportedAndItsSenderBlocked => 'Reported, and its sender blocked.';

  @override
  String couldntLeave(Object errorText) {
    return 'Couldn\'t leave: $errorText';
  }

  @override
  String leftItsStillInTheList(Object name) {
    return 'Left $name. It\'s still in the list to join again.';
  }

  @override
  String get joiningInYourGame => 'Joining in your game';

  @override
  String get startingTheGameToJoinThem => 'Starting the game to join them';

  @override
  String get startTheGameToJoinThem =>
      'Start the game to join them: it\'s waiting for it';

  @override
  String couldntJoin2(Object errorText) {
    return 'Couldn\'t join: $errorText';
  }

  @override
  String couldntMessage(Object memberName, Object errorText) {
    return 'Couldn\'t message $memberName: $errorText';
  }

  @override
  String get onThePhone => 'On the phone';

  @override
  String couldntMessage2(Object userId, Object errorText) {
    return 'Couldn\'t message $userId: $errorText';
  }

  @override
  String couldntFind(Object id) {
    return 'Couldn\'t find $id';
  }

  @override
  String askedToJoin(Object id) {
    return 'Asked to join $id';
  }

  @override
  String couldntJoin3(Object id, Object errorText) {
    return 'Couldn\'t join $id: $errorText';
  }

  @override
  String get alwaysShownInTheirRolesColour =>
      'Always shown. In their role\'s colour, or the one they picked';

  @override
  String get theTagOfAServerThey2 => 'The tag of a server they chose to wear';

  @override
  String get fromTheirProfile => 'From their profile';

  @override
  String get theirHighestRoleInTheServer => 'Their highest role in the server';

  @override
  String get theLabelsYouGaveThemOnly =>
      'The labels you gave them; only you see them';

  @override
  String get whenTheySentItWrittenAs =>
      'When they sent it, written as you choose below';

  @override
  String get theTimeWhereTheyWereIf =>
      'The time where they were, if they show their time zone on their profile; left out when it was the same as yours';

  @override
  String get theStatusTheyHadWhenThey =>
      'The status they had when they sent it, if they send it with their messages';

  @override
  String get theGameOrMusicTheyHad =>
      'The game or music they had on when they sent it, if they share that with their messages';

  @override
  String couldntChangeThat(Object errorText) {
    return 'Couldn\'t change that: $errorText';
  }

  @override
  String get youHaveAllOfTheseAlready => 'You have all of these already';

  @override
  String couldntCopyThePack(Object errorText) {
    return 'Couldn\'t copy the pack: $errorText';
  }

  @override
  String addedTo(Object shortcode, Object place) {
    return 'Added :$shortcode: to $place';
  }

  @override
  String couldntAddIt(Object errorText) {
    return 'Couldn\'t add it: $errorText';
  }

  @override
  String get avatar => 'Avatar';

  @override
  String get banner => 'Banner';

  @override
  String couldntCreateTheRole(Object errorText) {
    return 'Couldn\'t create the role: $errorText';
  }

  @override
  String couldntReorderTheRoles(Object errorText) {
    return 'Couldn\'t reorder the roles: $errorText';
  }

  @override
  String couldntChangeWhoHasTheRole(Object errorText) {
    return 'Couldn\'t change who has the role: $errorText';
  }

  @override
  String couldntDeleteTheRole(Object errorText) {
    return 'Couldn\'t delete the role: $errorText';
  }

  @override
  String theIsUpgradedItsNewVersion(Object what) {
    return 'The $what is upgraded. Its new version is in its place.';
  }

  @override
  String couldntUpgradeThe(Object what, Object errorText) {
    return 'Couldn\'t upgrade the $what: $errorText';
  }

  @override
  String get channelList => 'Channel list';

  @override
  String couldntOpenYourAccountPage(Object url) {
    return 'Couldn\'t open your account page: $url';
  }

  @override
  String couldntChangeItsNotifications(Object errorText) {
    return 'Couldn\'t change its notifications: $errorText';
  }

  @override
  String couldntRenameIt(Object errorText) {
    return 'Couldn\'t rename it: $errorText';
  }

  @override
  String couldntSignOut(Object errorText) {
    return 'Couldn\'t sign out: $errorText';
  }

  @override
  String get thatIsntAThemeMiscordCan =>
      'That isn\'t a theme Miscord can read: it needs a background (or a gradient), foreground and accent.';

  @override
  String get likeElement => 'Like Element';

  @override
  String get likeDiscord => 'Like Discord';

  @override
  String get smoothCorners => 'Smooth corners';

  @override
  String get likeArmada => 'Like Armada';

  @override
  String get squareCut => 'Square cut';

  @override
  String get linksShowAsPlainLinks => 'Links show as plain links.';

  @override
  String get inRoomsThatArentEncrypted => 'In rooms that aren\'t encrypted';

  @override
  String get yourHomeserverFetchesThePageFor =>
      'Your homeserver fetches the page for you, so it sees the link; it could read those messages anyway.';

  @override
  String get encryptedRoomsTooYourHomeserverThen =>
      'Encrypted rooms too. Your homeserver then sees links sent there, which it otherwise couldn\'t read.';

  @override
  String get sendItAutomatically => 'Send it automatically';

  @override
  String get theEarlierMessagesOpenForThem =>
      'The earlier messages open for them by themselves.';

  @override
  String get askMeFirst => 'Ask me first';

  @override
  String get youreAskedWhoWantsWhichChannels =>
      'You\'re asked who wants which channel\'s history.';

  @override
  String get theyllHaveToAskSomeoneElse =>
      'They\'ll have to ask someone else who was there.';

  @override
  String get miscordLog => 'Miscord log';

  @override
  String get fcmDistributor => 'FCM distributor';

  @override
  String get miscordsFolderCantBeWrittenTo =>
      'Miscord\'s folder can\'t be written to';

  @override
  String get miscordUpdate => 'Miscord (update)';

  @override
  String get ctrl => 'Ctrl';

  @override
  String get alt2 => 'Alt';

  @override
  String get gettingAround => 'Getting around';

  @override
  String get previousOrNextChannel => 'Previous or next channel';

  @override
  String get previousOrNextUnreadChannel => 'Previous or next unread channel';

  @override
  String get previousOrNextChannelWithA =>
      'Previous or next channel with a mention';

  @override
  String get previousOrNextServer => 'Previous or next server';

  @override
  String get showTheseShortcuts => 'Show these shortcuts';

  @override
  String get markTheChannelRead => 'Mark the channel read';

  @override
  String get markTheServerRead => 'Mark the server read';

  @override
  String get editYourLastMessageInAn =>
      'Edit your last message, in an empty box';

  @override
  String get newLine => 'New line';

  @override
  String get stopReplyingOrEditing => 'Stop replying or editing';

  @override
  String get anyLetter => 'Any letter';

  @override
  String get startTypingAMessage => 'Start typing a message';

  @override
  String get muteOrUnmute => 'Mute or unmute';

  @override
  String get deafenOrUndeafen => 'Deafen or undeafen';

  @override
  String get addToDictionary => 'Add to dictionary';

  @override
  String get leaveTheCall => 'Leave the call';

  @override
  String saved2(Object filename) {
    return 'Saved $filename';
  }

  @override
  String savedTo2(Object filename, Object where) {
    return 'Saved $filename to $where';
  }

  @override
  String couldntSave2(Object filename, Object code) {
    return 'Couldn\'t save $filename: $code';
  }

  @override
  String couldntSave3(Object filename, Object errorText) {
    return 'Couldn\'t save $filename: $errorText';
  }

  @override
  String couldntOpen3(Object filename, Object message) {
    return 'Couldn\'t open $filename: $message';
  }

  @override
  String couldntOpen4(Object filename, Object errorText) {
    return 'Couldn\'t open $filename: $errorText';
  }

  @override
  String get openLink => 'Open link';

  @override
  String emojiMatching(Object query) {
    return 'Emoji matching :$query';
  }

  @override
  String get notPlanned => 'Not planned';

  @override
  String sLiveLocation(Object sender) {
    return '$sender\'s live location';
  }

  @override
  String aLivePinFrom(Object sender) {
    return 'A live pin from $sender';
  }

  @override
  String aPlacePinned(Object sender) {
    return 'A place $sender pinned';
  }

  @override
  String get itsKeyCameFromABackup =>
      'Its key came from a backup or was shared later, so who sent it can\'t be proven on this device.';

  @override
  String get encryptedByADeviceMiscordDoesnt =>
      'Encrypted by a device Miscord doesn\'t know; it may have been signed out.';

  @override
  String get encryptedByADeviceItsOwner =>
      'Encrypted by a device its owner hasn\'t verified.';

  @override
  String get fromSomeoneYouHaventVerified =>
      'From someone you haven\'t verified.';

  @override
  String get theirIdentityHasChangedSinceYou =>
      'Their identity has changed since you verified them.';

  @override
  String get theSenderDoesntMatchTheDevice =>
      'The sender doesn\'t match the device that encrypted it.';

  @override
  String get sentWithoutEncryptionInAnEncrypted =>
      'Sent without encryption, in an encrypted room.';

  @override
  String couldntPinThatMessage(Object errorText) {
    return 'Couldn\'t pin that message: $errorText';
  }

  @override
  String couldntUnpinThatMessage(Object errorText) {
    return 'Couldn\'t unpin that message: $errorText';
  }

  @override
  String couldntUndo(Object errorText) {
    return 'Couldn\'t undo: $errorText';
  }

  @override
  String couldntWave(Object errorText) {
    return 'Couldn\'t wave: $errorText';
  }

  @override
  String couldntBan(Object memberName, Object errorText) {
    return 'Couldn\'t ban $memberName: $errorText';
  }

  @override
  String couldntKick(Object memberName, Object errorText) {
    return 'Couldn\'t kick $memberName: $errorText';
  }

  @override
  String couldntDeleteSMessages(Object memberName, Object errorText) {
    return 'Couldn\'t delete $memberName\'s messages: $errorText';
  }

  @override
  String liftedSTimeout(Object memberName) {
    return 'Lifted $memberName\'s timeout.';
  }

  @override
  String timedOut2(Object memberName) {
    return 'Timed out $memberName.';
  }

  @override
  String couldntLiftTheTimeout(Object errorText) {
    return 'Couldn\'t lift the timeout: $errorText';
  }

  @override
  String couldntTimeOut(Object memberName, Object errorText) {
    return 'Couldn\'t time out $memberName: $errorText';
  }

  @override
  String noOneHereIsCalled(Object name) {
    return 'No one here is called \"$name\".';
  }

  @override
  String theresNoChannelCalledHere(Object name) {
    return 'There\'s no channel called \"$name\" here.';
  }

  @override
  String takesADayLike202611(Object key) {
    return '$key: takes a day like 2026-11-28, today or yesterday.';
  }

  @override
  String get in1Hour => 'In 1 hour';

  @override
  String get in3Hours => 'In 3 hours';

  @override
  String get thisEvening => 'This evening';

  @override
  String get tomorrowMorning => 'Tomorrow morning';

  @override
  String get mondayMorning => 'Monday morning';

  @override
  String get couldntChangeIt3 => 'Couldn\'t change it';

  @override
  String get askedToVerify2 => 'Asked to verify';

  @override
  String get thread => 'Thread';

  @override
  String couldntSend(Object fileName, Object errorText) {
    return 'Couldn\'t send $fileName: $errorText';
  }

  @override
  String get openMiscord => 'Open Miscord';

  @override
  String get quitMiscord => 'Quit Miscord';

  @override
  String get miscordUpdateCheck => 'Miscord (update check)';

  @override
  String get youHaveTheLatestVersion => 'You have the latest version.';

  @override
  String couldntCheck(Object errorText) {
    return 'Couldn\'t check: $errorText';
  }

  @override
  String alwaysGetsThroughNowEvenMuted(Object name) {
    return '$name always gets through now, even muted or paused.';
  }

  @override
  String isNoLongerAVip(Object name) {
    return '$name is no longer a VIP.';
  }

  @override
  String couldntChange(Object name, Object errorText) {
    return 'Couldn\'t change $name: $errorText';
  }

  @override
  String get blockedWords => 'Blocked words';

  @override
  String get wholeWordsOrWithForAny =>
      'Whole words, or with * for any letters (scam*), or phrases';

  @override
  String get blockedPhrasesPatterns => 'Blocked phrases (patterns)';

  @override
  String get regularExpressionsOneALine => 'Regular expressions, one a line';

  @override
  String get linksToAnywhereButTheDomains =>
      'Links to anywhere but the domains allowed';

  @override
  String get invitesToOtherServersMatrixRooms =>
      'Invites to other servers, Matrix rooms, Discord, Telegram, WhatsApp';

  @override
  String get massMentions => 'Mass mentions';

  @override
  String get moreThanSoManyPeopleMentioned =>
      'More than so many people mentioned in a message';

  @override
  String get noWordsYet => 'No words yet';

  @override
  String get noPatternsYet => 'No patterns yet';

  @override
  String get everyLink => 'Every link';

  @override
  String get invitesToElsewhere => 'Invites to elsewhere';

  @override
  String moreThanMentions(Object max) {
    return 'More than $max mentions';
  }

  @override
  String get getsAdminRightsInTheChannels =>
      'Gets admin rights in the channels it\'s in.';

  @override
  String get getsModeratorRightsInTheChannels =>
      'Gets moderator rights in the channels it\'s in, which it needs to work.';

  @override
  String get getsALittleMoreThanEveryones =>
      'Gets a little more than everyone\'s level in the channels it\'s in.';

  @override
  String get callMiscord => 'Call · Miscord';

  @override
  String get threadsYouFollow => 'Threads you follow';

  @override
  String get otherConversations => 'Other conversations';

  @override
  String youWereAway(Object awayFor, Object what, Object mentions) {
    return 'You were away $awayFor: $what$mentions.';
  }

  @override
  String get bringsSnacks => 'Brings snacks';

  @override
  String get snackAttack => 'Snack Attack';

  @override
  String get muteMeInAVoiceCall => 'Mute me in a voice call';

  @override
  String get muteAndDeafenMeInA => 'Mute and deafen me in a voice call';

  @override
  String get sayOnThePhoneAsMy => 'Say \"On the phone\" as my status';

  @override
  String get everyWeekday => 'Every weekday';

  @override
  String get everyDay => 'Every day';

  @override
  String everyDays(Object n) {
    return 'Every $n days';
  }

  @override
  String everyOther(Object days) {
    return 'Every other $days';
  }

  @override
  String everyWeeksOn(Object n, Object days) {
    return 'Every $n weeks on $days';
  }

  @override
  String get everyOtherMonth => 'Every other month';

  @override
  String everyMonths(Object n) {
    return 'Every $n months';
  }

  @override
  String get everyYear => 'Every year';

  @override
  String everyYears(Object n) {
    return 'Every $n years';
  }

  @override
  String get couldntRemoveThem => 'Couldn\'t remove them';

  @override
  String friendRequestSentTo(Object name) {
    return 'Friend request sent to $name.';
  }

  @override
  String couldntSendIt(Object errorText) {
    return 'Couldn\'t send it: $errorText';
  }

  @override
  String get wantsToMessageYou => 'Wants to message you';

  @override
  String get serverInvite => 'Server invite';

  @override
  String serverInviteFrom(Object from) {
    return 'Server invite from $from';
  }

  @override
  String get roomInvite => 'Room invite';

  @override
  String invitedBy(Object from) {
    return 'Invited by $from';
  }

  @override
  String sIdentityChangedTheyMayHave(Object who) {
    return '$who\'s identity changed. They may have signed in again without their old keys, or it may be someone else. Check with them another way if it matters.';
  }

  @override
  String sIdentityChangedSinceYouVerified(Object who) {
    return '$who\'s identity changed since you verified them. Until you withdraw that verification, messages to them may not send.';
  }

  @override
  String lockedDown(Object end, Object held) {
    return 'Locked down $end, $held.';
  }

  @override
  String playing(Object pName) {
    return 'Playing $pName';
  }

  @override
  String listeningTo(Object pName) {
    return 'Listening to $pName';
  }

  @override
  String listeningOn(Object toUpperCase) {
    return 'LISTENING ON $toUpperCase';
  }

  @override
  String get listeningToMusic => 'LISTENING TO MUSIC';

  @override
  String reachedThroughItInMs(Object server, Object inMilliseconds) {
    return 'Reached $server through it in $inMilliseconds ms.';
  }

  @override
  String couldntReachThroughIt(Object server, Object errorText) {
    return 'Couldn\'t reach $server through it: $errorText';
  }

  @override
  String couldntCancelIt2(Object errorText) {
    return 'Couldn\'t cancel it: $errorText';
  }

  @override
  String couldntSkipIt(Object errorText) {
    return 'Couldn\'t skip it: $errorText';
  }

  @override
  String inOnMiscord(Object serverName) {
    return 'In $serverName on Miscord';
  }

  @override
  String get noCalendarAppHereTakesEvents =>
      'No calendar app here takes events.';

  @override
  String couldntAddItToYourCalendar(Object errorText) {
    return 'Couldn\'t add it to your calendar: $errorText';
  }

  @override
  String get shownAsAway => 'Shown as away';

  @override
  String get youWontGetNotificationsOnAny =>
      'You won\'t get notifications on any device';

  @override
  String get serverDoesntShareStatus =>
      'Your server doesn\'t share status, so others see you as offline whatever you pick here';

  @override
  String get youWontAppearOnlineButCan =>
      'You won\'t appear online, but can still use Miscord';

  @override
  String get sendMessages => 'Send messages';

  @override
  String get postInTextChannels => 'Post in text channels.';

  @override
  String get addReactions => 'Add reactions';

  @override
  String get reactToMessagesWithEmoji => 'React to messages with emoji.';

  @override
  String get joinVoiceChannels => 'Join voice channels.';

  @override
  String get prioritySpeaker => 'Priority speaker';

  @override
  String get everyoneElseInACallIs =>
      'Everyone else in a call is turned down while they talk. Administrator doesn\'t bring it.';

  @override
  String get createInvite => 'Create invite';

  @override
  String get inviteNewPeopleToTheServer => 'Invite new people to the server.';

  @override
  String get mentionRoom => 'Mention @room';

  @override
  String get notifyEveryoneInAChannelAt =>
      'Notify everyone in a channel at once.';

  @override
  String get manageMessages => 'Manage messages';

  @override
  String get deleteOtherPeoplesMessages => 'Delete other people\'s messages.';

  @override
  String get manageChannels => 'Manage channels';

  @override
  String get createRenameAndDeleteChannelsAnd =>
      'Create, rename and delete channels and categories.';

  @override
  String get manageEvents => 'Manage events';

  @override
  String get scheduleTheServersEventsAndChange =>
      'Schedule the server\'s events, and change or cancel them.';

  @override
  String get kickMembers => 'Kick members';

  @override
  String get removePeopleFromChannelsAndThe =>
      'Remove people from channels and the server. They can come back if invited.';

  @override
  String get banMembers => 'Ban members';

  @override
  String get removePeopleForGood => 'Remove people for good.';

  @override
  String get manageRoles => 'Manage roles';

  @override
  String get createAndChangeRolesAndHand =>
      'Create and change roles, and hand them out.';

  @override
  String get administrator => 'Administrator';

  @override
  String get everyPermissionAndPowerOverEverything =>
      'Every permission, and power over everything in the server. Give it carefully.';

  @override
  String get permissions2 => 'Permissions';

  @override
  String get airHorn => 'Air horn';

  @override
  String get baDumTss => 'Ba-dum-tss';

  @override
  String get sadTrombone => 'Sad trombone';

  @override
  String get taDa => 'Ta-da';

  @override
  String get applause => 'Applause';

  @override
  String get drumRoll => 'Drum roll';

  @override
  String get crickets => 'Crickets';

  @override
  String get boing => 'Boing';

  @override
  String get whoosh => 'Whoosh';

  @override
  String get pewPew => 'Pew pew';

  @override
  String get ding => 'Ding';

  @override
  String get wrong => 'Wrong';

  @override
  String get gong => 'Gong';

  @override
  String get sayWhatYoureDoingSamWaves =>
      'Say what you\'re doing: \"* Sam waves\"';

  @override
  String get hidesTheWholeMessageUntilIts =>
      'Hides the whole message until it\'s tapped';

  @override
  String get sendsItWithConfetti => 'Sends it with confetti 🎉';

  @override
  String get sendsItWithFireworks => 'Sends it with fireworks 🎆';

  @override
  String get sendsItWithLove => 'Sends it with love 💝';

  @override
  String get sendsItWithSnowFalling => 'Sends it with snow falling ❄️';

  @override
  String get sendsItWithRainFalling => 'Sends it with rain falling 🌧️';

  @override
  String get sendsItWithSpaceInvaders => 'Sends it with space invaders 👾';

  @override
  String get members => 'Members';

  @override
  String get commands => 'Commands';

  @override
  String get untilIEndIt => 'Until I end it';

  @override
  String answer(Object i) {
    return 'Answer $i';
  }

  @override
  String get links => 'Links';

  @override
  String get invites => 'Invites';

  @override
  String get deleteIt => 'Delete it';

  @override
  String get onlyTellModerators => 'Only tell moderators';

  @override
  String get under => 'Under ';

  @override
  String get bot => 'Bot';

  @override
  String get smileysEmotion => 'Smileys & Emotion';

  @override
  String get peopleBody => 'People & Body';

  @override
  String get animalsNature => 'Animals & Nature';

  @override
  String get foodDrink => 'Food & Drink';

  @override
  String get travelPlaces => 'Travel & Places';

  @override
  String get activities => 'Activities';

  @override
  String get objects => 'Objects';

  @override
  String get symbols => 'Symbols';

  @override
  String get flags => 'Flags';

  @override
  String get untilILiftIt => 'Until I lift it';

  @override
  String get nobodyOnlyStopNewPeopleJoining =>
      'Nobody: only stop new people joining';

  @override
  String get joinedInTheLast10Minutes => 'Joined in the last 10 minutes';

  @override
  String get joinedInTheLastHour => 'Joined in the last hour';

  @override
  String get joinedInTheLastDay => 'Joined in the last day';

  @override
  String get joinedInTheLastWeek => 'Joined in the last week';

  @override
  String get dontDeleteAny => 'Don\'t delete any';

  @override
  String get theLastHour => 'The last hour';

  @override
  String get theLast24Hours => 'The last 24 hours';

  @override
  String get theLast7Days => 'The last 7 days';

  @override
  String get glow => 'Glow';

  @override
  String get tide => 'Tide';

  @override
  String get stars => 'Stars';

  @override
  String get petals => 'Petals';

  @override
  String get northernLights => 'Northern Lights';

  @override
  String get embers => 'Embers';

  @override
  String get circuit => 'Circuit';

  @override
  String get skyline => 'Skyline';

  @override
  String get everyMessage => 'Every message';

  @override
  String get onceUntilILook => 'Once until I look';

  @override
  String get automatically => 'Automatically';

  @override
  String get eachMessageAlerts => 'Each message alerts.';

  @override
  String get theFirstAlertsTheRestUpdate =>
      'The first alerts; the rest update it quietly until you\'ve read them.';

  @override
  String get eachMessageWhileItsQuietOnce =>
      'Each message while it\'s quiet; once it gets busy, once until you look, now and then.';

  @override
  String get nothing => 'Nothing';

  @override
  String thisLabel(Object noun) {
    return 'This $noun';
  }

  @override
  String get images => 'Images';

  @override
  String get gaming => 'Gaming';

  @override
  String get studyGroup => 'Study group';

  @override
  String get club => 'Club';

  @override
  String get artistsAndCreators => 'Artists and creators';

  @override
  String get localCommunity => 'Local community';

  @override
  String get developers => 'Developers';

  @override
  String get dontClear => 'Don\'t clear';

  @override
  String get today => 'Today';

  @override
  String get thisWeek => 'This week';

  @override
  String until(Object time) {
    return 'Until $time';
  }

  @override
  String until2(Object weekday, Object time) {
    return 'Until $weekday $time';
  }

  @override
  String get mediumLight => 'Medium-light';

  @override
  String get medium => 'Medium';

  @override
  String get mediumDark => 'Medium-dark';

  @override
  String nMinutesAgo(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString minutes ago',
      one: '1 minute ago',
    );
    return '$_temp0';
  }

  @override
  String nHoursAgo(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString hours ago',
      one: '1 hour ago',
    );
    return '$_temp0';
  }

  @override
  String nDaysAgo(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString days ago',
      one: '1 day ago',
    );
    return '$_temp0';
  }

  @override
  String nMonthsAgo(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString months ago',
      one: '1 month ago',
    );
    return '$_temp0';
  }

  @override
  String nYearsAgo(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString years ago',
      one: '1 year ago',
    );
    return '$_temp0';
  }

  @override
  String nWeeks(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString weeks',
      one: '1 week',
    );
    return '$_temp0';
  }

  @override
  String nDays(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString days',
      one: '1 day',
    );
    return '$_temp0';
  }

  @override
  String nHours(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString hours',
      one: '1 hour',
    );
    return '$_temp0';
  }

  @override
  String nStickers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString stickers',
      one: '1 sticker',
    );
    return '$_temp0';
  }

  @override
  String nPictures(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString pictures',
      one: '1 picture',
    );
    return '$_temp0';
  }

  @override
  String nServers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString servers',
      one: '1 server',
    );
    return '$_temp0';
  }

  @override
  String nRooms(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString rooms',
      one: '1 room',
    );
    return '$_temp0';
  }

  @override
  String nDirectMessages(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString direct messages',
      one: '1 direct message',
    );
    return '$_temp0';
  }

  @override
  String nConversations(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString conversations',
      one: '1 conversation',
    );
    return '$_temp0';
  }

  @override
  String nChannels(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString channels',
      one: '1 channel',
    );
    return '$_temp0';
  }

  @override
  String nDms(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString DMs',
      one: '1 DM',
    );
    return '$_temp0';
  }

  @override
  String nMembers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString members',
      one: '1 member',
    );
    return '$_temp0';
  }

  @override
  String nComments(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString comments',
      one: '1 comment',
    );
    return '$_temp0';
  }

  @override
  String nMessages(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString messages',
      one: '1 message',
    );
    return '$_temp0';
  }

  @override
  String nVotes(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString votes',
      one: '1 vote',
    );
    return '$_temp0';
  }

  @override
  String nResults(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString results',
      one: '1 result',
    );
    return '$_temp0';
  }

  @override
  String nOthers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString others',
      one: '1 other',
    );
    return '$_temp0';
  }

  @override
  String nRatings(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString ratings',
      one: '1 rating',
    );
    return '$_temp0';
  }

  @override
  String nLinks(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString links',
      one: '1 link',
    );
    return '$_temp0';
  }

  @override
  String nPlaces(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString places',
      one: '1 place',
    );
    return '$_temp0';
  }

  @override
  String nRoles(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString roles',
      one: '1 role',
    );
    return '$_temp0';
  }

  @override
  String nListens(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString listens',
      one: '1 listen',
    );
    return '$_temp0';
  }

  @override
  String nUnreads(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString unread',
      one: '1 unread',
    );
    return '$_temp0';
  }

  @override
  String nEmoji(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString emoji',
      one: '1 emoji',
    );
    return '$_temp0';
  }

  @override
  String addedToYourEmoji(Object pictures) {
    return 'Added $pictures to your emoji';
  }

  @override
  String get offline => 'Offline';

  @override
  String get lastSeenJustNow => 'just now';

  @override
  String askedIntoPlaces(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Your other account on this device asked this one into $countString places: its servers, channels and direct messages.',
      one: 'Your other account on this device asked this one into 1 place: its servers, channels and direct messages.',
    );
    return '$_temp0';
  }

  @override
  String yourRoles(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'your $countString roles',
      one: 'your role',
    );
    return '$_temp0';
  }

  @override
  String get givenYourLevel => 'given your level';

  @override
  String sendingLinks(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Sending $countString links, a second apart.',
      one: 'Sending 1 link, a second apart.',
    );
    return '$_temp0';
  }

  @override
  String haveTheirOwnLink(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString have their own link.',
      one: '1 has their own link.',
    );
    return '$_temp0';
  }

  @override
  String botStillHasOff(int count, Object bot, Object names) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$bot still has $names off. Turn them on under Bot in the Developer Portal, save, then try again.',
      one:
          '$bot still has $names off. Turn it on under Bot in the Developer Portal, save, then try again.',
    );
    return '$_temp0';
  }

  @override
  String picturesAlreadyOnMatrix(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$countString pictures already on Matrix, added as they are, without uploading them again.',
      one: '1 picture already on Matrix, added as it is, without uploading it again.',
    );
    return '$_temp0';
  }

  @override
  String clearMentionsCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Clear $countString mentions?',
      one: 'Clear 1 mention?',
    );
    return '$_temp0';
  }

  @override
  String nMentionsOfYou(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString mentions of you',
      one: '1 mentioning you',
    );
    return '$_temp0';
  }

  @override
  String get catchUpKeys => 'J / K to move, E when done';

  @override
  String catchUpUnread(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Catch up: $countString unread conversations',
      one: 'Catch up: 1 unread conversation',
    );
    return '$_temp0';
  }

  @override
  String deletedMessagesFrom(int count, Object name) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Deleted $countString messages from $name.',
      one: 'Deleted 1 message from $name.',
    );
    return '$_temp0';
  }

  @override
  String listensWaiting(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString listens waiting to send',
      one: '1 listen waiting to send',
    );
    return '$_temp0';
  }

  @override
  String get serverKind => 'Server';

  @override
  String get roomKind => 'Room';

  @override
  String nReplies(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString replies',
      one: '1 reply',
    );
    return '$_temp0';
  }

  @override
  String nPeople(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString people',
      one: '1 person',
    );
    return '$_temp0';
  }

  @override
  String endsInHours(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'ends in $countString hours',
      one: 'ends in 1 hour',
    );
    return '$_temp0';
  }

  @override
  String nRatingsCompact(int count, Object n) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$n ratings',
      one: '1 rating',
    );
    return '$_temp0';
  }

  @override
  String nVotesCompact(int count, Object n) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$n votes',
      one: '1 vote',
    );
    return '$_temp0';
  }

  @override
  String andOthers(Object names, Object others) {
    return '$names and $others';
  }

  @override
  String get pronouns => 'Pronouns';

  @override
  String get role => 'Role';

  @override
  String get yourTagsOnThem => 'Your tags on them';

  @override
  String get time => 'Time';

  @override
  String get theirTimeThen => 'Their time then';

  @override
  String get theirStatusThen => 'Their status then';

  @override
  String get whatTheyWerePlayingThen => 'What they were playing then';

  @override
  String get withTheDayWhenItIsnt => 'With the day when it isn\'t today';

  @override
  String get alwaysWithTheDate => 'Always with the date';

  @override
  String get justTheTime => 'Just the time';

  @override
  String get howLongAgo => 'How long ago';

  @override
  String get yourSystems => 'Your system\'s';

  @override
  String get h12Hour => '12-hour';

  @override
  String get h24Hour => '24-hour';

  @override
  String get nameColours => 'Name colours';

  @override
  String get theColourTheyPickedForTheir =>
      'The colour they picked for their name. A role\'s colour still shows.';

  @override
  String get avatarDecorations => 'Avatar decorations';

  @override
  String get theFramesAndSparklesAroundTheir =>
      'The frames and sparkles around their pictures.';

  @override
  String get nameplates => 'Nameplates';

  @override
  String get theBackdropBehindTheirNameIn =>
      'The backdrop behind their name in the member list.';

  @override
  String get serverTags => 'Server tags';

  @override
  String get theTagOfAServerThey =>
      'The tag of a server they wear beside their name.';

  @override
  String get profileEffects => 'Profile effects';

  @override
  String get whatPlaysOverTheirProfileCard =>
      'What plays over their profile card when you open it.';

  @override
  String get onlyWhileMiscordIsOpen => 'Only while Miscord is open';

  @override
  String get noBackgroundActivityAtAll => 'No background activity at all.';

  @override
  String get checkEvery15Minutes => 'Check every 15 minutes';

  @override
  String get lightOnBatteryAndroidMayWait =>
      'Light on battery. Android may wait longer while the phone is idle.';

  @override
  String get sailfishKeepsCheckingDetail =>
      'Closing Miscord leaves it running out of sight, waking the phone briefly to check.';

  @override
  String get checkEveryHour => 'Check every hour';

  @override
  String get lighterStill => 'Lighter still.';

  @override
  String get checkAFewTimesADay => 'Check a few times a day';

  @override
  String get aboutEvery6Hours => 'About every 6 hours.';

  @override
  String get instantlyWithUnifiedpush => 'Instantly, with UnifiedPush';

  @override
  String get throughADistributorAppSuchAs =>
      'Through a distributor app such as ntfy. The push carries no message text; Miscord fetches and decrypts it on the phone.';

  @override
  String get whoWhereAndWhatTheySaid => 'Who, where and what they said';

  @override
  String get kaiGeneralNerdHavenSeeYou =>
      'Kai (#general, Nerd Haven): \"See you at eight?\"';

  @override
  String get whoAndWhereNotWhat => 'Who and where, not what';

  @override
  String get kaiGeneralNerdHavenNewMessage =>
      'Kai (#general, Nerd Haven): New message';

  @override
  String get onlyThatTheresSomethingNew => 'Only that there\'s something new';

  @override
  String get miscordNewMessage => 'Miscord: New message';

  @override
  String get inter => 'Inter';

  @override
  String get serif => 'Serif';

  @override
  String get monospace => 'Monospace';

  @override
  String get everything => 'Everything';

  @override
  String get kicksBansAndTimeouts => 'Kicks, bans and timeouts';

  @override
  String get messagesAndPins => 'Messages and pins';

  @override
  String get rolesAndPermissions => 'Roles and permissions';

  @override
  String get channelsAndSettings => 'Channels and settings';

  @override
  String get inDirectMessages => 'In direct messages';

  @override
  String get noAccent => 'No accent';

  @override
  String get noTheme => 'No theme';

  @override
  String get enterYourAccountPasswordToSign =>
      'Enter your account password to sign out.';

  @override
  String get addToMyEmoji => 'Add to my emoji';

  @override
  String get theyAndTheRoomSeeIt => 'They and the room see it';

  @override
  String welcome1(Object name) {
    return '$name joined the server.';
  }

  @override
  String welcome2(Object name) {
    return 'Welcome, $name. Say hi!';
  }

  @override
  String welcome3(Object name) {
    return '$name just showed up.';
  }

  @override
  String welcome4(Object name) {
    return '$name hopped in.';
  }

  @override
  String welcome5(Object name) {
    return 'Everyone, welcome $name!';
  }

  @override
  String welcome6(Object name) {
    return '$name is here.';
  }

  @override
  String welcome7(Object name) {
    return 'Good to see you, $name.';
  }

  @override
  String welcome8(Object name) {
    return '$name just landed.';
  }

  @override
  String inviteHeldBack(Object inviter) {
    return 'Held back: your invite settings don\'t let $inviter invite you, but your homeserver passed it on. Their picture stays hidden until you accept, and nothing happens unless you do.';
  }

  @override
  String messageRequestNote(Object inviter) {
    return 'A message request: you don\'t share a server or a room with $inviter. Their picture stays hidden until you accept, and nothing happens unless you do.';
  }

  @override
  String get themPerson => 'them';

  @override
  String inactiveForMonths(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Inactive for $countString months',
      one: 'Inactive for 1 month',
    );
    return '$_temp0';
  }

  @override
  String get yourOwnPack => 'Your own';

  @override
  String get theLaterOnes => ', the later ones';

  @override
  String get headerOrderHelpPhone =>
      'Drag a piece by its handle to move it; switch it off to leave it out. Your phones share this; computers keep their own.';

  @override
  String get headerOrderHelpComputer =>
      'Drag a piece by its handle to move it; switch it off to leave it out. Your computers share this; phones keep their own.';

  @override
  String get appLockHelpBiometric =>
      'A PIN, fingerprint or face to open Miscord after time away. While it\'s locked, notifications only say there\'s something new. Kept on this device.';

  @override
  String get appLockHelp =>
      'A PIN to open Miscord after time away. While it\'s locked, notifications only say there\'s something new. Kept on this device.';

  @override
  String addHomeserverBots(Object bots) {
    return 'Add your homeserver\'s bots to channels: $bots';
  }

  @override
  String get asYourDefault => 'As your default';

  @override
  String howOftenSetting(Object setting) {
    return 'How often: $setting';
  }

  @override
  String addsText(Object text) {
    return 'Adds $text';
  }

  @override
  String get discordMovePosts =>
      'Posts in Discord that the server is moving. Each person types /⁠miscord there to get their own link, which only they see.';

  @override
  String get discordMoveDms =>
      'Discord can\'t reach your server for /⁠miscord (it has to be reachable from the internet), so the post says links come by DM.';

  @override
  String get warnThem => 'Warn them';

  @override
  String oneALinePattern(Object example) {
    return 'One a line: $example';
  }

  @override
  String get everyServer => 'Every server';

  @override
  String get redditKeyHelp =>
      'Make an \"installed app\" at reddit.com/prefs/apps (any redirect address will do) and paste the ID shown under its name. Installed apps have no secret. Reddit may ask you to apply for API access first.';

  @override
  String get imgurKeyHelp =>
      'Register an application at api.imgur.com/oauth2/addclient (\"without a callback URL\" is fine) and paste its Client ID. The client secret isn\'t needed.';

  @override
  String get keepRecoveryKey =>
      'Keep it somewhere safe, like a password manager. With it you can read your encrypted messages on a new device. Miscord can\'t show it again.';

  @override
  String get keepRecoveryKeyOrPassphrase =>
      'Keep it somewhere safe, like a password manager. With it, or your passphrase, you can read your encrypted messages on a new device. Miscord can\'t show it again.';

  @override
  String get stopSharingYourScreen => 'Stop sharing your screen';

  @override
  String get linksLikeThisBlocked => 'Miscord doesn\'t open links like this.';

  @override
  String schemeLinksBlocked(Object scheme) {
    return 'Miscord doesn\'t open $scheme: links.';
  }

  @override
  String get needsMicForVoice =>
      'Miscord needs the microphone to record a voice message.';

  @override
  String get shortcodeChars => 'Letters, numbers, _, - and + only';

  @override
  String get sendLaterTitle => 'Send later';

  @override
  String get coreThatIsntAMiscordExport => 'That isn\'t a Miscord export.';

  @override
  String get coreThatPassphraseDoesntOpenThisExport =>
      'That passphrase doesn\'t open this export.';

  @override
  String get coreThatPollsCounterIsntASafe =>
      'That poll\'s counter isn\'t a safe address.';

  @override
  String get coreLinkingDevicesNeedsAnAccountSigned =>
      'Linking devices needs an account signed in through its server\'s page.';

  @override
  String get coreAPatternCanBe500Characters =>
      'A pattern can be 500 characters at most.';

  @override
  String get coreWriteTheRulesNewcomersAgreeTo =>
      'Write the rules newcomers agree to.';

  @override
  String get coreThatLevel => 'That level.';

  @override
  String get coreYourServerDoesntMakeCalendarFeeds =>
      'Your server doesn\'t make calendar feeds.';

  @override
  String get coreYourServerCantMakeCallLinks =>
      'Your server can\'t make call links.';

  @override
  String get coreYourServerCantBringDiscordServers =>
      'Your server can\'t bring Discord servers over.';

  @override
  String get coreThatIsntARoomsLink => 'That isn\'t a room\'s link.';

  @override
  String get coreThatRoomKeepsItsPacksTo =>
      'That room keeps its packs to the people in it: join it to see them.';

  @override
  String get coreOnlyMessagesCanBeForwarded =>
      'Only messages can be forwarded.';

  @override
  String get coreThatMessageIsEmpty => 'That message is empty.';

  @override
  String get coreTheirDeviceIsGone => 'Their device is gone.';

  @override
  String get coreNoneOfTheirDevicesCouldBe =>
      'None of their devices could be reached.';

  @override
  String get coreYouMayNotInviteAnyoneInto =>
      'You may not invite anyone into it.';

  @override
  String get coreTheyHaveNoIdentityToAcknowledge =>
      'They have no identity to acknowledge.';

  @override
  String get corePickATimeStillToCome =>
      'Pick a time still to come for it to end.';

  @override
  String get coreItsAlreadyYours => 'It\'s already yours.';

  @override
  String get coreOnlyTheServersOwnersCanHand =>
      'Only the server\'s owners can hand it on.';

  @override
  String get coreAPollNeedsAQuestion => 'A poll needs a question.';

  @override
  String get coreThatMessageHasAlreadyBeenSent =>
      'That message has already been sent or cancelled.';

  @override
  String get coreThisMessageCantBeReadOn =>
      'This message can\'t be read on this device, so it can only be sent now or cancelled.';

  @override
  String get corePasteTheTokenFromYourListenbrainz =>
      'Paste the token from your ListenBrainz settings.';

  @override
  String get coreStartConnectingLastFmAgain =>
      'Start connecting Last.fm again.';

  @override
  String get coreThatTokenIsntOneTheServer =>
      'That token isn\'t one the server knows.';

  @override
  String get coreAnEventNeedsAName => 'An event needs a name.';

  @override
  String get coreThatEventIsGone => 'That event is gone.';

  @override
  String get coreThatEventDoesntRepeat => 'That event doesn\'t repeat.';

  @override
  String get coreATagHasTwoRrggbbColours =>
      'A tag has two #rrggbb colours, or none.';

  @override
  String get coreAServerCantBeMutedFor =>
      'A server can\'t be muted for everyone.';

  @override
  String get coreAnAddressIsUpTo64 =>
      'An address is up to 64 letters, digits, dots, dashes and underscores.';

  @override
  String get coreSettingsAreAJsonObject => 'Settings are a JSON object.';

  @override
  String get coreThisServerHasNoRulesTo =>
      'This server has no rules to agree to.';

  @override
  String get coreYouCantTimeOutSomeoneYou =>
      'You can\'t time out someone you don\'t outrank.';

  @override
  String get coreARoleNeedsAName => 'A role needs a name.';

  @override
  String get coreOnlyTheServersOwnersCanDelete =>
      'Only the server\'s owners can delete it.';

  @override
  String get coreThatServerIsntInTheList => 'That server isn\'t in the list.';

  @override
  String get coreThatServerHasNoTag => 'That server has no tag.';

  @override
  String get coreOnlyFriendsCanJoinEachOthers =>
      'Only friends can join each other\'s games.';

  @override
  String get coreTheyCantBeJoinedRightNow => 'They can\'t be joined right now.';

  @override
  String get coreTheirMiscordDidntAnswer => 'Their Miscord didn\'t answer.';

  @override
  String get coreThatsThisAccount => 'That\'s this account.';

  @override
  String get coreYoureAlwaysWithYourself => 'You\'re always with yourself.';

  @override
  String get coreYouCantBlockYourself => 'You can\'t block yourself.';

  @override
  String get corePickAnyoneNobodyOrThePeople =>
      'Pick anyone, nobody, or the people and servers allowed.';

  @override
  String get coreNobodyAskedToComeIn => 'Nobody asked to come in.';

  @override
  String get coreYourServerCantCountAnonymousVotes =>
      'Your server can\'t count anonymous votes.';

  @override
  String get coreThatPollHasntBeenSentYet => 'That poll hasn\'t been sent yet.';

  @override
  String get coreItWasntUpgraded => 'It wasn\'t upgraded.';

  @override
  String get coreYouCantUpgradeIt => 'You can\'t upgrade it.';

  @override
  String get coreCouldntEncrypt => 'Couldn\'t encrypt.';

  @override
  String get coreTooShortHoldToRecord => 'Too short: hold to record.';

  @override
  String get roomActivity => 'Room activity';

  @override
  String get noRoomActivity => 'Nothing has changed here yet.';

  @override
  String get loadEarlierActivity => 'Load earlier activity';

  @override
  String get aChannel => 'a channel';

  @override
  String get miscordRanIntoAProblem =>
      'Miscord ran into a problem last time. You can look at what happened, and send it if you like.';

  @override
  String get review => 'Review';

  @override
  String get reportNotSent =>
      'Couldn\'t send it. Try again, or post it as a GitHub issue.';

  @override
  String get reportSentThankYou => 'Sent. Thank you!';

  @override
  String get problemReport => 'Problem report';

  @override
  String get problemReportHelp =>
      'This is everything that would be sent. Names, message text, room and user IDs, servers and addresses were taken out already; take out anything else you\'d rather not send.';

  @override
  String get asAGithubIssue => 'As a GitHub issue';

  @override
  String get sendToMiscord => 'Send to Miscord';

  @override
  String get sendTheLogToMiscord => 'Send the log to Miscord';

  @override
  String get whatWentWrongOptional => 'What went wrong? (if you like)';

  @override
  String get logNotSent =>
      'Couldn\'t send it. Try again, or send it in a message.';

  @override
  String get coreSendUnverified =>
      'Verify this session to send: messages go only between verified sessions, and this one isn\'t yet.';

  @override
  String get coreSendNoCrossSigning =>
      'Set up verification for your account to send: messages go only between verified sessions.';

  @override
  String get coreSendVerifiedChanged =>
      'Someone you verified has a new identity: acknowledge it above the message box, then send again.';

  @override
  String get problemReports => 'Problem reports';

  @override
  String get problemReportsHelp =>
      'When Miscord breaks, what went wrong is kept on this device, without names, messages or addresses. Nothing is sent unless you send it.';

  @override
  String get nothingKept => 'Nothing\'s gone wrong lately.';

  @override
  String get sendThemByThemselves => 'Send them by themselves';

  @override
  String get sendThemByThemselvesHelp =>
      'Without asking each time. Off unless you turn it on.';

  @override
  String get verificationStopped => 'Stopped';

  @override
  String get they => 'they';

  @override
  String get yourOtherSession => 'your other session';

  @override
  String get verificationStoppedCancelled => 'Verification stopped: cancelled';

  @override
  String verificationStoppedBecause(Object reason) {
    return 'Verification stopped: $reason';
  }

  @override
  String nameWantsToVerifyYou(Object name) {
    return '$name wants to verify you';
  }

  @override
  String nameAskedNameToVerify(Object asker, Object asked) {
    return '$asker asked $asked to verify';
  }

  @override
  String get someoneAsksToJoin => 'Someone asks to join';

  @override
  String nameAsksToJoin(Object name) {
    return '$name asks to join';
  }

  @override
  String nameInvitedYouToJoin(Object name) {
    return '$name invited you to join';
  }

  @override
  String peopleAskingToJoin(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString people are asking to join',
      one: '$countString person is asking to join',
    );
    return '$_temp0';
  }

  @override
  String get connecting => 'Connecting…';

  @override
  String get disconnected => 'Disconnected';

  @override
  String get lostTheConnectionToTheCall => 'Lost the connection to the call';

  @override
  String get joining => 'Joining';

  @override
  String get joinWhenIOpenAVoiceChannel => 'Join when I open a voice channel';

  @override
  String get otherwiseItsJoinButtonDoes =>
      'Otherwise opening one shows its chat and who\'s in it, and its Join button connects.';

  @override
  String get repository => 'Repository';

  @override
  String get codeRelease => 'Release';

  @override
  String get archived => 'Archived';

  @override
  String get preRelease => 'Pre-release';

  @override
  String get coreThatMessageIsBeingSentNow => 'That message is being sent now.';

  @override
  String get askedWaitingForAnAnswer => 'Asked, waiting for an answer';

  @override
  String get askedShort => 'Asked';

  @override
  String get makeAnother => 'Make another';

  @override
  String get endIt => 'End';

  @override
  String get startAVideoCall => 'Start a video call';

  @override
  String get joinWithVideo => 'Join with video';

  @override
  String get incomingVideoCall => 'Incoming video call…';

  @override
  String incomingVideoCallIn(Object where) {
    return 'Incoming video call in $where…';
  }

  @override
  String get acceptWithVideo => 'Accept with video';

  @override
  String get acceptWithoutVideo => 'Accept without video';

  @override
  String get incomingVideoCall2 => 'Incoming video call';

  @override
  String incomingVideoCallIn2(Object place) {
    return 'Incoming video call in $place';
  }

  @override
  String get shareScreens => 'Screens';

  @override
  String get shareWindows => 'Windows';

  @override
  String shareScreenNumber(Object number) {
    return 'Screen $number';
  }

  @override
  String get shareNothingThere => 'Nothing to share here';

  @override
  String get shareGoLive => 'Share';

  @override
  String get shareSound => 'Sound';

  @override
  String shareWithApp(Object app) {
    return 'With $app';
  }

  @override
  String get inCallOnAnotherDevice => 'You\'re in this call on another device';

  @override
  String get moveCallHere => 'Move here';

  @override
  String get joinHereToo => 'Join here too';

  @override
  String get joinAlongsideHelp =>
      'Keeps your other device in the call, and joins this one muted and with its sound off, say to share a screen from it';

  @override
  String get moveTheCallHere => 'Move the call here';

  @override
  String get callMovedToOtherDevice => 'Moved to your other device';

  @override
  String get cameraBackground => 'Background';

  @override
  String get cameraBackgroundNone => 'None';

  @override
  String get cameraBackgroundBlur => 'Blur';

  @override
  String get cameraBackgroundDusk => 'Dusk';

  @override
  String get cameraBackgroundOcean => 'Ocean';

  @override
  String get cameraBackgroundForest => 'Forest';

  @override
  String get cameraBackgroundStudio => 'Studio';

  @override
  String get cameraBackgroundOwn => 'Your own';

  @override
  String get cameraBackgroundHint =>
      'Done on this device: nothing behind you leaves it.';

  @override
  String couldntUseThatBackground(Object reason) {
    return 'Couldn\'t use that background: $reason';
  }

  @override
  String get openInNewWindow => 'Open in new window';

  @override
  String get promptForSomeoneElse => 'For someone else to answer';

  @override
  String promptAnswered(Object answer) {
    return 'Answered: $answer';
  }

  @override
  String get promptNotWhatsAsked => 'That isn\'t what the bot asked for';

  @override
  String get promptPick => 'Pick…';

  @override
  String promptPickBetween(Object min, Object max) {
    return 'Pick $min to $max';
  }

  @override
  String get promptSend => 'Send';

  @override
  String promptFieldNeeded(Object field) {
    return '$field is needed';
  }

  @override
  String get coreThatIsntWhatTheBotAsked =>
      'That isn\'t what the bot asked for.';

  @override
  String get corePickFromTheMenusOptions => 'Pick from the menu\'s options.';

  @override
  String get coreThatIsntHowThisPromptIs =>
      'That isn\'t how this prompt is answered.';

  @override
  String get coreThatMessageHasNothingToAnswer =>
      'That message has nothing to answer.';

  @override
  String get coreThatsForSomeoneElseToAnswer =>
      'That\'s for someone else to answer.';

  @override
  String get coreThatIsntOneOfItsPrompts =>
      'That isn\'t one of its prompts any more.';

  @override
  String get coreThatMessageHasntBeenSentYet =>
      'That message hasn\'t been sent yet.';

  @override
  String get workflows => 'Workflows';

  @override
  String get workflowsSubtitle =>
      'A welcome when someone joins, posts on a schedule, forms';

  @override
  String get workflowsAbout =>
      'Automations the Workflows bot runs for this server, as it\'s set up here.';

  @override
  String get workflowsNoBot =>
      'Your homeserver doesn\'t offer the Workflows bot, so nothing here would run.';

  @override
  String get workflowsBotNotIn =>
      'The Workflows bot isn\'t in this server yet.';

  @override
  String workflowsBotIn(Object count) {
    return 'The Workflows bot is in $count of this server\'s rooms.';
  }

  @override
  String get addWorkflowsBot => 'Add the bot';

  @override
  String get workflowsNone => 'No workflows yet.';

  @override
  String get addWorkflow => 'Add a workflow';

  @override
  String get workflowWhenJoin => 'When someone joins';

  @override
  String get workflowWhenSchedule => 'On a schedule';

  @override
  String get workflowWhenForm => 'A form in a channel';

  @override
  String workflowEveryDay(Object time) {
    return 'Every day at $time';
  }

  @override
  String workflowEveryWeek(Object weekday, Object time) {
    return 'Every $weekday at $time';
  }

  @override
  String workflowFormIn(Object channel) {
    return 'A form in $channel';
  }

  @override
  String workflowPostsIn(Object channel) {
    return 'Posts in $channel';
  }

  @override
  String get workflowName => 'Name';

  @override
  String get workflowPostIn => 'Post in';

  @override
  String get workflowPostText => 'What to post';

  @override
  String workflowPostHintJoin(Object user) {
    return '$user is who joined.';
  }

  @override
  String workflowPostHintForm(Object user, Object answers) {
    return '$user is who answered, $answers their answers.';
  }

  @override
  String get workflowEvery => 'Every';

  @override
  String get workflowDay => 'Day';

  @override
  String get workflowWeek => 'Week';

  @override
  String get workflowOn => 'On';

  @override
  String get workflowAt => 'At';

  @override
  String workflowTimeZone(Object zone) {
    return 'In $zone';
  }

  @override
  String get workflowFormChannel => 'Form in';

  @override
  String get workflowFormText => 'Above the button';

  @override
  String get workflowFormButton => 'Button';

  @override
  String get workflowFormTitle => 'Form title';

  @override
  String get workflowFormFields => 'Fields';

  @override
  String get workflowAddField => 'Add a field';

  @override
  String get workflowFieldLabel => 'Question';

  @override
  String get workflowFieldLong => 'Long answer';

  @override
  String get workflowFieldRequired => 'Needed';

  @override
  String get workflowFormEncrypted =>
      'Forms need a channel that isn\'t encrypted: the bot reads the answers.';

  @override
  String get removeWorkflow => 'Remove workflow';

  @override
  String couldntLoadWorkflows(Object reason) {
    return 'Couldn\'t load the workflows: $reason';
  }

  @override
  String couldntSaveWorkflows(Object reason) {
    return 'Couldn\'t save the workflows: $reason';
  }

  @override
  String couldntAddWorkflowsBot(Object reason) {
    return 'Couldn\'t add the Workflows bot: $reason';
  }

  @override
  String get coreAServerCanHave50Workflows =>
      'A server can have 50 workflows at most.';

  @override
  String get corePickAChannelForEachWorkflow =>
      'Pick a channel for each workflow to post in.';

  @override
  String get coreWriteWhatEachWorkflowPosts =>
      'Write what each workflow posts.';

  @override
  String get coreASchedulesTimeIsHoursAnd =>
      'A schedule\'s time is hours and minutes, 09:30.';

  @override
  String get corePickAChannelForEachForm => 'Pick a channel for each form.';

  @override
  String get coreAFormNeedsAFieldTo => 'A form needs a field to fill in.';

  @override
  String get coreAFormCanHave5Fields => 'A form can have 5 fields at most.';

  @override
  String get searchSettings => 'Search settings';

  @override
  String noSettingsMatch(Object query) {
    return 'No settings match “$query”.';
  }

  @override
  String get draw => 'Draw';

  @override
  String get stopDrawing => 'Stop drawing';

  @override
  String inkColour(Object number) {
    return 'Colour $number';
  }

  @override
  String get clearMine => 'Clear mine';

  @override
  String get openABoard => 'Open a board';

  @override
  String get closeTheBoard => 'Close the board';

  @override
  String get everyoneInTheCallCanDraw =>
      'Everyone in the call can draw on it. It goes when you close it or leave the call, and nothing\'s kept.';

  @override
  String boardColour(Object number) {
    return 'Background $number';
  }

  @override
  String get onAPicture => 'On a picture…';

  @override
  String get thatPictureIsTooBigFor =>
      'That picture\'s too big for a board (8 MB at most).';

  @override
  String get yourBoard => 'Your board';

  @override
  String someonesBoard(Object name) {
    return '$name\'s board';
  }

  @override
  String get looking => 'Looking…';

  @override
  String get inAMeeting => 'In a meeting';

  @override
  String get outOfOffice => 'Out of office';

  @override
  String get saveMessage => 'Save message';

  @override
  String get imAwayAndWillAnswer => 'I\'m away and will answer when I\'m back.';

  @override
  String get imOutOfOffice => 'I\'m out of office';

  @override
  String get whoeverMessagesYouInADm =>
      'Whoever messages you in a DM is told, once. Whichever Miscord of yours is running answers.';

  @override
  String get whatTheyreTold => 'What they\'re told';

  @override
  String get untilITurnItOff => 'Until I turn it off';

  @override
  String backOn(Object date) {
    return 'Back $date';
  }

  @override
  String get noEndDate => 'No end date';

  @override
  String get sayItInMyStatus => 'Say it in my status too';

  @override
  String get yourCalendarsPrivateLink =>
      'Your calendar\'s private iCal link (Google Calendar: Settings → Secret address in iCal format; Outlook: Publish calendar). It stays on this device.';

  @override
  String get calendarLink => 'Calendar link';

  @override
  String get sayImInAMeeting => 'Say I\'m in a meeting';

  @override
  String get yourStatusSaysInAMeeting =>
      'Your status says \"In a meeting\" until it ends, unless you\'ve set one of your own.';

  @override
  String get notInAMeetingNow => 'Not in a meeting now.';

  @override
  String inAMeetingUntil(Object time) {
    return 'In a meeting until $time.';
  }

  @override
  String get anAutomaticReplyToDmsAnd =>
      'An automatic reply to DMs, and \"In a meeting\" from your calendar';

  @override
  String get coreThatIsntACalendarLink => 'That isn\'t a calendar link.';

  @override
  String get coreThatCalendarIsTooBig => 'That calendar is too big to read.';

  @override
  String get speakerOff => 'Speaker off';

  @override
  String youAndOthersInTheCall(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'You and $countString others',
      one: 'You and 1 other',
      zero: 'Only you here',
    );
    return '$_temp0';
  }

  @override
  String get sharingYourScreen => 'Sharing your screen';

  @override
  String get saveToAFile => 'Save to a file';

  @override
  String get iveKeptItSomewhereSafe => 'I\'ve put it somewhere safe';

  @override
  String get keepYourMessagesSafe => 'Keep your messages safe';

  @override
  String get yourAccountsReadyNowARecoveryKey =>
      'Your messages are end-to-end encrypted: only your devices have the keys. A recovery key backs them up, so you can still read everything if you lose this device or sign in somewhere new. It takes a moment, and it\'s shown only once, so have somewhere ready to keep it, like a password manager.';

  @override
  String get otherChatApps => 'Other chat apps';

  @override
  String get yourWhatsAppSignalTelegramChats =>
      'WhatsApp, Signal, Telegram and Slack chats, here with the rest';

  @override
  String get yourServerDoesntBringOtherChatApps =>
      'Your server doesn\'t bring other chat apps in. A Miscord server in a box can: BRIDGES in its .env.';

  @override
  String get signInToYourOtherChatApps =>
      'Sign in to your own account on each, and its chats come in as DMs and groups, sent and answered from Miscord. They go through your server\'s bridge, which can read them.';

  @override
  String get addAnotherAccount => 'Add another account';

  @override
  String get bridgeConnected => 'Connected';

  @override
  String get bridgeConnecting => 'Connecting…';

  @override
  String get bridgeReconnecting => 'Reconnecting…';

  @override
  String get bridgeSignedOutSignInAgain => 'Signed out: sign in again';

  @override
  String get howWouldYouLikeToSignIn => 'How would you like to sign in?';

  @override
  String scanThisWithAppOnYourPhone(Object app) {
    return 'Scan this with $app on your phone, under linked devices.';
  }

  @override
  String signedInYourAppChatsAreComing(Object app) {
    return 'Signed in. Your $app chats are on their way, as DMs and groups.';
  }

  @override
  String signInOnTheWebThenPaste(String app) {
    return 'Miscord can\'t open $app\'s sign-in page itself yet. Sign in at this address in your browser, then copy these from the browser\'s developer tools (F12) and paste them here.';
  }

  @override
  String get copyTheScript => 'Copy the script';

  @override
  String get signInScriptHelp =>
      'Or, signed in on that page, paste this script into the developer tools\' Console. It prints a line to paste into the first box here, and Miscord fills in what it finds.';

  @override
  String pasteCurlIntoAnyBox(String site) {
    return 'Quickest: once signed in, open the developer tools\' Network tab (F12), reload the page, right-click a request to $site and choose Copy → Copy as cURL. Paste that into any box here and Miscord fills in all of them.';
  }

  @override
  String get qrScannedByAnotherPhone =>
      'The code shows on this screen, so it needs another phone to scan it. It\'s easiest from Miscord on a computer.';

  @override
  String theCookieOnSite(String name, String site) {
    return 'The “$name” cookie for $site: in the developer tools under Application or Storage, then Cookies';
  }

  @override
  String startsWithText(String prefix) {
    return 'Starts with $prefix';
  }

  @override
  String get miscordCantSignInThisWayYet =>
      'Miscord can\'t sign in this way yet. Cancel and pick another way.';

  @override
  String signInToApp(Object app) {
    return 'Sign in to $app';
  }

  @override
  String fillInField(Object field) {
    return 'Fill in $field.';
  }

  @override
  String thatDoesntLookRight(Object field) {
    return 'That $field doesn\'t look right.';
  }

  @override
  String get coreYourServerDoesntBridgeThatApp =>
      'Your server doesn\'t bridge that app.';

  @override
  String get coreYourServersBridgeHasNoWebAddress =>
      'Your server\'s bridge for that app has no web address.';

  @override
  String get coreYouCantSetThisChannelsStatus =>
      'You don\'t have permission to set this channel\'s status.';

  @override
  String get setAChannelStatus => 'Set a channel status';

  @override
  String get channelStatus => 'Channel status';

  @override
  String get channelStatusHint => 'Ranked grind, watching Dune…';

  @override
  String get channelStatusHelp =>
      'Everyone sees it under the channel while the call lasts';

  @override
  String get couldntSetTheStatus => 'Couldn\'t set the status';

  @override
  String get raiseHand => 'Raise hand';

  @override
  String get lowerHand => 'Lower hand';

  @override
  String get handRaised => 'Hand raised';

  @override
  String get react => 'React';

  @override
  String get couldntSendThatToTheCall => 'Couldn\'t send that to the call';

  @override
  String get reactionThumbsUp => 'Thumbs up';

  @override
  String get reactionParty => 'Party';

  @override
  String get reactionClapping => 'Clapping';

  @override
  String get reactionDog => 'Dog';

  @override
  String get reactionCat => 'Cat';

  @override
  String get reactionLightbulb => 'Lightbulb';

  @override
  String get reactionCrickets => 'Crickets';

  @override
  String get reactionThumbsDown => 'Thumbs down';

  @override
  String get reactionDizzy => 'Dizzy';

  @override
  String get reactionOk => 'OK';

  @override
  String get reactionHeart => 'Love';

  @override
  String get reactionLaugh => 'Laugh';

  @override
  String get reactionDeer => 'Deer';

  @override
  String get reactionRock => 'Rock on';

  @override
  String get reactionWave => 'Wave';

  @override
  String get reactionDrum => 'Drum roll';

  @override
  String get reactionBell => 'Bell';

  @override
  String handRaisedNth(int place) {
    return 'Hand raised, number $place in line';
  }

  @override
  String get coreYoureNotInTheCallYet => 'You\'re not in the call yet.';

  @override
  String get corePickAnEmoji => 'Pick an emoji.';

  @override
  String get hearSoundboards => 'Hear soundboards';

  @override
  String get hearSoundboardsHint =>
      'Off, others\' clips aren\'t played to you, in calls where everyone\'s on Miscord; with someone on Element, clips go with their voice';

  @override
  String get muteSoundboard => 'Mute soundboard';

  @override
  String get yourSounds => 'Yours';

  @override
  String get addASound => 'Add a sound';

  @override
  String get entranceSound => 'Entrance sound';

  @override
  String get makeItMyEntranceSound => 'Make it my entrance sound';

  @override
  String get noEntranceSound => 'No entrance sound';

  @override
  String get deleteSound => 'Delete sound';

  @override
  String get couldntChangeYourSounds => 'Couldn\'t change your sounds';

  @override
  String get soundSchemeClassic => 'Classic';

  @override
  String get soundSchemeSoft => 'Soft';

  @override
  String get soundSchemeCrisp => 'Crisp';

  @override
  String get soundSchemeRetro => 'Retro';

  @override
  String get soundSchemeSilent => 'Silent';

  @override
  String get soundSchemeClassicDetail =>
      'Bell-like chimes, as Miscord has always sounded';

  @override
  String get soundSchemeSoftDetail => 'Lower, rounder and slower';

  @override
  String get soundSchemeCrispDetail => 'Higher, short and bright';

  @override
  String get soundSchemeRetroDetail =>
      'Square-wave bleeps, as an old console\'s';

  @override
  String get soundSchemeSilentDetail =>
      'No chimes or message sounds. Calls still ring';

  @override
  String get soundMessage => 'A message';

  @override
  String get soundMention => 'A mention';

  @override
  String get soundRinging => 'A call ringing';

  @override
  String get soundJoined => 'Someone joins a call';

  @override
  String get soundLeft => 'Someone leaves a call';

  @override
  String get soundMuted => 'Muting';

  @override
  String get soundUnmuted => 'Unmuting';

  @override
  String get soundDeafened => 'Deafening';

  @override
  String get soundUndeafened => 'Undeafening';

  @override
  String get soundSchemeIntroLinux =>
      'Miscord\'s own sounds: a message\'s and a mention\'s, a call ringing, and the chimes in calls. On this device only.';

  @override
  String get soundSchemeIntroOthers =>
      'Miscord\'s own sounds: a call ringing and the chimes in calls. Messages play your system\'s notification sound. On this device only.';

  @override
  String hearScheme(String name) {
    return 'Hear $name';
  }

  @override
  String get eachSound => 'Each sound';

  @override
  String get eachSoundDetail =>
      'Hear them, or swap one for a sound file of your own';

  @override
  String get yourOwnSound => 'Your own sound';

  @override
  String get yourDesktopsSound => 'Your desktop\'s sound';

  @override
  String get backToTheSchemesSound => 'Back to the scheme\'s sound';

  @override
  String get changeOwnSound => 'Change';

  @override
  String get useYourOwnSound => 'Use your own';

  @override
  String couldntUseThatSound(String error) {
    return 'Couldn\'t use that sound: $error';
  }

  @override
  String get plusFiles => 'Files';

  @override
  String get plusPoll => 'Poll';

  @override
  String get plusChecklist => 'Checklist';

  @override
  String couldntAttachThatPhoto(String error) {
    return 'Couldn\'t attach that: $error';
  }

  @override
  String get recentPhotosNeedAccess =>
      'Allow Miscord to see your photos and videos to send them from here. You can also allow only some.';

  @override
  String get allowPhotos => 'Allow photos';

  @override
  String get onlyPhotosYouPicked => 'Only the photos you picked';

  @override
  String get pickMore => 'Pick more';

  @override
  String get closeSettings => 'Close settings';

  @override
  String get noPhotosYet => 'No photos or videos';

  @override
  String get coreBotTwoHaveIt =>
      'Two bots have that command: add @ and which, as /name@bot.';

  @override
  String get coreBotCommandsWrong => 'That bot\'s commands aren\'t right.';

  @override
  String get coreCommandNeedsMore => 'That command needs more.';

  @override
  String get coreCommandTakesLess => 'That\'s more than the command takes.';

  @override
  String get coreNotAWholeNumber => 'That isn\'t a whole number.';

  @override
  String get coreSayYesOrNo => 'Say yes or no.';

  @override
  String get coreNotAChoice => 'That isn\'t one of the choices.';

  @override
  String get coreNotAUserId => 'That isn\'t a user ID, like @name:server.';

  @override
  String get coreNotARoomId => 'That isn\'t a room ID or a link to one.';

  @override
  String get coreNotARoomAddress =>
      'That isn\'t a room address, like #name:server.';

  @override
  String get coreNotAMessageId => 'That isn\'t a message ID or a link to one.';

  @override
  String get coreNotAServerName => 'That isn\'t a server name.';

  @override
  String get coreNotAMessageLink => 'That isn\'t a link to a message.';

  @override
  String get sounds => 'Sounds';

  @override
  String get pickASoundFile => 'Pick a sound file';

  @override
  String get pickASoundFileHint =>
      'MP3, Ogg, FLAC, WAV or M4A. The first five seconds are played.';

  @override
  String entranceSoundIs(String sound) {
    return 'Your entrance sound: $sound';
  }

  @override
  String get coreThatIsntASoundMiscordCanRead =>
      'That isn\'t a sound Miscord can read.';

  @override
  String get coreThatSoundFileIsTooBig =>
      'That sound file is too big (20 MB at most).';

  @override
  String get coreGiveTheSoundAName => 'Give the sound a name.';

  @override
  String get coreYouCanHave30SoundsAtMost =>
      'You can have 30 sounds of your own at most.';

  @override
  String get entranceSoundHint =>
      'Everyone in a call hears it as you join. Add your own from the soundboard';

  @override
  String get cantShowHere => 'Can\'t show here';

  @override
  String newMessagesCantShowHere(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count new messages',
      one: 'A new message',
    );
    return '$_temp0 Miscord can\'t show here. Open it to see, or mark it done.';
  }

  @override
  String get pauseForEveryone => 'Pause for everyone';

  @override
  String get playForEveryone => 'Play for everyone';

  @override
  String get stopWatchingForEveryone => 'Stop watching, for everyone';

  @override
  String get watchTogether => 'Watch together';

  @override
  String get watchTogetherExplained =>
      'Everyone in the call watches it with you, in step: anyone can pause it, play it or skip along. Each of you streams it yourself, so it\'s as sharp as your own connection allows. A link to a video file or a PeerTube video; a video in a chat can be put on from its own buttons.';

  @override
  String get watchTogetherLinkHint => 'https://…';

  @override
  String get watch => 'Watch';

  @override
  String get watchTogetherInTheCall => 'Watch together in the call';

  @override
  String get coreThatIsntALink => 'That isn\'t a link.';

  @override
  String get coreOnlyHttpLinksCanBeWatched =>
      'Only http and https links can be watched.';

  @override
  String get coreThatPeerTubeAnswerWasntAVideo =>
      'That PeerTube server\'s answer wasn\'t a video.';

  @override
  String get coreThatPeerTubeVideoHasNoFile =>
      'That PeerTube video has no file to play.';

  @override
  String get forum => 'Forum';

  @override
  String get postsEachWithATitleTagsAnd =>
      'Posts, each with a title, tags and its own thread';

  @override
  String couldntLoadThePosts(Object errorText) {
    return 'Couldn\'t load the posts: $errorText';
  }

  @override
  String get noPostsYet => 'No posts yet';

  @override
  String get noPostsWithTheseTags => 'No posts with these tags';

  @override
  String get startTheFirstWithNewPost => 'Start the first with New post.';

  @override
  String get newPost => 'New post';

  @override
  String get sortPosts => 'Sort posts';

  @override
  String get latestActivity => 'Latest activity';

  @override
  String get newestPosts => 'Newest posts';

  @override
  String get editTags => 'Edit tags';

  @override
  String newPostIn(String forum) {
    return 'New post in $forum';
  }

  @override
  String get postTitle => 'Title';

  @override
  String get postMessage => 'Message';

  @override
  String get tags => 'Tags';

  @override
  String get forumTags => 'Forum tags';

  @override
  String get forumTagsExplained =>
      'Posts can have up to five of these, and the forum can be filtered by them. Renaming one keeps it on its posts.';

  @override
  String get tagName => 'Tag name';

  @override
  String get coreATagNeedsAName => 'A tag needs a name.';

  @override
  String get coreAPostNeedsATitle => 'A post needs a title.';

  @override
  String get coreThisChannelIsntAForum => 'This channel isn\'t a forum.';

  @override
  String get createAChecklist => 'Create a checklist';

  @override
  String get checklistTitle => 'TITLE';

  @override
  String get whatsItFor => 'What\'s it for?';

  @override
  String get checklistItems => 'ITEMS';

  @override
  String itemN(int n) {
    return 'Item $n';
  }

  @override
  String get addAnItem => 'Add an item';

  @override
  String get anyoneCanTickItems => 'Anyone can tick items';

  @override
  String get everyoneHereCanTickThem => 'Everyone here can tick them off.';

  @override
  String get onlyYouCanTickThem => 'Only you can tick them off.';

  @override
  String couldntSendTheChecklist(Object errorText) {
    return 'Couldn\'t send the checklist: $errorText';
  }

  @override
  String nOfMDone(int done, int total) {
    return '$done of $total done';
  }

  @override
  String get anyoneCanTick => 'Anyone can tick';

  @override
  String onlyXCanTick(String name) {
    return 'Only $name can tick';
  }

  @override
  String get coreAChecklistNeedsATitle => 'A checklist needs a title.';

  @override
  String get coreAChecklistNeedsAnItem => 'A checklist needs an item.';

  @override
  String get coreThatMessageIsntAChecklist =>
      'That message isn\'t a checklist.';

  @override
  String get coreNotADeviceCode =>
      'That isn\'t a code for signing a new device in.';

  @override
  String get coreNoQrSignIn =>
      'This server doesn\'t offer signing in with a QR code. Sign in in the browser instead.';

  @override
  String get coreNotAPlace => 'That isn\'t a place on Earth.';

  @override
  String get coreOnlyWhoSentThisChecklistCanTickIt =>
      'Only who sent this checklist can tick it.';

  @override
  String get theirLabelInTheServer => 'Their label in the server';

  @override
  String get aFewWordsBesideYourName =>
      'A few words beside your name here, like “GM” or “EU”';

  @override
  String get yourLabel => 'Label';

  @override
  String get aFewWordsTheyPutBesideTheir =>
      'A few words they put beside their name in the server';

  @override
  String get docs => 'Docs';

  @override
  String get pagesInMarkdownForRulesGuides =>
      'Pages in Markdown for rules, guides and FAQs';

  @override
  String couldntSaveThePage(Object errorText) {
    return 'Couldn\'t save the page: $errorText';
  }

  @override
  String deletePage(String title) {
    return 'Delete “$title”?';
  }

  @override
  String get everyoneHereLosesThisPage =>
      'Everyone here loses this page. It can\'t be brought back.';

  @override
  String get deletePageAction => 'Delete';

  @override
  String get couldntLoadThePages => 'Couldn\'t load the pages.';

  @override
  String get pages => 'Pages';

  @override
  String get newPage => 'New page';

  @override
  String get noPagesYet => 'No pages yet.';

  @override
  String get noPagesYetWriteTheFirst => 'No pages yet. Write the first with +.';

  @override
  String get deletePage2 => 'Delete page';

  @override
  String editedByXAgo(String name, String when) {
    return 'Edited by $name · $when';
  }

  @override
  String get pageTitle => 'Page title';

  @override
  String get write => 'Write';

  @override
  String get previewTab => 'Preview';

  @override
  String get writeInMarkdown =>
      'Write in Markdown: # headings, **bold**, - lists, [links](https://…)';

  @override
  String get pagesArentEndToEndEncrypted =>
      'Pages aren\'t end-to-end encrypted, like a channel\'s name and topic.';

  @override
  String get coreAPageNeedsATitle => 'A page needs a title.';

  @override
  String get coreThatPageIsTooLong => 'That page is too long.';

  @override
  String get coreYouCantEditThisChannelsPages =>
      'You can\'t edit this channel\'s pages.';

  @override
  String get serverInsights => 'Server insights';

  @override
  String get whatsHappeningHereOver30Days =>
      'Joins, leaves and talk over the last 30 days';

  @override
  String get countAgain => 'Count again';

  @override
  String couldntCountThem(Object errorText) {
    return 'Couldn\'t count them: $errorText';
  }

  @override
  String get readingTheLast30Days => 'Reading the last 30 days…';

  @override
  String get theLast30DaysCountsOnly =>
      'The last 30 days, counted from the history this device can read. Counts only: what anyone said isn\'t looked at.';

  @override
  String get someChannelsHaveMoreHistory =>
      'Some channels have more history than was read, so their counts are low.';

  @override
  String get talkedThisWeek => 'Talked this week';

  @override
  String get talkedIn30Days => 'Talked in 30 days';

  @override
  String get insightsJoined => 'Joined';

  @override
  String get insightsLeft => 'Left';

  @override
  String get messagesEachDay => 'Messages each day';

  @override
  String nMessagesOn(int count, String day) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count messages',
      one: '1 message',
    );
    return '$_temp0 on $day';
  }

  @override
  String get joinsAndLeaves => 'Joins and leaves';

  @override
  String joinedLeftOn(int joined, int left, String day) {
    return '$joined joined, $left left on $day';
  }

  @override
  String get busiestHours => 'Busiest hours';

  @override
  String busiestAroundX(String time) {
    return 'Busiest around $time, your time';
  }

  @override
  String nMessagesAround(int count, String time) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count messages',
      one: '1 message',
    );
    return '$_temp0 around $time';
  }

  @override
  String get busiestChannels => 'Busiest channels';

  @override
  String get nobodyHasTalkedYet => 'Nobody has talked in the last 30 days.';

  @override
  String nMessagesFromNPeople(int messages, int people) {
    String _temp0 = intl.Intl.pluralLogic(
      messages,
      locale: localeName,
      other: '$messages messages',
      one: '1 message',
    );
    String _temp1 = intl.Intl.pluralLogic(
      people,
      locale: localeName,
      other: '$people people',
      one: '1 person',
    );
    return '$_temp0 from $_temp1';
  }

  @override
  String workflowFollowing(String source) {
    return 'Following $source';
  }

  @override
  String workflowFollowExplained(String source) {
    return 'Each new message in $source is posted here too, marked with where it\'s from.';
  }

  @override
  String get follow => 'Follow';

  @override
  String get followChannel => 'Follow this channel in your server';

  @override
  String followChannelTitle(String source) {
    return 'Follow $source';
  }

  @override
  String get followChannelExplained =>
      'Each new announcement here is posted in a channel of your server too, saying where it\'s from. Your server\'s Workflows bot posts them; it reads this channel, so it can\'t be encrypted.';

  @override
  String get followChannelNoServers =>
      'You don\'t run a server to follow it in.';

  @override
  String get followChannelServer => 'Server';

  @override
  String get followChannelPostIn => 'Post in';

  @override
  String followingChannelDone(String source) {
    return 'Following $source. Change or stop it in the server\'s Workflows.';
  }

  @override
  String get corePickAChannelToFollow => 'Pick a channel to follow.';

  @override
  String get coreThisChannelIsEncryptedSoIt =>
      'This channel is encrypted, so it can\'t be followed.';

  @override
  String get coreNoHookshot =>
      'Your homeserver has no hookshot for webhooks and feeds.';

  @override
  String get coreHookshotDidntJoin => 'Hookshot didn\'t join the channel.';

  @override
  String get coreHookshotNotInChannel => 'Hookshot isn\'t in this channel.';

  @override
  String get coreWebhookNameTooShort =>
      'A webhook\'s name needs at least 3 characters.';

  @override
  String get coreWebhookNameTooLong =>
      'A webhook\'s name can be at most 64 characters.';

  @override
  String get coreFeedNeedsHttps => 'A feed\'s address starts with https://.';

  @override
  String get coreGameServerPickGame => 'Pick which game the server is for.';

  @override
  String get coreGameServerAddress =>
      'A game server\'s address is its host, and its port if it isn\'t the usual one.';

  @override
  String get coreYourHomeserverHasNoWorkflowsBot =>
      'Your homeserver has no Workflows bot to repost with.';

  @override
  String get coreOnlyInvitedPeopleCanJoinThis =>
      'Only invited people can join this channel, so it can\'t be followed.';

  @override
  String get labelInThisServer => 'Their own label in this server, not a role';

  @override
  String get lookingForGroup => 'Looking for group';

  @override
  String get lfgGame => 'GAME';

  @override
  String get lfgGameHint => 'What are you playing?';

  @override
  String get lfgPlayers => 'PLAYERS';

  @override
  String lfgPlayersIncludingYou(int count) {
    return '$count players, you included';
  }

  @override
  String get lfgWhen => 'WHEN';

  @override
  String get lfgWhenever => 'No set time';

  @override
  String get lfgPickATime => 'Pick a time…';

  @override
  String get lfgNote => 'NOTE';

  @override
  String get lfgNoteHint => 'Anything people should know (optional)';

  @override
  String couldntPostTheGroup(String error) {
    return 'Couldn\'t post it: $error';
  }

  @override
  String lfgNOfM(int count, int total) {
    return '$count of $total';
  }

  @override
  String get lfgFull => 'Full';

  @override
  String get lfgOver => 'Over';

  @override
  String get lfgJoin => 'Join';

  @override
  String get lfgLeave => 'Leave';

  @override
  String get lfgJoinWaitlist => 'Join the waitlist';

  @override
  String lfgWaiting(String names) {
    return 'Waiting: $names';
  }

  @override
  String get lfgYouPosted => 'You posted this, so you\'re in';

  @override
  String get coreSayWhichGame => 'Say which game.';

  @override
  String get coreThatTimeIsntOne => 'That time isn\'t one.';

  @override
  String get coreThatMessageIsntLookingForAGroup =>
      'That message isn\'t looking for a group.';

  @override
  String get coreYouPostedThisGroupSoYoureInIt =>
      'You posted this group, so you\'re in it.';

  @override
  String get coreThisGroupIsOver => 'This group is over.';

  @override
  String get liveWhileObsStreams => 'Live while OBS streams';

  @override
  String get liveWhileObsStreamsExplained =>
      'A red LIVE by your name while OBS on this computer is streaming. Turn on its WebSocket server in OBS: Tools → WebSocket Server Settings.';

  @override
  String get obsLive => 'OBS is streaming: you\'re shown as live';

  @override
  String get obsConnected => 'Connected to OBS; not streaming';

  @override
  String get obsNeedsPassword =>
      'OBS\'s WebSocket server has a password: enter it below';

  @override
  String get obsWrongPassword => 'OBS refused the password';

  @override
  String get obsNotFound =>
      'OBS isn\'t answering: is it open, with its WebSocket server on (port 4455)?';

  @override
  String get whereYourStreamIsWatched =>
      'Where your stream is watched (optional)';

  @override
  String get obsPassword => 'OBS WebSocket password';

  @override
  String get obsPasswordSet => 'Set, and kept on this computer only';

  @override
  String get obsPasswordKeptHere =>
      'Kept on this computer only, never in your account';

  @override
  String get liveNow => 'Live';

  @override
  String get liveHeading => 'LIVE';

  @override
  String get liveMark => 'LIVE';

  @override
  String get streamingNow => 'Streaming now';

  @override
  String get watchStream => 'Watch';

  @override
  String get workflowWhenLive => 'Live alert';

  @override
  String workflowLive(String who, String platform) {
    return 'When $who goes live on $platform';
  }

  @override
  String get workflowLiveExplained =>
      'A post each time the channel goes live, once a stream. It needs keys of your own for Twitch or YouTube, given to the Workflows bot under Live alert keys.';

  @override
  String get liveChannel => 'Channel';

  @override
  String get liveChannelHintTwitch =>
      'Their Twitch name, or their channel\'s address';

  @override
  String get liveChannelHintYoutube =>
      'Their @handle or channel ID (UC…), or their channel\'s address';

  @override
  String get liveName => 'What to call them (optional)';

  @override
  String workflowPostHintLive(
    String name,
    String title,
    String game,
    String url,
  ) {
    return 'Empty for \"🔴 Name is live: title\" and the link. $name, $title, $game and $url are filled in.';
  }

  @override
  String get liveAlertKeys => 'Live alert keys';

  @override
  String get liveAlertKeysExplained =>
      'Live alerts need keys of your own: a Twitch application\'s client ID and secret (dev.twitch.tv/console), and a YouTube Data API key (console.cloud.google.com). They\'re sent to this server\'s Workflows bot alone and kept there, not in the server, so members can\'t read them, and they\'re never shown again here.';

  @override
  String get keysSet => 'Set';

  @override
  String get keysNotSet => 'Not set';

  @override
  String get forgetKeys => 'Forget';

  @override
  String get twitchClientId => 'Client ID';

  @override
  String get twitchClientSecret => 'Client secret';

  @override
  String get youtubeApiKey => 'API key';

  @override
  String get corePickTwitchOrYoutube => 'Pick Twitch or YouTube.';

  @override
  String get coreLiveChannel =>
      'A channel is its Twitch name, or its YouTube @handle or channel ID, or its address.';

  @override
  String get coreNoWorkflowsBotForKeys =>
      'This server\'s box has no Workflows bot to give keys to.';

  @override
  String get coreWorkflowsBotUnsafe =>
      'The Workflows bot isn\'t at a safe address.';

  @override
  String get coreOnlyAdminsGiveKeys =>
      'Only those who can change the server\'s workflows can give it keys.';

  @override
  String get transcript => 'Transcript';

  @override
  String get transcriptListening => 'Listening…';

  @override
  String get transcriptNothingHeard => 'No words heard';

  @override
  String get transcriptModelTitle => 'Transcripts on this device';

  @override
  String transcriptModelAsk(String size) {
    return 'Transcripts are made on this device, so voice messages are never sent anywhere to be heard, encrypted ones included. That needs a speech model of $size, fetched once from Hugging Face and kept for every account here. Fetch it now?';
  }

  @override
  String get transcriptModelFetch => 'Fetch it';

  @override
  String get transcriptModelFetching => 'Fetching the speech model…';

  @override
  String get voiceTranscripts => 'Voice message transcripts';

  @override
  String get voiceTranscriptsAbout =>
      'Transcript under a voice message writes out what it says, made on this device by a small speech model (OpenAI\'s Whisper): nothing is sent anywhere to be heard. Transcripts are kept with your other messages here.';

  @override
  String transcriptModelHere(String size) {
    return 'The speech model is on this device ($size).';
  }

  @override
  String transcriptModelNotHere(String size) {
    return 'The speech model isn\'t here yet ($size); it\'s fetched the first time you ask for a transcript.';
  }

  @override
  String get deleteModel => 'Delete';

  @override
  String get coreTranscriptModelMissing =>
      'The transcript model isn\'t on this device yet.';

  @override
  String get connections => 'CONNECTIONS';

  @override
  String get connectionsHint => 'Steam, Twitch, GitHub and more';

  @override
  String linkedAccountLinksBack(String site) {
    return 'This $site account says it\'s this Matrix account';
  }

  @override
  String get linkedAccountHintSteam => 'Profile name or address';

  @override
  String get linkedAccountHintName => 'Name or address';

  @override
  String get linkedAccountAlready => 'That one\'s already on your profile.';

  @override
  String get removeLinkedAccount => 'Remove';

  @override
  String get addLinkedAccount => 'Add';

  @override
  String get linkedAccountsHowToCheck =>
      'Anyone can say any account is theirs, so cards show a ✓ only where the account says so back: put your Matrix ID in your GitHub, Mastodon, Bluesky or Steam profile, or a rel=\"me\" link to it on your website. Twitch and YouTube can\'t be checked.';

  @override
  String get checkLinkedAccounts => 'Check connections';

  @override
  String get checkLinkedAccountsDetail =>
      'A ✓ on a profile\'s GitHub, Mastodon, Bluesky, Steam or website when it links back. Opening a card that has them asks those sites from this device.';

  @override
  String get disappearingMessages => 'Disappearing messages';

  @override
  String get disappearingMessagesAbout =>
      'New messages here are deleted for everyone this long after they\'re sent. Others\' apps, screenshots and copies can still keep them, and pictures stay on the server until its admin clears them.';

  @override
  String get disappearingOff => 'Off';

  @override
  String disappearingMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count minutes',
      one: '1 minute',
    );
    return '$_temp0';
  }

  @override
  String disappearingHours(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count hours',
      one: '1 hour',
    );
    return '$_temp0';
  }

  @override
  String disappearingDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days',
      one: '1 day',
    );
    return '$_temp0';
  }

  @override
  String disappearingWeeks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count weeks',
      one: '1 week',
    );
    return '$_temp0';
  }

  @override
  String disappearsAt(String when) {
    return 'Disappears $when';
  }

  @override
  String messagesDisappearAfter(String after) {
    return 'Messages here disappear after $after';
  }

  @override
  String get viewOnce => 'View once';

  @override
  String get viewOnceAbout =>
      'Opens once for each person, then goes. They can still take a screenshot or a photo of their screen.';

  @override
  String get viewOncePhoto => 'Photo · view once';

  @override
  String get viewOnceVideo => 'Video · view once';

  @override
  String get viewOncePhotoSent => 'You sent a view-once photo';

  @override
  String get viewOnceVideoSent => 'You sent a view-once video';

  @override
  String get viewOnceOpened => 'Opened';

  @override
  String get coreNotATimer => 'That isn\'t one of the timers.';

  @override
  String get promptCopyTitle => 'Copy this?';

  @override
  String get commandArgumentNeeded => 'Needed';

  @override
  String get commandArgumentNumber => 'A whole number';

  @override
  String get commandArgumentRoomHint => 'A room link or !id:server';

  @override
  String get commandArgumentMessageHint => 'A link to a message';

  @override
  String get commandArgumentSeveral => 'several, with spaces between';

  @override
  String get commandArgumentNone => 'None';

  @override
  String get yes => 'Yes';

  @override
  String get no => 'No';

  @override
  String get checklistAddItem => 'Add an item';

  @override
  String get checklistNewItem => 'New item';

  @override
  String get coreOnlySenderAddsToChecklist =>
      'Only who sent this checklist can add to it.';

  @override
  String get moveThisTime => 'Move this time';

  @override
  String get everyTime => 'Every time';

  @override
  String justOn(String day) {
    return 'Just $day';
  }

  @override
  String get addACover => 'Add a cover picture';

  @override
  String get changeTheCover => 'Change the cover';

  @override
  String get removeTheCover => 'Remove the cover';

  @override
  String get everyServersEvents => 'Every server\'s events';

  @override
  String get justWhatImGoingTo => 'Just what I\'m going to';

  @override
  String get feedOfEveryServer =>
      'Your calendar app shows the events of every server you\'re in, ones you join later too, and keeps them up to date: new ones, changes and cancellations show up there by themselves, within a few hours.';

  @override
  String get feedOfWhatYoureGoingTo =>
      'Your calendar app shows the events you\'ve said you\'re going to or interested in, from every server you\'re in, and keeps them up to date within a few hours.';

  @override
  String get feedStoppedYourEvents =>
      'The feed is stopped. Calendars subscribed to it stop getting your events.';

  @override
  String get showAsAGallery => 'Show as a gallery';

  @override
  String get showAsAList => 'Show as a list';

  @override
  String get addAPicture => 'Add a picture';

  @override
  String get removeThePicture => 'Remove the picture';

  @override
  String get turnIntoForum => 'Turn into a forum';

  @override
  String turnIntoForumExplain(String name) {
    return '$name becomes a forum: new messages start posts, each a thread with a title. Messages already there show as posts too. Members can\'t post in it as a channel any more.';
  }

  @override
  String couldntTurnIntoForum(String error) {
    return 'Couldn\'t make it a forum: $error';
  }

  @override
  String get iosSaysWhenTheIconChanges =>
      'iOS tells you when the icon changes.';

  @override
  String get theDockShowsItWhileMiscordIsOpen =>
      'The Dock shows it while Miscord is open.';

  @override
  String get pinnedTaskbarButtonsKeepTheirIcon =>
      'A pinned taskbar button can keep the old icon until you next sign in to Windows.';

  @override
  String stageAudience(int count) {
    return 'Audience — $count';
  }

  @override
  String get stageSpeakers => 'Speakers';

  @override
  String get inviteToSpeak => 'Invite to speak';

  @override
  String get moveToAudience => 'Move to audience';

  @override
  String get askToSpeak => 'Ask to speak';

  @override
  String get stopAskingToSpeak => 'Stop asking to speak';

  @override
  String get youreInTheAudience =>
      'You\'re in the audience. Raise your hand to ask to speak.';

  @override
  String get speakOnStage => 'Speak';

  @override
  String get leaveTheStage => 'Leave the stage';

  @override
  String get stageChannel => 'Stage channel';

  @override
  String get stageChannelHelp =>
      'A few speak and everyone else listens. Moderators bring people up on stage when they raise a hand.';

  @override
  String couldntChangeTheStage(Object errorText) {
    return 'Couldn\'t change who\'s on stage: $errorText';
  }

  @override
  String get jellyfin => 'Jellyfin';

  @override
  String get jellyfinSignInExplained =>
      'Sign in to your Jellyfin server to pick something from it. Everyone who watches needs their own sign-in there. Miscord keeps yours in your account, sealed, so your other devices have it too.';

  @override
  String get jellyfinAddress => 'Server address';

  @override
  String jellyfinSearch(String server) {
    return 'Search $server';
  }

  @override
  String get jellyfinLibraries => 'Libraries';

  @override
  String jellyfinSignedInAs(String name) {
    return 'Signed in as $name';
  }

  @override
  String get jellyfinAnotherServer => 'Another server';

  @override
  String get jellyfinNothingHere => 'Nothing to watch here.';

  @override
  String get jellyfinSignInToWatch => 'Sign in to Jellyfin';

  @override
  String get audioAndSubtitles => 'Audio and subtitles';

  @override
  String get subtitles => 'Subtitles';

  @override
  String get trackAutomatic => 'Automatic';

  @override
  String trackNumber(String number) {
    return 'Track $number';
  }

  @override
  String get coreJellyfinNotAnAddress => 'That isn\'t a server\'s address.';

  @override
  String get coreJellyfinAddressScheme =>
      'A Jellyfin server\'s address starts with https:// or http://.';

  @override
  String get coreJellyfinNotAServer =>
      'That doesn\'t look like a Jellyfin server: it didn\'t say which it is.';

  @override
  String get coreJellyfinDidntSignIn => 'Jellyfin didn\'t sign us in.';

  @override
  String get coreJellyfinNotSignedIn =>
      'You\'re not signed in to that Jellyfin server: sign in from Watch together first.';

  @override
  String get coreJellyfinAddressBroken =>
      'That Jellyfin server\'s address is broken.';

  @override
  String get coreClipNothingYet =>
      'There\'s nothing to clip yet: give the stream a moment.';

  @override
  String get coreClipNotKept =>
      'That stream isn\'t kept for clips: watch it, with clips on in the call\'s settings.';

  @override
  String get keepClips => 'Keep clips of streams';

  @override
  String get keepClipsHint =>
      'The last 30 seconds of a stream you watch is kept on this device, so you can clip it. Uses some processor time while you watch.';

  @override
  String get clipStream => 'Clip the last 30 seconds';

  @override
  String get clipsNowOn =>
      'Clips are on now. From here on the last 30 seconds of streams you watch are kept: clip again in a moment.';

  @override
  String clipOf(String name) {
    return 'Clip of $name\'s stream';
  }

  @override
  String clipReadyBody(int seconds, String size) {
    return 'The last $seconds seconds, $size. Only on this device until you save or post it.';
  }

  @override
  String get postClipInChannel => 'Post in the channel';

  @override
  String get clipPosted => 'Clip posted.';

  @override
  String get clipSaved => 'Clip saved.';

  @override
  String get inviteNeverExpires => 'Never';

  @override
  String inviteMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count minutes',
      one: '1 minute',
    );
    return '$_temp0';
  }

  @override
  String inviteHours(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count hours',
      one: '1 hour',
    );
    return '$_temp0';
  }

  @override
  String inviteDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days',
      one: '1 day',
    );
    return '$_temp0';
  }

  @override
  String get inviteNoUseLimit => 'No limit';

  @override
  String inviteUses(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count uses',
      one: '1 use',
    );
    return '$_temp0';
  }

  @override
  String couldntMakeAnInviteLink(Object error) {
    return 'Couldn\'t make an invite link: $error';
  }

  @override
  String get createInviteLink => 'Create invite link';

  @override
  String get yourInviteLinkNeverExpires => 'Your invite link never expires';

  @override
  String yourInviteLinkExpiresIn(Object when) {
    return 'Your invite link expires in $when';
  }

  @override
  String get newcomersCanSignUpWithIt => 'newcomers can sign up with it';

  @override
  String get inviteLinkSettings => 'Invite link settings';

  @override
  String get editInviteLink => 'Edit invite link';

  @override
  String get expireAfter => 'Expire after';

  @override
  String get maxNumberOfUses => 'Max number of uses';

  @override
  String get generateANewLink => 'Make link';

  @override
  String couldntLoadTheInviteLinks(Object error) {
    return 'Couldn\'t load the invite links: $error';
  }

  @override
  String get inviteLinks => 'Invite links';

  @override
  String get inviteLinksSubtitle =>
      'Links people join the server with, who made them, and ending them';

  @override
  String get onlyYourOwnInviteLinks =>
      'Only your own links: you can\'t change the server\'s settings.';

  @override
  String noInviteLinksGoing(Object name) {
    return 'No invite links to $name are going. Make one from Invite people.';
  }

  @override
  String madeBy(Object name) {
    return 'Made by $name';
  }

  @override
  String inviteUsedTimes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Used $count times',
      one: 'Used once',
      zero: 'Not used yet',
    );
    return '$_temp0';
  }

  @override
  String inviteUsedOf(int uses, int max) {
    return 'Used $uses of $max';
  }

  @override
  String inviteExpiresOn(Object when) {
    return 'Expires $when';
  }

  @override
  String get endInviteLink => 'End';

  @override
  String joiningServer(Object name) {
    return 'Joining $name';
  }

  @override
  String invitedYouSignInOrMake(Object inviter, Object name) {
    return '$inviter invited you. Sign in, or make an account, and you\'ll be in $name.';
  }

  @override
  String inviteSignInOrMake(Object name) {
    return 'Sign in, or make an account, and you\'ll be in $name.';
  }

  @override
  String couldntJoinWithThatInviteLink(Object error) {
    return 'Couldn\'t join with that invite link: $error';
  }

  @override
  String get coreInvitesUnavailable => 'Your server can\'t make invite links.';

  @override
  String get coreInvitesNotInServer => 'You\'re not in that server.';

  @override
  String get coreNotAnInviteLink => 'That isn\'t an invite link.';

  @override
  String askToScanThisCode(Object name) {
    return 'Ask $name to scan this code with their phone, in Miscord or Element, or compare emoji instead.';
  }

  @override
  String scanThisCodeWithYourPhone(Object name) {
    return 'Scan this code with $name, in Miscord or Element on your phone, or compare emoji instead.';
  }

  @override
  String get compareEmojiInstead => 'Compare emoji instead';

  @override
  String get scanTheirCode => 'Scan their code';

  @override
  String get switchCamera => 'Switch camera';

  @override
  String pointYourCameraAtTheCode(Object name) {
    return 'Point your camera at the code $name shows.';
  }

  @override
  String canShowACodeScanIt(Object name) {
    return '$name can show a QR code. Scan it with your camera, or compare emoji instead.';
  }

  @override
  String codeScannedWaitingFor(Object name) {
    return 'Code scanned. Waiting for $name to confirm…';
  }

  @override
  String theCodeWasScannedDoesSay(Object name) {
    return 'The code was scanned. Does $name say it worked?';
  }

  @override
  String get itWorked => 'It worked';

  @override
  String get itDidnt => 'It didn\'t';

  @override
  String get scanTheCode => 'Scan the code';

  @override
  String get didItWork => 'Did it work?';

  @override
  String get pickYourRoles => 'Pick your roles';

  @override
  String get pickYourRolesAbout =>
      'Tap a role to take it or drop it. Some open channels of their own.';

  @override
  String couldntChangeYourRole(Object error) {
    return 'Couldn\'t change your role: $error';
  }

  @override
  String get membersCanPickThisRole => 'Members can pick this role';

  @override
  String get membersCanPickThisRoleAbout =>
      'It\'s offered in the server guide, and anyone in the server can take it or drop it. Its channels open at once; its colour and permissions follow once someone who manages roles has Miscord open.';

  @override
  String get coreRoleHasNoRoom => 'That role has no room to be picked by.';

  @override
  String get coreCantPickThatRole => 'You can\'t pick that role.';

  @override
  String get underYourName => 'Under your name';

  @override
  String get underYourNameExplained =>
      'The line under your name at the foot of the channel list. Only you see it there.';

  @override
  String get underNamePlaying => 'What\'s playing';

  @override
  String get underNamePlayingExplained =>
      'What you\'re playing, or your custom status while nothing is.';

  @override
  String get underNameStatus => 'Status first';

  @override
  String get underNameStatusExplained =>
      'Your custom status, or what you\'re playing while you haven\'t set one.';

  @override
  String get underNameStatusOnly => 'Status only';

  @override
  String get underNameStatusOnlyExplained =>
      'Your custom status, never what you\'re playing.';

  @override
  String get underNameGames => 'Games';

  @override
  String get underNameMusic => 'Music';

  @override
  String get underNameStreaming => 'Streaming';

  @override
  String streamsUpToOnThisServer(String quality) {
    return 'This server streams up to $quality.';
  }

  @override
  String messageTooLongForServer(String over, String max) {
    return '$over too long: your server takes messages up to $max.';
  }

  @override
  String yourServerTakesFilesUpTo(String size) {
    return 'Your server takes files up to $size.';
  }

  @override
  String overYourServersLimit(String size) {
    return 'Over your server\'s $size limit';
  }

  @override
  String get playCallThrough => 'Play the call through';

  @override
  String get automaticOutput => 'Automatic';

  @override
  String get automaticOutputExplained =>
      'A headset when there\'s one, otherwise the speaker';

  @override
  String get phoneEarpiece => 'Phone';

  @override
  String get headphones => 'Headphones';

  @override
  String get usbHeadset => 'USB headset';

  @override
  String get bluetooth => 'Bluetooth';

  @override
  String get hearingAid => 'Hearing aid';

  @override
  String get chooseFiles => 'Choose files';

  @override
  String get pictures => 'Pictures';

  @override
  String get videos => 'Videos';

  @override
  String get documents => 'Documents';

  @override
  String get downloads => 'Downloads';

  @override
  String get music => 'Music';

  @override
  String get memoryCard => 'Memory card';

  @override
  String get homeFolder => 'Home';

  @override
  String get chooseAFolder => 'Choose a folder';

  @override
  String get chooseThisFolder => 'Choose this folder';

  @override
  String get nothingHere => 'Nothing here';

  @override
  String chooseCount(int count) {
    return 'Choose $count';
  }

  @override
  String galleryPosition(int at, int count) {
    return '$at of $count';
  }

  @override
  String get previous => 'Previous';

  @override
  String videoNamed(String filename) {
    return 'Video: $filename';
  }

  @override
  String mediaInChannel(String name) {
    return 'Media in $name';
  }

  @override
  String get noPicturesOrVideosHereYet => 'No pictures or videos here yet';

  @override
  String get thatsEverything => 'That\'s everything';

  @override
  String get lookFurtherBack => 'Look further back';

  @override
  String get picturesAndVideos => 'Pictures and videos';

  @override
  String showFollowedPosts(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Show the $count posts you follow',
      one: 'Show the post you follow',
    );
    return '$_temp0';
  }

  @override
  String get hideFollowedPosts => 'Hide the posts you follow';

  @override
  String get channelGroupPut => 'Put in a group…';

  @override
  String get channelGroupTitle => 'Group this channel';

  @override
  String get channelGroupNote =>
      'Your groups are only for you, on all your devices.';

  @override
  String get channelGroupNone => 'Not in a group';

  @override
  String get channelGroupNew => 'New group…';

  @override
  String get channelGroupNewTitle => 'New group';

  @override
  String get channelGroupRename => 'Rename group';

  @override
  String get channelGroupName => 'Group name';

  @override
  String get channelGroupUngroup => 'Ungroup';

  @override
  String channelGroupFailed(String reason) {
    return 'Couldn\'t save your groups: $reason';
  }

  @override
  String get scanAQrCode => 'Scan a QR code';

  @override
  String get scanAQrCodeSubtitle =>
      'Sign in on another device by scanning the code it shows.';

  @override
  String get linkNeedsBrowserSignIn =>
      'This device signed in with a password, and only devices signed in through your server\'s page in the browser can link others. Sign out and back in that way to link devices from here.';

  @override
  String get signOutQuestion => 'Sign out of this device?';

  @override
  String get signOutQuestionBody =>
      'To read your encrypted messages after signing back in, you\'ll need your recovery key or another device that\'s signed in.';

  @override
  String get signInScanACodeInstead => 'Scan a code instead';

  @override
  String get signInPointTheCamera =>
      'On a device you\'re signed in on, open Settings → Account security → Sessions → Link a new device, and point this camera at the code it shows.';

  @override
  String get signInEnterTheseOnOther =>
      'On your other device, enter these two digits.';

  @override
  String get coreNotASignInCode =>
      'That isn\'t a code for signing in on another device.';

  @override
  String get showMyCodeInstead => 'Show my code instead';

  @override
  String get streamerMode => 'Streamer mode';

  @override
  String get streamerModeSubtitle => 'Hide what a stream shouldn\'t show';

  @override
  String get streamerModeExplained =>
      'While it\'s on, Miscord hides what you\'d rather a stream or a shared screen didn\'t show. Turn it on here or from the menu by your name.';

  @override
  String get streamerModeIsOn => 'Streamer mode is on';

  @override
  String get turnOnByItself => 'Turn on by itself';

  @override
  String get whenYouShareYourScreen => 'When you share your screen';

  @override
  String get whenAStreamingAppIsRunning =>
      'When OBS or another streaming app is running';

  @override
  String get streamingAppsLookedFor =>
      'OBS, Streamlabs, XSplit, Twitch Studio, PRISM Live Studio, vMix and Meld Studio';

  @override
  String streamingAppFound(String app) {
    return '$app is running now';
  }

  @override
  String get askFirst => 'Ask first';

  @override
  String get askFirstExplained =>
      'A message asks before it turns on, rather than turning on by itself';

  @override
  String get whileItsOnHide => 'While it\'s on';

  @override
  String get hidePersonalInformation => 'Hide personal information';

  @override
  String get hidePersonalInformationExplained =>
      'Matrix IDs, email, server addresses, the recovery key and the log';

  @override
  String get hideLinks => 'Hide links';

  @override
  String get hideLinksExplained =>
      'Invite, call, calendar and webhook links, and codes for linking devices and other chat apps';

  @override
  String get hideMessagePreviews => 'Hide message previews';

  @override
  String get hideMessagePreviewsExplained =>
      'DM previews in the list, and what notifications say';

  @override
  String get noNotifications => 'No notifications';

  @override
  String get noNotificationsExplained =>
      'No notification pop-ups or their sounds while it\'s on';

  @override
  String get hiddenWhileStreaming => 'Hidden while streaming';

  @override
  String get youreSharingYourScreen => 'You\'re sharing your screen';

  @override
  String streamingAppIsRunning(String app) {
    return '$app is running';
  }

  @override
  String turnOnStreamerModeBecause(String reason) {
    return '$reason. Turn on streamer mode?';
  }

  @override
  String get turnOn => 'Turn on';

  @override
  String get always => 'Always';

  @override
  String get onMobileData => 'On mobile data';

  @override
  String get dataSaver => 'Data saver';

  @override
  String get dataSaverSubtitle => 'Use less mobile data';

  @override
  String get dataSaverExplained =>
      'While it\'s on, GIFs and videos don\'t play by themselves, pictures come smaller and big ones wait for a tap, link cards go without pictures, and video in calls is lighter.';

  @override
  String get dataSaverIsOnNow => 'Saving now: this network is metered';

  @override
  String get dataSaverNotMetered =>
      'Not saving now: this network isn\'t metered';

  @override
  String get dataSaverCantTell =>
      'This device doesn\'t say whether its network is metered, so only Always saves here';

  @override
  String get tapToLoad => 'Tap to load';

  @override
  String tapToLoadSize(String size) {
    return 'Tap to load ($size)';
  }

  @override
  String get readAloud => 'Read aloud';

  @override
  String get readAloudAsTheyCome => 'Read new messages aloud';

  @override
  String get readsItAloudToThose =>
      'Reads it aloud to those with the channel open';

  @override
  String get aLink => 'a link';

  @override
  String readAloudSaid(String name, String message) {
    return '$name said $message';
  }

  @override
  String get readAloudSubtitle => '/tts messages, and channels read to you';

  @override
  String get readAloudExplained =>
      'Messages are read with this device\'s own voices; their text doesn\'t leave it.';

  @override
  String get readTtsMessages => 'Read /tts messages';

  @override
  String get readTtsMessagesDetail =>
      'Messages sent with /tts are read aloud while their channel is open';

  @override
  String get sayWhoSentIt => 'Say who sent it';

  @override
  String get speakingRate => 'Speed';

  @override
  String get theSystemsVoice => 'The system\'s own';

  @override
  String get tryIt => 'Try it';

  @override
  String get readAloudSample => 'This is how messages will sound.';

  @override
  String get readAloudRooms => 'Read as they come';

  @override
  String get noRoomsReadAloud =>
      'None yet. Pick Read new messages aloud from a channel\'s or DM\'s menu.';

  @override
  String get stopReadingRoom => 'Stop reading it';

  @override
  String get stopReading => 'Stop reading';

  @override
  String get allLanguages => 'All languages';

  @override
  String get searchVoices => 'Search voices';

  @override
  String get noVoicesHere => 'There are no voices to read with on this device.';

  @override
  String get noVoicesLinux =>
      'There are no voices to read with. Install speech-dispatcher (and a voice such as espeak-ng) from your distribution to read aloud.';

  @override
  String get noVoicesSailfish =>
      'Sailfish OS has no voices Miscord can read with yet.';

  @override
  String signInOnAppsPage(String app) {
    return 'Sign in on $app\'s own page, here in Miscord. Miscord collects what it needs from the page when you\'re done.';
  }

  @override
  String get openSignInPage => 'Open the sign-in page';

  @override
  String get orPasteFromABrowser =>
      'Or sign in in a browser and paste what it left:';

  @override
  String completingAppsCheck(String app) {
    return 'Completing $app\'s security check…';
  }

  @override
  String appsCheckDidntFinish(String app) {
    return '$app\'s security check didn\'t finish. Try again, or try again later.';
  }

  @override
  String appsCheckNeedsPhone(String app) {
    return '$app asked for a security check that has to run in Miscord\'s own browser, which this device doesn\'t have yet. Sign in from Miscord on an Android phone, iPhone or Mac instead: it\'s done once for every device on your account.';
  }

  @override
  String get installUpdate => 'Install';

  @override
  String get needsUntrustedSoftwareAllowed =>
      'Sailfish asks first. If it won\'t install, turn on Settings → Untrusted software → Allow untrusted software.';

  @override
  String get catchingUpTitle => 'Catching up';

  @override
  String catchingUpIn(String place) {
    return 'Catching up in $place';
  }

  @override
  String catchingUpCount(int messages, int chats) {
    String _temp0 = intl.Intl.pluralLogic(
      messages,
      locale: localeName,
      other: '$messages earlier messages',
      one: '1 earlier message',
    );
    String _temp1 = intl.Intl.pluralLogic(
      chats,
      locale: localeName,
      other: '$chats chats',
      one: '1 chat',
    );
    return '$_temp0 in $_temp1, unread, without a notification each';
  }

  @override
  String appsChatsLeftBehind(int count, String app) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count chats',
      one: '1 chat',
    );
    return '$_temp0 from $app still in your lists, with nothing signed in to keep them going.';
  }

  @override
  String get removeThem => 'Remove them';

  @override
  String removeAppsChatsTitle(String app) {
    return 'Remove $app\'s chats?';
  }

  @override
  String removeAppsChatsBody(int count, String app) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'all $count chats',
      one: 'the chat',
    );
    return 'You\'ll leave $_temp0 $app brought in, and its space. They go from your lists on every device, and signing in again brings them back.';
  }

  @override
  String leftAppsChats(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Left $count chats.',
      one: 'Left 1 chat.',
    );
    return '$_temp0';
  }

  @override
  String uploadToThread(String thread) {
    return 'Upload to “$thread”';
  }

  @override
  String appSettingsBeforeSigningIn(String app) {
    return 'These take effect once you\'ve signed in to $app and its chats have come in.';
  }

  @override
  String get whereItsChatsGo => 'Where its chats go';

  @override
  String get onTheServerList => 'On the server list';

  @override
  String appOnTheServerListDetail(String app) {
    return '$app\'s own icon on the left, holding all its chats. Off, its chats go to Direct Messages and Home instead.';
  }

  @override
  String get appChatsInDirectMessages => 'In Direct Messages';

  @override
  String inDirectMessagesDetail(String app) {
    return 'Which of $app\'s chats also show in Direct Messages. Pinned ones always do, and a chat\'s menu can move it in or out.';
  }

  @override
  String inDirectMessagesOffTheList(String app) {
    return 'With $app off the server list, all its chats show in Direct Messages.';
  }

  @override
  String get dmsNone => 'None';

  @override
  String get dmsPicked => 'Ones I pick';

  @override
  String get dmsAll => 'All';

  @override
  String noAppChatsToPick(String app) {
    return 'No chats from $app yet.';
  }

  @override
  String appNotificationsOnceSignedIn(String app) {
    return 'Once $app\'s chats have come in, choose here what notifies you.';
  }

  @override
  String whatPeopleThereSee(String app) {
    return 'What people on $app see';
  }

  @override
  String appReadReceiptsDetail(String app) {
    return 'People on $app see how far you\'ve read. This only applies while read receipts are on in Privacy.';
  }

  @override
  String appTypingDetail(String app) {
    return 'People on $app see when you\'re typing. This only applies while typing is shown in Privacy.';
  }

  @override
  String appSettingsFor(String app) {
    return '$app settings';
  }

  @override
  String get showInDirectMessages => 'Show in Direct Messages';

  @override
  String get hideFromDirectMessages => 'Hide from Direct Messages';

  @override
  String get naturalVoices => 'Natural voices';

  @override
  String naturalVoicesDetail(String size) {
    return 'Piper\'s voices sound more like people, and speak on this device too. English only for now; each is a download of about $size.';
  }

  @override
  String piperVoiceDetail(String language, String licence, String size) {
    return '$language · $licence · $size';
  }

  @override
  String get getVoice => 'Get';

  @override
  String removeVoiceNamed(String name) {
    return 'Remove $name';
  }

  @override
  String couldntGetVoice(String name, String error) {
    return 'Couldn\'t get $name: $error';
  }

  @override
  String get remix => 'Remix';

  @override
  String get copyPicture => 'Copy picture';

  @override
  String get rotate => 'Rotate';

  @override
  String get pictureCopied => 'Picture copied';

  @override
  String get couldntCopyPicture => 'Couldn\'t copy the picture';

  @override
  String get goToMessage => 'Go to the message';
}

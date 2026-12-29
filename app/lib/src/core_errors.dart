/// The core's fixed error messages, each to the app's words for it, so
/// what the core says reaches the screen in the app's language. Its
/// English text is the code: test/core_errors_test.dart checks every one
/// in ../core is here.
///
/// Made from ../core by hand-run tooling; add a line for a new one.
library;

import 'l10n.dart';

const Map<String, String Function(L)> coreErrors = {
  "Verify this session to send: messages go only between verified sessions, and this one isn't yet.":
      _coreSendUnverified,
  'Set up verification for your account to send: messages go only between verified sessions.': _coreSendNoCrossSigning,
  'Someone you verified has a new identity: acknowledge it above the message box, then send again.':
      _coreSendVerifiedChanged,
  "That isn't a server's address.": _coreJellyfinNotAnAddress,
  "A Jellyfin server's address starts with https:// or http://.": _coreJellyfinAddressScheme,
  "That doesn't look like a Jellyfin server: it didn't say which it is.": _coreJellyfinNotAServer,
  "Jellyfin didn't sign us in.": _coreJellyfinDidntSignIn,
  "You're not signed in to that Jellyfin server: sign in from Watch together first.": _coreJellyfinNotSignedIn,
  "That Jellyfin server's address is broken.": _coreJellyfinAddressBroken,
  "There's nothing to clip yet: give the stream a moment.": _coreClipNothingYet,
  "That stream isn't kept for clips: watch it, with clips on in the call's settings.": _coreClipNotKept,
  'A page needs a title.': _coreAPageNeedsATitle,
  'That page is too long.': _coreThatPageIsTooLong,
  "You can't edit this channel's pages.": _coreYouCantEditThisChannelsPages,
  'A checklist needs a title.': _coreAChecklistNeedsATitle,
  'A checklist needs an item.': _coreAChecklistNeedsAnItem,
  "That message isn't a checklist.": _coreThatMessageIsntAChecklist,
  "That isn't a code for signing a new device in.": _coreNotADeviceCode,
  "That isn't a code for signing in on another device.": _coreNotASignInCode,
  "This server doesn't offer signing in with a QR code.": _coreNoQrSignIn,
  "That isn't a place on Earth.": _coreNotAPlace,
  'Only who sent this checklist can tick it.': _coreOnlyWhoSentThisChecklistCanTickIt,
  'Only who sent this checklist can add to it.': _coreOnlySenderAddsToChecklist,
  'Say which game.': _coreSayWhichGame,
  "That time isn't one.": _coreThatTimeIsntOne,
  "That message isn't looking for a group.": _coreThatMessageIsntLookingForAGroup,
  "You posted this group, so you're in it.": _coreYouPostedThisGroupSoYoureInIt,
  'This group is over.': _coreThisGroupIsOver,
  'Pick Twitch or YouTube.': _corePickTwitchOrYoutube,
  "The transcript model isn't on this device yet.": _coreTranscriptModelMissing,
  'A channel is its Twitch name, or its YouTube @handle or channel ID, or its address.': _coreLiveChannel,
  "This server's box has no Workflows bot to give keys to.": _coreNoWorkflowsBotForKeys,
  "The Workflows bot isn't at a safe address.": _coreWorkflowsBotUnsafe,
  "Only those who can change the server's workflows can give it keys.": _coreOnlyAdminsGiveKeys,
  "That isn't one of the timers.": _coreNotATimer,
  "A role can't be linked to that kind of account.": _coreNotALinkableKind,
  'A tag needs a name.': _coreATagNeedsAName,
  'A post needs a title.': _coreAPostNeedsATitle,
  "This channel isn't a forum.": _coreThisChannelIsntAForum,
  "That isn't a link.": _coreThatIsntALink,
  "Only http and https links can be watched.": _coreOnlyHttpLinksCanBeWatched,
  "That PeerTube server's answer wasn't a video.": _coreThatPeerTubeAnswerWasntAVideo,
  "That PeerTube video has no file to play.": _coreThatPeerTubeVideoHasNoFile,
  'That isn\'t a calendar link.': _coreThatIsntACalendarLink,
  "You don't have permission to set this channel's status.": _coreYouCantSetThisChannelsStatus,
  "You're not in the call yet.": _coreYoureNotInTheCallYet,
  'Pick an emoji.': _corePickAnEmoji,
  "That isn't a sound Miscord can read.": _coreThatIsntASoundMiscordCanRead,
  'That sound file is too big (20 MB at most).': _coreThatSoundFileIsTooBig,
  'Give the sound a name.': _coreGiveTheSoundAName,
  'You can have 30 sounds of your own at most.': _coreYouCanHave30SoundsAtMost,
  'That calendar is too big to read.': _coreThatCalendarIsTooBig,
  "Your server doesn't bridge that app.": _coreYourServerDoesntBridgeThatApp,
  "Your server's bridge for that app has no web address.": _coreYourServersBridgeHasNoWebAddress,
  'That picture\'s too big for a board (8 MB at most).': _coreThatPictureIsTooBigFor,
  'A form can have 5 fields at most.': _coreAFormCanHave5Fields,
  'A form needs a field to fill in.': _coreAFormNeedsAFieldTo,
  'Pick a channel for each form.': _corePickAChannelForEachForm,
  "Pick a channel to follow.": _corePickAChannelToFollow,
  "This channel is encrypted, so it can't be followed.": _coreThisChannelIsEncryptedSoIt,
  "Your homeserver has no Workflows bot to repost with.": _coreYourHomeserverHasNoWorkflowsBot,
  "Pick which game the server is for.": _coreGameServerPickGame,
  "A game server's address is its host, and its port if it isn't the usual one.": _coreGameServerAddress,
  "Your homeserver has no hookshot for webhooks and feeds.": _coreNoHookshot,
  "Hookshot didn't join the channel.": _coreHookshotDidntJoin,
  "Hookshot isn't in this channel.": _coreHookshotNotInChannel,
  "A webhook's name needs at least 3 characters.": _coreWebhookNameTooShort,
  "A webhook's name can be at most 64 characters.": _coreWebhookNameTooLong,
  "A feed's address starts with https://.": _coreFeedNeedsHttps,
  "Only invited people can join this channel, so it can't be followed.": _coreOnlyInvitedPeopleCanJoinThis,
  'A schedule\'s time is hours and minutes, 09:30.': _coreASchedulesTimeIsHoursAnd,
  'Write what each workflow posts.': _coreWriteWhatEachWorkflowPosts,
  'Pick a channel for each workflow to post in.': _corePickAChannelForEachWorkflow,
  'A server can have 50 workflows at most.': _coreAServerCanHave50Workflows,
  'That message hasn\'t been sent yet.': _coreThatMessageHasntBeenSentYet,
  'That isn\'t one of its prompts any more.': _coreThatIsntOneOfItsPrompts,
  'That\'s for someone else to answer.': _coreThatsForSomeoneElseToAnswer,
  'That message has nothing to answer.': _coreThatMessageHasNothingToAnswer,
  'That isn\'t how this prompt is answered.': _coreThatIsntHowThisPromptIs,
  'Pick from the menu\'s options.': _corePickFromTheMenusOptions,
  'That isn\'t what the bot asked for.': _coreThatIsntWhatTheBotAsked,
  'A pattern can be 500 characters at most.': _coreAPatternCanBe500Characters,
  'A poll needs a question.': _coreAPollNeedsAQuestion,
  'Linking devices needs an account signed in through its server\'s page.': _coreLinkingDevicesNeedsAnAccountSigned,
  'Only friends can join each other\'s games': _coreOnlyFriendsCanJoinEachOthers,
  'Only messages can be forwarded.': _coreOnlyMessagesCanBeForwarded,
  'Paste the token from your ListenBrainz settings': _corePasteTheTokenFromYourListenbrainz,
  'Pick a time still to come for it to end.': _corePickATimeStillToCome,
  'Pick anyone, nobody, or the people and servers allowed.': _corePickAnyoneNobodyOrThePeople,
  'Start connecting Last.fm again': _coreStartConnectingLastFmAgain,
  'That isn\'t a Miscord export.': _coreThatIsntAMiscordExport,
  'That message has already been sent or cancelled.': _coreThatMessageHasAlreadyBeenSent,
  'That message is being sent now.': _coreThatMessageIsBeingSentNow,
  'That message is empty.': _coreThatMessageIsEmpty,
  'That passphrase doesn\'t open this export.': _coreThatPassphraseDoesntOpenThisExport,
  'That poll hasn\'t been sent yet.': _coreThatPollHasntBeenSentYet,
  'That poll\'s counter isn\'t a safe address.': _coreThatPollsCounterIsntASafe,
  'That token isn\'t one the server knows': _coreThatTokenIsntOneTheServer,
  'Their Miscord didn\'t answer': _coreTheirMiscordDidntAnswer,
  'They can\'t be joined right now': _coreTheyCantBeJoinedRightNow,
  'They have no identity to acknowledge.': _coreTheyHaveNoIdentityToAcknowledge,
  'This message can\'t be read on this device, so it can only be sent now or cancelled.': _coreThisMessageCantBeReadOn,
  'This server has no rules to agree to.': _coreThisServerHasNoRulesTo,
  'Too short: hold to record.': _coreTooShortHoldToRecord,
  'Write the rules newcomers agree to.': _coreWriteTheRulesNewcomersAgreeTo,
  'Your server can\'t bring Discord servers over.': _coreYourServerCantBringDiscordServers,
  'Your server can\'t count anonymous votes.': _coreYourServerCantCountAnonymousVotes,
  'Your server can\'t make call links.': _coreYourServerCantMakeCallLinks,
  'Your server doesn\'t make calendar feeds.': _coreYourServerDoesntMakeCalendarFeeds,
  'a role needs a name': _coreARoleNeedsAName,
  'a server can\'t be muted for everyone': _coreAServerCantBeMutedFor,
  'a tag has two #rrggbb colours, or none': _coreATagHasTwoRrggbbColours,
  'an address is up to 64 letters, digits, dots, dashes and underscores': _coreAnAddressIsUpTo64,
  'an event needs a name': _coreAnEventNeedsAName,
  'couldn\'t encrypt': _coreCouldntEncrypt,
  'it has to end after it starts': _itHasToEndAfterIt,
  'it wasn\'t upgraded': _coreItWasntUpgraded,
  'it\'s already yours': _coreItsAlreadyYours,
  'nobody asked to come in': _coreNobodyAskedToComeIn,
  'none of their devices could be reached': _coreNoneOfTheirDevicesCouldBe,
  'only the server\'s owners can delete it': _coreOnlyTheServersOwnersCanDelete,
  'only the server\'s owners can hand it on': _coreOnlyTheServersOwnersCanHand,
  'settings are a JSON object': _coreSettingsAreAJsonObject,
  'that event doesn\'t repeat': _coreThatEventDoesntRepeat,
  'that event is gone': _coreThatEventIsGone,
  'that isn\'t a room\'s link': _coreThatIsntARoomsLink,
  'that level': _coreThatLevel,
  'that room keeps its packs to the people in it: join it to see them': _coreThatRoomKeepsItsPacksTo,
  'that server has no tag': _coreThatServerHasNoTag,
  'that server isn\'t in the list': _coreThatServerIsntInTheList,
  'that\'s this account': _coreThatsThisAccount,
  'their device is gone': _coreTheirDeviceIsGone,
  'you can\'t block yourself': _coreYouCantBlockYourself,
  'you can\'t time out someone you don\'t outrank': _coreYouCantTimeOutSomeoneYou,
  'you can\'t upgrade it': _coreYouCantUpgradeIt,
  'you may not invite anyone into it': _coreYouMayNotInviteAnyoneInto,
  'you\'re always with yourself': _coreYoureAlwaysWithYourself,
  "Two bots have that command: add @ and which, as /name@bot.": _coreBotTwoHaveIt,
  "That bot's commands aren't right.": _coreBotCommandsWrong,
  "That command needs more.": _coreCommandNeedsMore,
  "That's more than the command takes.": _coreCommandTakesLess,
  "That isn't a whole number.": _coreNotAWholeNumber,
  "Say yes or no.": _coreSayYesOrNo,
  "That isn't one of the choices.": _coreNotAChoice,
  "That isn't a user ID, like @name:server.": _coreNotAUserId,
  "That isn't a room ID or a link to one.": _coreNotARoomId,
  "That isn't a room address, like #name:server.": _coreNotARoomAddress,
  "That isn't a message ID or a link to one.": _coreNotAMessageId,
  "That isn't a server name.": _coreNotAServerName,
  "That isn't a link to a message.": _coreNotAMessageLink,
  "Your server can't make invite links.": _coreInvitesUnavailable,
  "You're not in that server.": _coreInvitesNotInServer,
  "That isn't an invite link.": _coreNotAnInviteLink,
  "That role has no room to be picked by.": _coreRoleHasNoRoom,
  "You can't pick that role.": _coreCantPickThatRole,
};

String _coreAPatternCanBe500Characters(L l) => l.coreAPatternCanBe500Characters;
String _coreAPollNeedsAQuestion(L l) => l.coreAPollNeedsAQuestion;
String _coreARoleNeedsAName(L l) => l.coreARoleNeedsAName;
String _coreAServerCantBeMutedFor(L l) => l.coreAServerCantBeMutedFor;
String _coreATagHasTwoRrggbbColours(L l) => l.coreATagHasTwoRrggbbColours;
String _coreAnAddressIsUpTo64(L l) => l.coreAnAddressIsUpTo64;
String _coreAnEventNeedsAName(L l) => l.coreAnEventNeedsAName;
String _coreCouldntEncrypt(L l) => l.coreCouldntEncrypt;
String _coreItWasntUpgraded(L l) => l.coreItWasntUpgraded;
String _coreItsAlreadyYours(L l) => l.coreItsAlreadyYours;
String _coreLinkingDevicesNeedsAnAccountSigned(L l) => l.coreLinkingDevicesNeedsAnAccountSigned;
String _coreNobodyAskedToComeIn(L l) => l.coreNobodyAskedToComeIn;
String _coreNoneOfTheirDevicesCouldBe(L l) => l.coreNoneOfTheirDevicesCouldBe;
String _coreOnlyFriendsCanJoinEachOthers(L l) => l.coreOnlyFriendsCanJoinEachOthers;
String _coreOnlyMessagesCanBeForwarded(L l) => l.coreOnlyMessagesCanBeForwarded;
String _coreOnlyTheServersOwnersCanDelete(L l) => l.coreOnlyTheServersOwnersCanDelete;
String _coreOnlyTheServersOwnersCanHand(L l) => l.coreOnlyTheServersOwnersCanHand;
String _corePasteTheTokenFromYourListenbrainz(L l) => l.corePasteTheTokenFromYourListenbrainz;
String _corePickATimeStillToCome(L l) => l.corePickATimeStillToCome;
String _corePickAnyoneNobodyOrThePeople(L l) => l.corePickAnyoneNobodyOrThePeople;
String _coreSettingsAreAJsonObject(L l) => l.coreSettingsAreAJsonObject;
String _coreStartConnectingLastFmAgain(L l) => l.coreStartConnectingLastFmAgain;
String _coreThatEventDoesntRepeat(L l) => l.coreThatEventDoesntRepeat;
String _coreThatEventIsGone(L l) => l.coreThatEventIsGone;
String _coreThatIsntAMiscordExport(L l) => l.coreThatIsntAMiscordExport;
String _coreThatIsntARoomsLink(L l) => l.coreThatIsntARoomsLink;
String _coreThatLevel(L l) => l.coreThatLevel;
String _coreThatMessageHasAlreadyBeenSent(L l) => l.coreThatMessageHasAlreadyBeenSent;
String _coreThatMessageIsBeingSentNow(L l) => l.coreThatMessageIsBeingSentNow;
String _coreThatMessageIsEmpty(L l) => l.coreThatMessageIsEmpty;
String _coreThatPassphraseDoesntOpenThisExport(L l) => l.coreThatPassphraseDoesntOpenThisExport;
String _coreThatPollHasntBeenSentYet(L l) => l.coreThatPollHasntBeenSentYet;
String _coreThatPollsCounterIsntASafe(L l) => l.coreThatPollsCounterIsntASafe;
String _coreThatRoomKeepsItsPacksTo(L l) => l.coreThatRoomKeepsItsPacksTo;
String _coreThatServerHasNoTag(L l) => l.coreThatServerHasNoTag;
String _coreThatServerIsntInTheList(L l) => l.coreThatServerIsntInTheList;
String _coreThatTokenIsntOneTheServer(L l) => l.coreThatTokenIsntOneTheServer;
String _coreThatsThisAccount(L l) => l.coreThatsThisAccount;
String _coreTheirDeviceIsGone(L l) => l.coreTheirDeviceIsGone;
String _coreTheirMiscordDidntAnswer(L l) => l.coreTheirMiscordDidntAnswer;
String _coreTheyCantBeJoinedRightNow(L l) => l.coreTheyCantBeJoinedRightNow;
String _coreTheyHaveNoIdentityToAcknowledge(L l) => l.coreTheyHaveNoIdentityToAcknowledge;
String _coreThisMessageCantBeReadOn(L l) => l.coreThisMessageCantBeReadOn;
String _coreThisServerHasNoRulesTo(L l) => l.coreThisServerHasNoRulesTo;
String _coreTooShortHoldToRecord(L l) => l.coreTooShortHoldToRecord;
String _coreWriteTheRulesNewcomersAgreeTo(L l) => l.coreWriteTheRulesNewcomersAgreeTo;
String _coreYouCantBlockYourself(L l) => l.coreYouCantBlockYourself;
String _coreYouCantTimeOutSomeoneYou(L l) => l.coreYouCantTimeOutSomeoneYou;
String _coreYouCantUpgradeIt(L l) => l.coreYouCantUpgradeIt;
String _coreYouMayNotInviteAnyoneInto(L l) => l.coreYouMayNotInviteAnyoneInto;
String _coreYourServerCantBringDiscordServers(L l) => l.coreYourServerCantBringDiscordServers;
String _coreYourServerCantCountAnonymousVotes(L l) => l.coreYourServerCantCountAnonymousVotes;
String _coreYourServerCantMakeCallLinks(L l) => l.coreYourServerCantMakeCallLinks;
String _coreYourServerDoesntMakeCalendarFeeds(L l) => l.coreYourServerDoesntMakeCalendarFeeds;
String _coreYoureAlwaysWithYourself(L l) => l.coreYoureAlwaysWithYourself;
String _itHasToEndAfterIt(L l) => l.itHasToEndAfterIt;
String _coreThatIsntWhatTheBotAsked(L l) => l.coreThatIsntWhatTheBotAsked;
String _corePickFromTheMenusOptions(L l) => l.corePickFromTheMenusOptions;
String _coreThatIsntHowThisPromptIs(L l) => l.coreThatIsntHowThisPromptIs;
String _coreThatMessageHasNothingToAnswer(L l) => l.coreThatMessageHasNothingToAnswer;
String _coreThatsForSomeoneElseToAnswer(L l) => l.coreThatsForSomeoneElseToAnswer;
String _coreThatIsntOneOfItsPrompts(L l) => l.coreThatIsntOneOfItsPrompts;
String _coreThatMessageHasntBeenSentYet(L l) => l.coreThatMessageHasntBeenSentYet;
String _coreAServerCanHave50Workflows(L l) => l.coreAServerCanHave50Workflows;
String _corePickAChannelForEachWorkflow(L l) => l.corePickAChannelForEachWorkflow;
String _coreWriteWhatEachWorkflowPosts(L l) => l.coreWriteWhatEachWorkflowPosts;
String _coreASchedulesTimeIsHoursAnd(L l) => l.coreASchedulesTimeIsHoursAnd;
String _corePickAChannelForEachForm(L l) => l.corePickAChannelForEachForm;
String _coreAFormNeedsAFieldTo(L l) => l.coreAFormNeedsAFieldTo;
String _coreAFormCanHave5Fields(L l) => l.coreAFormCanHave5Fields;
String _coreThatPictureIsTooBigFor(L l) => l.thatPictureIsTooBigFor;
String _coreThatIsntACalendarLink(L l) => l.coreThatIsntACalendarLink;
String _coreYouCantSetThisChannelsStatus(L l) => l.coreYouCantSetThisChannelsStatus;
String _coreYoureNotInTheCallYet(L l) => l.coreYoureNotInTheCallYet;
String _corePickAnEmoji(L l) => l.corePickAnEmoji;
String _coreThatIsntASoundMiscordCanRead(L l) => l.coreThatIsntASoundMiscordCanRead;
String _coreThatSoundFileIsTooBig(L l) => l.coreThatSoundFileIsTooBig;
String _coreGiveTheSoundAName(L l) => l.coreGiveTheSoundAName;
String _coreYouCanHave30SoundsAtMost(L l) => l.coreYouCanHave30SoundsAtMost;
String _coreThatCalendarIsTooBig(L l) => l.coreThatCalendarIsTooBig;
String _coreYourServerDoesntBridgeThatApp(L l) => l.coreYourServerDoesntBridgeThatApp;
String _coreYourServersBridgeHasNoWebAddress(L l) => l.coreYourServersBridgeHasNoWebAddress;
String _coreThatIsntALink(L l) => l.coreThatIsntALink;
String _coreOnlyHttpLinksCanBeWatched(L l) => l.coreOnlyHttpLinksCanBeWatched;
String _coreThatPeerTubeAnswerWasntAVideo(L l) => l.coreThatPeerTubeAnswerWasntAVideo;
String _coreThatPeerTubeVideoHasNoFile(L l) => l.coreThatPeerTubeVideoHasNoFile;
String _coreATagNeedsAName(L l) => l.coreATagNeedsAName;
String _coreAPostNeedsATitle(L l) => l.coreAPostNeedsATitle;
String _coreThisChannelIsntAForum(L l) => l.coreThisChannelIsntAForum;
String _coreAChecklistNeedsATitle(L l) => l.coreAChecklistNeedsATitle;
String _coreAChecklistNeedsAnItem(L l) => l.coreAChecklistNeedsAnItem;
String _coreThatMessageIsntAChecklist(L l) => l.coreThatMessageIsntAChecklist;
String _coreNotADeviceCode(L l) => l.coreNotADeviceCode;
String _coreNotASignInCode(L l) => l.coreNotASignInCode;
String _coreNoQrSignIn(L l) => l.coreNoQrSignIn;
String _coreNotAPlace(L l) => l.coreNotAPlace;
String _coreOnlyWhoSentThisChecklistCanTickIt(L l) => l.coreOnlyWhoSentThisChecklistCanTickIt;
String _coreOnlySenderAddsToChecklist(L l) => l.coreOnlySenderAddsToChecklist;
String _coreSayWhichGame(L l) => l.coreSayWhichGame;
String _coreThatTimeIsntOne(L l) => l.coreThatTimeIsntOne;
String _coreThatMessageIsntLookingForAGroup(L l) => l.coreThatMessageIsntLookingForAGroup;
String _coreYouPostedThisGroupSoYoureInIt(L l) => l.coreYouPostedThisGroupSoYoureInIt;
String _coreThisGroupIsOver(L l) => l.coreThisGroupIsOver;
String _corePickTwitchOrYoutube(L l) => l.corePickTwitchOrYoutube;
String _coreTranscriptModelMissing(L l) => l.coreTranscriptModelMissing;
String _coreLiveChannel(L l) => l.coreLiveChannel;
String _coreNoWorkflowsBotForKeys(L l) => l.coreNoWorkflowsBotForKeys;
String _coreWorkflowsBotUnsafe(L l) => l.coreWorkflowsBotUnsafe;
String _coreOnlyAdminsGiveKeys(L l) => l.coreOnlyAdminsGiveKeys;
String _coreNotATimer(L l) => l.coreNotATimer;
String _coreNotALinkableKind(L l) => l.coreNotALinkableKind;
String _coreAPageNeedsATitle(L l) => l.coreAPageNeedsATitle;
String _coreThatPageIsTooLong(L l) => l.coreThatPageIsTooLong;
String _coreYouCantEditThisChannelsPages(L l) => l.coreYouCantEditThisChannelsPages;
String _corePickAChannelToFollow(L l) => l.corePickAChannelToFollow;
String _coreThisChannelIsEncryptedSoIt(L l) => l.coreThisChannelIsEncryptedSoIt;
String _coreYourHomeserverHasNoWorkflowsBot(L l) => l.coreYourHomeserverHasNoWorkflowsBot;
String _coreGameServerPickGame(L l) => l.coreGameServerPickGame;
String _coreGameServerAddress(L l) => l.coreGameServerAddress;
String _coreNoHookshot(L l) => l.coreNoHookshot;
String _coreHookshotDidntJoin(L l) => l.coreHookshotDidntJoin;
String _coreHookshotNotInChannel(L l) => l.coreHookshotNotInChannel;
String _coreWebhookNameTooShort(L l) => l.coreWebhookNameTooShort;
String _coreWebhookNameTooLong(L l) => l.coreWebhookNameTooLong;
String _coreFeedNeedsHttps(L l) => l.coreFeedNeedsHttps;
String _coreOnlyInvitedPeopleCanJoinThis(L l) => l.coreOnlyInvitedPeopleCanJoinThis;
String _coreBotTwoHaveIt(L l) => l.coreBotTwoHaveIt;
String _coreBotCommandsWrong(L l) => l.coreBotCommandsWrong;
String _coreCommandNeedsMore(L l) => l.coreCommandNeedsMore;
String _coreCommandTakesLess(L l) => l.coreCommandTakesLess;
String _coreNotAWholeNumber(L l) => l.coreNotAWholeNumber;
String _coreSayYesOrNo(L l) => l.coreSayYesOrNo;
String _coreNotAChoice(L l) => l.coreNotAChoice;
String _coreNotAUserId(L l) => l.coreNotAUserId;
String _coreNotARoomId(L l) => l.coreNotARoomId;
String _coreNotARoomAddress(L l) => l.coreNotARoomAddress;
String _coreNotAMessageId(L l) => l.coreNotAMessageId;
String _coreNotAServerName(L l) => l.coreNotAServerName;
String _coreNotAMessageLink(L l) => l.coreNotAMessageLink;
String _coreJellyfinNotAnAddress(L l) => l.coreJellyfinNotAnAddress;
String _coreClipNothingYet(L l) => l.coreClipNothingYet;
String _coreClipNotKept(L l) => l.coreClipNotKept;
String _coreJellyfinAddressScheme(L l) => l.coreJellyfinAddressScheme;
String _coreJellyfinNotAServer(L l) => l.coreJellyfinNotAServer;
String _coreJellyfinDidntSignIn(L l) => l.coreJellyfinDidntSignIn;
String _coreJellyfinNotSignedIn(L l) => l.coreJellyfinNotSignedIn;
String _coreJellyfinAddressBroken(L l) => l.coreJellyfinAddressBroken;
String _coreInvitesUnavailable(L l) => l.coreInvitesUnavailable;
String _coreInvitesNotInServer(L l) => l.coreInvitesNotInServer;
String _coreNotAnInviteLink(L l) => l.coreNotAnInviteLink;
String _coreRoleHasNoRoom(L l) => l.coreRoleHasNoRoom;
String _coreCantPickThatRole(L l) => l.coreCantPickThatRole;
String _coreSendUnverified(L l) => l.coreSendUnverified;
String _coreSendNoCrossSigning(L l) => l.coreSendNoCrossSigning;
String _coreSendVerifiedChanged(L l) => l.coreSendVerifiedChanged;

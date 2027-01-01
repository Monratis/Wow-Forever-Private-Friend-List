# Changelog

## 1.3.1.36

- Privacy: `Q`, `Y` and `I` messages no longer include the account ID, and `R` only answers listed characters.
- Updated documentation links to Monra - Libraries on CurseForge.

## 1.3.1.35

- Controller: the on-screen keyboard fills the text fields (with Monra Libraries).

## 1.3.1.34

- No more Lua error after two entries of one person are merged; the note of the merged entry is kept.
- The window's place is saved right in EllesmereUI Unlock Mode at other scales.
- Controller: B closes the "Friends..." list first, and the D-pad stays in it.
- Our own close cross on every window, in every theme.
- A very long quest log no longer makes a message over 255 bytes.
- Button and controller texts are translated.

## 1.3.1.33

- A window first opened in a fight no longer takes the whole keyboard; during a fight Esc goes to the game.

## 1.3.1.32

- Friend invites are shown in a window of our own, which avoids blocked actions (needs the newest Monra - Libraries).

## 1.3.1.31

- Saved error reports keep the whole stack.

## 1.3.1.30

- Fixed a Lua error on whispers whose sender the game hides ("attempt to compare a secret string value").

## 1.3.1.29

- All settings are in Monra Addons (Esc menu) only: the window's Settings tab, /pfl options and a right-click on the minimap button open them there.
- Fixed a Lua error on a right-click on the minimap button.
- With Monra UI's social windows the private list has its own "Private" tab there.

## 1.3.1.28

- Version bump for a local install, no changes in the addon.

## 1.3.1.27

- With Monra UI's new look for the social windows the list takes the same colours, sits against the friends window and is as tall as it. A theme picked for this addon still wins.

## 1.3.1.26

- With Monra - Libraries 1.4.1.11, the window and the notifications are moved in the Monra edit mode (also while the game's Edit Mode is open).
- New "Window theme" option: the windows can wear one of the Monra themes (Monra - Libraries 1.4.1.10). Off by default.

## 1.3.1.25

- In Monra Addons: "Reset this page" works, every setting has a description, the pop-up box locks again when the window closes.

## 1.3.1.24

- Ctrl + mouse wheel no longer resizes the window: the size is set in the settings.
- The window and pop-ups follow the shared Monra window size (Monra - Libraries 1.4.1.3); the window never grows past the screen.

## 1.3.1.23

- Fixed: with EllesmereUI's skin some window textures could disappear.

## 1.3.1.22

- Controller: the friend list, a person's menu and the settings can be used with the D-pad, A and X, not just
  switched, scrolled and closed (needs Monra - Libraries 1.3.0).
- Controller: the on-screen messages, and the window docked beside the friends list, take the pad after `/mlib pad`
  or the "use Monra panels and pop-ups" key binding.

## 1.3.1.21

- Controller support (new): switch tabs, scroll and close the window with a gamepad.

## 1.3.1.20

- Monra - Libraries is now a required dependency (install it from CurseForge); the Esc > Options entry is the shared "Monra Addons" hub.

## 1.3.1.19

- Chat notices are clickable: quests ("is also on", "Helping ... with") are quest links with their level in the
  difficulty color (with Quest Tracker Pro a click opens its quest window), and friend and character names open a
  whisper.

## 1.3.1.18

- Smoother, quieter communication: messages are paced to the game's addon message limit (a burst, then about one a
  second), so none is refused and retried any more; answers still go first.
- Half the background traffic: the once-a-minute "still there?" skips friends who spoke to us in the last
  50 seconds, and every character uses a slightly different interval, so two friends no longer both ask and both
  answer every minute. A friend whose game crashed (no goodbye) is now noticed within about two minutes.
- Goodbyes at logout stay within the game's limit too.

## 1.3.1.17

- Fix: friends no longer show "in game, not answering" for no reason. Answers to a "are you there?" now jump ahead
  of everything else waiting to be sent, so a friend busy checking a long list (right after login, many alts) still
  answers in time.
- A friend already seen online is called "not answering" only after 5 minutes without a word (a boss fight blocks
  addon messages), not after two missed checks; a chat lockdown on our own side no longer counts as their silence.

## 1.3.1.16

- Whispers follow a friend who switched characters: a whisper to their old character (the open whisper box, /r,
  the reply key, /w) goes to the character they play now, with one line in chat saying so.
- After you switch characters, /r and the reply key still answer the friend you were talking to (friends from the
  list whispered in the last 30 minutes).

## 1.3.1.15

- Fix (privacy): turning "share my quests" off now clears our quest list at friends right away; before, they kept
  seeing the last list they had been sent. Switching any sharing option now also sends the quest list.
- Notifications: a burst of news (everyone already online answering right after login) plays the sound once instead
  of once per friend; every notice still shows as a pop-up and in chat.
- Fix: PLAYER_FLAGS_CHANGED no longer compares a hidden (secret) unit value.

## 1.3.1.14

- Performance: the Battle.net friend list is read once for a burst of messages instead of once per message (the
  "from friends" picker re-read the whole list for every "has addon" answer, and so did every message from a
  stranger); the picker redraws once per frame.
- Performance: our quest log is read again only when a quest is taken, dropped or turned in (or after a few
  seconds), not for every friend's quest list and every row tooltip.
- Performance: class names from Battle.net are turned into class tokens with a lookup table; list rows are only
  re-anchored when their position changes.

## 1.3.1.13

- Performance: the list window and minimap text are redrawn once per frame instead of once per friend's message
  (a heartbeat or login check no longer rebuilds and re-sorts the whole list for every answer).
- Performance: faster name lower-casing (plain ASCII fast path and a small cache), sorting without work inside the
  comparison, no repeated name keys in the send queue, class colors cached.
- Performance: name suggestions no longer read the whole guild roster and Battle.net list on every typed letter.

## 1.3.1.12

- Release fix: 1.3.1.9 - 1.3.1.11 did not reach CurseForge because of a failed build check. This version
  contains all their changes (secret value fixes, shared quests).

## 1.3.1.11

- Fix: Lua error "attempt to compare local 'v' (a secret string value)" when a whisper arrives from a sender
  whose name the game hides. The secret check now comes before any comparison, here and in the name, realm and
  quest title helpers.

## 1.3.1.10

- Shared quests: friends now exchange the quests in their logs. The tooltip lists the quests you are both on and
  the quests your friend is on that you have already finished ("You can help with").
- New notification when a friend takes a quest you are on too (setting "Shared quests", once per quest and session).
- New "Help with quest" button in the right-click menu: invites the friend to your group, names the quest in chat
  and opens its details in Quest Tracker Pro when that addon is installed.
- New privacy option "Active quests" (on by default) to stop sharing your quest log.
- Quest names come from the game, or from Questie's database when the game does not know the quest.

## 1.3.1.9

- Fix: Lua error "attempt to perform boolean test on a secret boolean value" when sharing our state (AFK / DND / dead
  flags, group, instance, level, item level, professions, guild). Secret values from the client are now treated as
  unknown instead of crashing, so state and details keep being exchanged and updated.
- The same protection for the chat lockdown check, the name suggestions (group, guild) and raid attunements.

## 1.3.1.8

- Invite button ("+") on the row of every online friend, like on a Blizzard friend card. Clicking it invites that
  friend's online character to your group.

## 1.3.1.7

- Right-click menu: new "Invite to group" button invites the friend's online character to your party.

## 1.3.1.6

- Docked window (opened with O): now sizes only to fit the visible friends (and Settings tab), up to the Blizzard
  friend list's height instead of stretching with empty space; 1 friend takes 1 row.
- Network & presence fixes:
  - Heartbeat no longer marks a friend offline during their `/reload` grace period, and no longer pings characters in
    the `leaving` state.
  - Switching to an alt after a crash/disconnect now marks the previous character offline so the friend does not stay
    stuck online on the old character.
  - Re-queues messages when `SendAddonMessage` returns `AddOnMessageLockdown`, and avoids false silent marks while in
    chat lockdown.
  - Urgent state broadcasts (AFK, DND, level, death) no longer wait behind a pending 10s subzone delay, and login
    checks no longer swallow pending detail broadcasts.
  - Strangers cannot trigger update notices via spoofed `S`, `Y`, or `I` messages; `Y` probe replies are validated.
- UI & stability fixes:
  - Pooled toast frames cancel any active `UIFrameFadeOut` before reuse.
  - My note and display nick boxes save when losing focus (not only on Enter), and `/pfl note` updates an open window.
  - Picker flips left when near the right screen edge and hides when the main window closes; right-click menu clears
    focus cleanly and closes when scrolling.
  - Secret fields in Battle.net game accounts or child frames in Blizzard's window no longer break scans or overhang
    detection.

## 1.3.1.5

- Item level in every row, next to the character: the average equipped item level of your friend's character.
- Raid attunements: small icons at the end of a row for Molten Core, Onyxia's Lair, Blackwing Lair and Naxxramas,
  and a "Raid attunements" line in the tooltip. Each client checks its own finished attunement quests and sends the
  result again right after a quest is turned in. Shared with the item level and professions (Settings: "Gear,
  professions, raids"); friends see the icons once they run this version too.
- Update notice: when a friend runs a newer version, a line in chat says so and where to get it (CurseForge or
  GitHub). The newer version is remembered, so every login reminds you until you update, even with nobody online.

## 1.3.1.4

- List rows: a bigger class icon, the level always on the left under the status dot, and only the class next to the
  character name (the race is in the tooltip). When the character has the person's name, the name is not repeated.
- The tooltip is colored: status, level, XP, class, guild, item level, professions, zone, instance and group each
  have their own color, so it reads at a glance.
- The XP in the tooltip says what it is: how much of the current level is done ("41% XP"), not "to next".
- The "List" and "Settings" tabs look like buttons: the selected one is tinted with the accent color, hovering lights
  a tab up.
- Notifications pop up higher on the screen (they can still be moved anywhere in Edit Mode / your UI's mover).

## 1.3.1.3

- New icon: two friends joined by a locked infinity sign, on the minimap button, in the window, the pop-ups and
  the addon list.

## 1.3.1.2

- Now also on CurseForge: install and update it with the CurseForge app (or WowUp) instead of downloading each
  version from GitHub.

## 1.3.1.1

- Every person has a bar of their own, in the list and in "Friends...": a dark background with a strip in their
  class color. "Friends..." shows status, class icon, the name in class color, level, Battle.net name and zone.
- By default only logging in, logging off and switching characters are announced (AFK, level, zone and note notices
  can be switched on in Settings).
- The name box says it: any character can be added by name, also offline (they get the invitation once they log
  in).

- Name suggestions in the add box: typing shows matching characters, an empty box shows everyone the addon knows -
  Battle.net friends playing this game, the character friend list (offline ones too), the guild, the group and people
  you whispered recently. Arrows + Enter, Tab or a click picks one.
- A Battle.net name ("Kasia") finds that friend's character; a typed name is never replaced by a guess.
- The Blizzard friends picker also lists offline character friends and leaves out friends playing another WoW game.
- An invitation to someone who was offline goes out again (at most every 30 minutes) until they answer.
- Fixed: the O key did nothing on WoW Forever - it opens the new Social UI friends window, which is now watched too
  (as well as the classic one). `/pfl test` shows which friend list is watched.
- WoW Forever names done right (regional unique names): a character is its first name plus surname, joined with the
  game's separator ("Braxigar-Stonehoof"), with no realm. Whispers and addon messages use that full name, the window
  shows "Braxigar Stonehoof", your own name comes from UnitNameUnmodified. Before, names were squeezed together and
  whispers never arrived.
- Battle.net on WoW Forever: a secret number of game accounts or a secret info table no longer empties the list;
  Forever friends (project 18) are listed with their full name.
- WoW Forever: Esc closes the window with a handler of its own instead of UISpecialFrames, and the key binding labels
  are written only after the world has loaded. Both could taint Forever's protected Group Finder.
- Errors of the addon are kept in its saved variables and shown once in chat; client facts are saved at login.
- Fixed: the addon did nothing at all after the previous update - WoW runs Lua 5.1, whose xpcall passes no arguments.
- Fixed: lower-casing names failed in WoW since 1.0 (a pattern with a zero byte, which Lua 5.1 cannot read), so
  adding people and recognising friends could not work in the game. The test tools now behave like Lua 5.1 there
  and check for syntax only newer Lua knows.
- Fixed: Battle.net friends on WoW Forever (project 18) were taken for another game, because the client itself runs on
  the retail engine; retail players still stay out.
- Glued window stands clear of Blizzard's buttons that stick out of its window (the Social UI side tabs).
- Fixed: "Friends..." showed nobody on WoW Forever. Battle.net reports realms there by an internal name, and a single
  unreadable entry stopped the whole list; every friend is now read on its own and characters on your realm are
  found by realm id. `/pfl test` shows what the Battle.net scan found.
- Layout: no more anchors that disagree (texts and boxes could be stretched in game), pop-ups as wide as their text,
  the "Friends..." list below its description, the right-click menu beside the window, menus kept on screen,
  shorter option labels where they did not fit.
- Glued to Blizzard's friend list: same height and top edge (the list scrolls inside), flips to the left side when
  there is no room on the right, and cannot be dragged away while glued.

## 1.3.0

- Opens together with Blizzard's friend list (the O key, the micro menu or a friends skin like EllesmereUI's) and
  sits right next to it; closing the Blizzard list closes it too. Both can be switched off in Settings > Window.
- A key binding of its own: Esc > Options > Keybindings > AddOns > Private Friends List.
- English is the default language now (an earlier default Polish switches to English; a language picked in the
  settings stays).

## 1.2.0

- New name: Private Friends List (folder `PrivateFriendsList`, commands `/pfl` and `/privatefriends`). Remove the old
  `IsKaelenOnline` folder; the list has to be set up again (new saved variables) and everyone needs this version.
- Version check: when a friend runs a newer version you get one line in chat; the tooltip shows each friend's version.
- Welcome line on the first login.
- Ctrl + mouse wheel over the window changes its size; drag the corner grip to change its width.
- EllesmereUI accent color changes repaint the window right away.
- Languages: Polish, English, German, French, Spanish, Russian, or the game's language.
- Esc > Options > AddOns now holds all settings (the same as the window's Settings tab).
- `/pfl demo` shows a sample list, `/pfl test` checks that everything works.

## 1.1.0

- More about every friend: class (icon and name), race, level with XP to the next one, zone and subzone, dungeon /
  raid / battleground, group size, guild, item level, professions, dead or alive. Offline friends show their last
  character, level and zone.
- Settings tab in the window: how to notify (on screen, sound, chat, pop-up time), what to notify about (log in/off,
  AFK/DND, character switch, level, zone, note), the window (offline people, second line, size, lock), minimap icon,
  language, and what friends get about you (zone, group, guild, item level and professions).
- Right-click a person: own name for them, mute them, whisper, remove.
- Matches the look of EllesmereUI, ElvUI, TukUI or the Blizzard UI.
- The window and the pop-ups can be moved in Edit Mode, EllesmereUI Unlock Mode, ElvUI / TukUI /moveui and SpartanUI,
  or by dragging.

## 1.0.0

- First version: private friend list with online / AFK / DND / offline, character, level, zone and note.
- Works on its own, without the Blizzard friend list (addon messages between characters).
- Notifications on screen, in chat and with a sound.
- Minimap button with a tooltip of who is online.
- Pick friends from the Blizzard friend list (ticks who has the addon) and invitations.
- Alts are recognised automatically.
- Polish and English.

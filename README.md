# Private Friends List

A private friend list for **WoW Forever** (Midnight engine, Interface `16001`) that does not rely on the Blizzard
friend list.

Everyone on the list needs the addon.

## Install

**Needs [Monra - Libraries](https://www.curseforge.com/wow/addons/monra-libraries)** installed and enabled.

1. Download `PrivateFriendsList-v<version>-forever.zip` from
   [Releases](https://github.com/Monratis/Wow-Forever-Private-Friend-List/releases/latest)
   (under **Assets**; not the "Source code" zip).
2. Close the game (or at least log out to the character screen).
3. Extract the zip into the **AddOns** folder of WoW Forever:

   ```
   <your WoW folder>\_forever_\Interface\AddOns\
   ```

   for example `C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns\`.
   The zip already contains the `PrivateFriendsList` folder, so extract it **directly into `AddOns`**.
   You should end up with:

   ```
   _forever_\Interface\AddOns\PrivateFriendsList\PrivateFriendsList.toc
   _forever_\Interface\AddOns\PrivateFriendsList\src\...
   ```

4. Start the game. On the character screen click **AddOns** and make sure **Private Friends List** is enabled.
5. In game type `/pfl` (or `/pfl demo` to see a sample list first). Everyone on your list needs the addon too.

**It does not show up?**

- The folder is nested twice (`AddOns\PrivateFriendsList\PrivateFriendsList\...`): move the inner folder up so the
  `.toc` file sits directly in `AddOns\PrivateFriendsList\`.
- It went into the wrong game folder: WoW Forever uses `_forever_`, not `_retail_` or `_classic_`.
- The folder name must be exactly `PrivateFriendsList` (no `-v1.2.0` or `-main` added by the download).
- "Out of date" on the AddOns screen: tick **Load out of date AddOns** at the top of that screen.

**Updating:** delete the old `AddOns\PrivateFriendsList` folder, then extract the new zip the same way. Your list and
settings are kept (they live in the `WTF` folder, not in the addon folder).

## What it shows

- Who is online, AFK or Do Not Disturb, on which character: class, race, level (and XP), zone and subzone,
  dungeon / raid, group, guild, item level, professions, and an optional short note ("only for a moment").
- When someone was last seen and on which character.
- Notifications when someone logs in, logs off, goes AFK / DND, comes back, switches characters or levels up
  (on screen, in chat only for you, with a sound; zone changes optional).
- A minimap button (also in the minimap addon menu): `online/total`, a tooltip with who is where; grey when nobody
  is online. Left-click opens the list, right-click the settings (in Monra Addons, Esc menu - the only place with them).

## Opening it

- **O** (Blizzard's friend list): the list opens right next to it and closes with it.
- The minimap button, `/pfl`, or a key of its own: Esc > Options > Keybindings > AddOns > Private Friends List.

## Settings and look

All settings are in Monra Addons (Esc menu). The window's **Settings** tab, `/pfl options` and a right-click on the
minimap button open them: notifications and what triggers them, the window,
the minimap icon, the language, and what your friends get about you. Right-click a person for their own options.
The window matches EllesmereUI, ElvUI, TukUI or the Blizzard look, and both the window and the pop-ups can be moved
in Edit Mode, EllesmereUI Unlock Mode, ElvUI / TukUI `/moveui`, SpartanUI, or by dragging.

## How it works

The addons talk to each other with hidden addon whispers between characters. They never show in chat and do not
change the Battle.net status. Offline is detected from the send result / the server's "No player named ..." line
(hidden from chat) or a missing answer. Alts are recognised automatically: every account has a random id.

## Adding friends

- **Friends...** in the window lists your Blizzard friends who are in WoW now and ticks those who have the addon.
  Click one to add them; they get an invitation pop-up.
- Or click the name box at the bottom: it lists your Battle.net friends in this game, your character friend list,
  your guild, your group and people you whispered recently. Typing narrows it down; arrows + Enter, Tab or a click
  picks someone. A Battle.net name (e.g. `Kasia`) finds that friend's character. `/pfl add Name` works too.
- Someone who is offline gets the invitation when they log in (it is sent again until they answer).

## Conversations across characters

- A whisper to a friend's old character (the open whisper box, /r, the reply key, /w) goes to the character they
  play now; one line in chat says so.
- After you switch characters, /r and the reply key still answer the friend you were talking to (friends from the
  list whispered in the last 30 minutes).

## Privacy

- Your status and details go only to characters on your list. Strangers get no answer at all.
- "Do you have the addon?" is answered only for your Blizzard friends and people on your list.
- In Settings > "What friends see" you can keep zone, group, guild, item level and professions to yourself.
- Nothing is sent outside the game and nothing changes your Battle.net status.

## Commands

`/pfl` list window, `/pfl add <character>`, `/pfl del <character>`, `/pfl note <text>`, `/pfl nick <name>`,
`/pfl check`, `/pfl minimap`, `/pfl options`, `/pfl demo` (sample list), `/pfl test` (checks the addon).
`/privatefriends` works the same as `/pfl`.

## Languages

English (default), Polish, German, French, Spanish, Russian, or the game's language ("auto") - Settings > Language.

## Limits

- Whispers only reach the same or connected realms (and the same faction, if the server forbids cross-faction
  whispers).
- During a boss fight the game blocks addon messages; the addon waits and catches up afterwards.
- A crash or disconnect without logging out is noticed within about a minute.

## Development

- `check.ps1` - syntax, forgotten imports, load test, translations and the simulator scenarios in `tools/scenarios`
  (several players with a fake WoW client). Needs Lua 5.4 (`winget install DEVCOM.Lua`).
- `build.ps1 [-Deploy]` - builds `dist/PrivateFriendsList-v<version>.zip` (and copies it into the game with `-Deploy`).
- GitHub Actions run the same checks plus luacheck on every push.

### Releasing

1. Bump `## Version:` in `PrivateFriendsList.toc` and add a `## <version>` section at the top of `CHANGELOG.md`.
2. Commit, then tag and push: `git tag v1.2.1 && git push origin main v1.2.1`.
3. The workflow checks that the tag, the `.toc` version and the changelog agree, builds the zip with the
   BigWigs packager, publishes it as a GitHub release and uploads it to CurseForge (project `X-Curse-Project-ID` in the
   `.toc`; needs the repository secret `CURSE`, a CurseForge API token).

## License

MIT (see `LICENSE`). Bundled libraries keep their own licenses: LibStub (public domain), CallbackHandler-1.0,
LibDataBroker-1.1, LibDBIcon-1.0 and LibEditMode (see `src/libs/LibEditMode/LICENSE.txt`).

# Private Friends List

A private friend list for **WoW Forever** (Midnight engine, Interface `16001`) that does not rely on the Blizzard
friend list - so it also shows a friend who appears offline on Battle.net.

Everyone on the list needs the addon.

## Install

1. Download `PrivateFriendsList-v<version>.zip` from
   [Releases](https://github.com/Monratis/Wow-Forever-Private-Friend-List/releases/latest).
2. Extract it into `<WoW Forever>\_forever_\Interface\AddOns\` (you get a `PrivateFriendsList` folder there).
3. Restart the game, then type `/pfl` (or `/pfl demo` to see a sample list first).

## What it shows

- Who is online, AFK or Do Not Disturb, on which character: class, race, level (and XP), zone and subzone,
  dungeon / raid, group, guild, item level, professions, and an optional short note ("only for a moment").
- When someone was last seen and on which character.
- Notifications when someone logs in, logs off, goes AFK / DND, comes back, switches characters or levels up
  (on screen, in chat only for you, with a sound; zone changes optional).
- A minimap button (also in the minimap addon menu): `online/total`, a tooltip with who is where; grey when nobody
  is online. Left-click opens the list, right-click the settings.

## Settings and look

Everything is in the window's **Settings** tab (`/pfl options`): notifications and what triggers them, the window,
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
- Or type a character name and click **Add** (`/pfl add Name`).
- A friend who appears offline on Battle.net adds *you* (they can see you): you get the invitation and click Add.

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

Polish (default), English, German, French, Spanish, Russian, or the game's language ("auto") - Settings > Language.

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
   BigWigs packager and publishes it as a GitHub release.

## License

MIT (see `LICENSE`). Bundled libraries keep their own licenses: LibStub (public domain), CallbackHandler-1.0,
LibDataBroker-1.1, LibDBIcon-1.0 and LibEditMode (see `src/libs/LibEditMode/LICENSE.txt`).

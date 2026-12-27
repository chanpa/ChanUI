# ChanUI Lua checks

Run the following commands from the addon root with Lua 5.1. The clients simulate game events, frames and guild messages locally.

```sh
luac5.1 -p src/*.lua tests/*.lua
lua5.1 tests/allied_blacklist.lua
lua5.1 tests/move_frames.lua
lua5.1 tests/social_columns.lua
```

The Move Frames suite edits linked placements in both orders, checks every restored anchor and exercises a rejected change in the standalone settings window. It verifies row text and editor focus with simulated frames. Check real frame restrictions, combat and game-managed layouts separately on packaged Forever and Mainline builds.

## Checks with real AceDB

Use the development libraries in `Libs/`, or copy `LibStub`, `CallbackHandler-1.0` and `AceDB-3.0` from the `Libs/` directory of a packaged ChanUI release. You can also export each directory from its [packager source](../.pkgmeta) to the corresponding `Libs/` path with `svn export`. The Profile copy regression used LibStub 2, CallbackHandler 8 and AceDB 33.

```sh
lua5.1 tests/blacklist_reminders.lua
lua5.1 tests/deferred_placements.lua
lua5.1 tests/guild_sync_consent.lua
lua5.1 tests/guild_sync_actions.lua
```

The Blacklist reminder checks follow chat and the selected sound through roster changes, restricted names and GUIDs, reason edits and Profile operations. On packaged Forever and Mainline builds, repeat the cross-faction party-to-raid transition and slot moves during an encounter with restricted identities. Check that you never receive a reminder about yourself and that a returning member triggers a fresh reminder.

The Guild Sync action checks open the standalone window with `require("tests.settings_window")(client)`. They simulate guild changes before and during clicks, delayed guild information and roster recovery. They cover first opt-in, purge while sharing is paused, focused drafts and scroll position. Closing Settings must stop display updates while authorized transfers continue. No messages leave the simulated guild.

The deferred Frame Placement checks use the same simulated anchors as `tests/move_frames.lua`. They check saved row text, focus and actual points through combat, Profile switches, copies, resets, late addon loads and same-name replacements. On packaged Forever and Mainline builds, record `/dump GetBuildInfo()`, library revisions and any layout manager overrides when repeating these checks with Lua errors enabled.

Each simulated client loads its own libraries. Use `require("tests.allied_blacklist")` to access the fixtures without running that suite. Pass `{ realAceDB = true }` to `network:AddClient(name, options)` or as the fifth argument of `NewClient`. To test a reload, pass the table returned by `client:Logout()` as `options.savedVariables` when creating a fresh client.

Run `lua5.1 tests/profile_reset.lua` to confirm resets on rendered Profile rows. The simulated clients check party chat and sound, Guild Sync recipients, social panels, placements across combat, drafts, stale confirmations and two characters’ selections after reload.

Run `lua5.1 tests/static_popups.lua` to check rendered dialog rows and simulated Accept clicks after edits, Profile operations, upgrades and two saved-variable reloads.

Run `lua5.1 tests/social_sorting.lua` to click Guildlist and Friendlist headings with real AceDB. The checks compare priorities, arrows and row order after Profile changes, Match Appearance, legacy upgrades and two saved-variable reloads. Both social suites use `tests/social_tooltip.lua` to record the rendered tooltip.

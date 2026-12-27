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
lua5.1 tests/nearby_alerts.lua
```

The Blacklist reminder checks follow chat and the selected sound through roster changes, restricted names and GUIDs, reason edits and Profile operations. They cover duplicate raid slots in both orders and partial names during party-to-raid moves. They compare visible Entries with reminders after renames, replacement and empty guild lists, a pause with an offline author, purge, resume and guild changes.

On packaged Forever and Mainline builds, repeat the cross-faction party-to-raid transition and slot moves during an encounter with restricted identities. Check that you never receive a reminder about yourself and that a returning member triggers a fresh reminder. Measure frame times separately with Entries closed, 500 personal reports and one listed party member. After the first reminder, compare 20 unchanged group updates on each revision, then open Entries and check all 500 rows in order. Record the client build, embedded library revisions and group size.

The Nearby Alerts checks use `require("tests.nearby_client")()` to drive the standalone window, real AceDB and a controlled clock. They compare chat, sound and visible character and guild matches across overlapping views, restricted identity reads, replacements, returns just before and at five seconds, and Profile changes. They include namesakes in the same guild and separate histories that later identify the same opponent. On packaged Forever and Mainline builds, record `/dump GetBuildInfo()` and library revisions, enable Lua errors and reload. Check missing and changing targets, overlapping nameplates and an encounter with restricted data.

The Guild Sync action checks open the standalone window with `require("tests.settings_window")(client)`. They simulate guild changes before and during clicks, delayed guild information and roster recovery. They cover first opt-in, purge while sharing is paused, focused drafts and scroll position, including guild changes with only Blacklist Entries visible. Closing Settings must stop display updates while authorized transfers continue. The consent suite also delivers captured enemy menu actions after Profile replacement. No messages leave the simulated guild.

The deferred Frame Placement checks use the same simulated anchors as `tests/move_frames.lua`. They check saved row text, focus and actual points through combat, Profile switches, copies, resets, late addon loads and same-name replacements, including a reversed three-frame chain changed in combat. On packaged Forever and Mainline builds, record `/dump GetBuildInfo()`, library revisions and any layout manager overrides when repeating these checks with Lua errors enabled.

Each simulated client loads its own libraries. Use `require("tests.allied_blacklist")` to access the fixtures without running that suite. Pass `{ realAceDB = true }` to `network:AddClient(name, options)` or as the fifth argument of `NewClient`. To test a reload, pass the table returned by `client:Logout()` as `options.savedVariables` when creating a fresh client.

Run `lua5.1 tests/profile_reset.lua` to confirm resets on rendered Profile rows. The simulated clients check party chat and sound, Guild Sync recipients, social panels, placements across combat, drafts, stale confirmations and two characters’ selections after reload.

Run `lua5.1 tests/static_popups.lua` to check rendered dialog rows and simulated Accept clicks after edits, Profile operations, upgrades and two saved-variable reloads.

Run `lua5.1 tests/social_sorting.lua` to click Guildlist and Friendlist headings with real AceDB. The checks compare priorities, arrows and row order after Profile changes, Match Appearance, legacy upgrades and two saved-variable reloads. Both social suites use `tests/social_tooltip.lua` to record the rendered tooltip.

## AceConfig and standalone settings

Run `lua5.1 tests/settings_dialog.lua` with the AceDB libraries above plus `AceDBOptions-3.0`, `AceConfig-3.0`, `AceGUI-3.0`, `LibSharedMedia-3.0`, `AceGUI-3.0-SharedMediaWidgets` and `LibDDI-1.0` from the same package or the sources in [`.pkgmeta`](../.pkgmeta). The local run used AceDBOptions 15, AceConfig 3, AceConfigRegistry 22, AceConfigDialog 92, AceGUI 41, LibSharedMedia 12000001, AceGUISharedMediaWidgets 9004 and LibDDI revision 3.

Run `lua5.1 tests/range_controls.lua` with the same libraries. It drives the standalone number fields and bounded sliders, checks AceConfig change notifications, and compares saved values with the alert preview and social list anchors. On both packaged clients at the intended UI scale, check Font Size with 999, type offsets of 2300 and −2300, resize and reopen, then drag back into range. Check field clipping, focus, first-click actions, Match Appearance and Profile changes during an edit.

Run `lua5.1 tests/alert_preview.lua` with the same libraries. The simulated clock drives two matches two seconds apart. The checks compare visible text, font, colors, position, chat and sound at five and seven seconds, after navigation, when disabling alerts and when replacing a Profile. In packaged Forever and Mainline builds, repeat with real target changes while editing and resizing **Kill on Sight → Settings**. Check first-click edits, navigation, closing and reopening, and that only live matches produce chat or sound.

Run `lua5.1 tests/guild_sync_dialog.lua` with the same libraries to check live guild status and sharing in both windows. The tests use pooled AceGUI controls, real Profile operations and simulated guildmates. On packaged clients, repeat with synthetic entries and consenting testers. Check delayed roster information, held clicks during guild or Profile changes, withdrawal, pause, purge with the master off and closing each window independently.

Pass `{ realAceDB = true, beforeLoad = require("tests.ace_config") }` to a simulated client. Call `client:ReadDialog()` to validate all five registered groups, then `client.dialog:Open("ChanUI")` and `client:SelectDialog("socials")`. Use `client:DialogWidget("socials.enableFriendlist")` to get an actual AceGUI control and `client:UpdateDialog()` to process deferred registry notifications. Call `client.window:Open()` for the standalone window.

Run `lua5.1 tests/settings_lists.lua` with the same libraries. It opens both views, types into the rendered forms, checks incoming Kill List and Blacklist reports, and counts simulated popup clicks. It also checks widget reuse, focus and held actions across profile changes.

The fixture uses real dialog dispatch and widget pooling with simulated WoW frames. On packaged Forever and Mainline builds, record `/dump GetBuildInfo()` and library revisions, enable Lua errors and reload. Open the dialog first with `/run LibStub("AceConfigDialog-3.0"):Open("ChanUI")`, then open `/cui`. Check navigation, clipping, focus, media choices, disabled controls and the first edit after switching, copying and resetting a profile. Repeat with a held master switch, a slider drag, an open color picker and pending reset or delete confirmations. Verify the destination Profile stays unchanged and a fresh action still works.

In each packaged client, expand Kill List entries, edit and clear personal reasons, and check attribution using synthetic reports from consenting testers. Verify Blacklist validation and row actions, the first click after typing, dialog removal, scrolling, and reopening all three lists after a profile change.

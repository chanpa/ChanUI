# Issues to work on next

## Client verification pending

- The collapsible sidebar previously aborted `CreateOptionsWindow` when positioning the first feature switch, leaving `/cui` blank with overlapping tabs. `LayoutSidebar` now anchors the switch stored on each row. Navigation refresh also previously showed collapsed sidebar labels while their switches stayed hidden. Sidebar layout now owns sidebar visibility, and navigation refresh only changes top-tab visibility. Verify first open after reload, repeated collapse and expand, and switching to Static Popups while Socials is collapsed.

## Major Features

### Blacklist

Like KOS list, but for allies. Ninjas, scammers, etc.

## Improvments to existing features

### Add "add to kos" frame when death

When killed by a player there should be a popup above/below the release window
with the option to add that player (or their guild) to KOS. Disabled in BGs.
If possible, we should not only track the killing blow, but if we took dmg from
a player in the combat that killed us.

#### Implementation plan

1. Verify on Forever and Mainline which death recap or damage events can identify enemy players who damaged you in the fatal fight. Prefer recap data if sufficient. Guard restricted values before inspecting identities, and label the killing blow only when confirmed.
2. Add a profile setting, **Show Add to KOS on death**, disabled by default and independent of nearby-player alerts. Suppress the feature in battlegrounds. Track attackers only while needed and show the prompt only after death, when at least one attacker can be identified.
3. Position a ChanUI-owned frame beside Release Spirit and keep the release button accessible. For one attacker, show their actions directly. For several, list every identifiable enemy player once, with five rows visible before scrolling. Pin and select the confirmed killing-blow player first and sort the rest by name. Without a confirmed killer, sort everyone by name.
4. Keep a single action panel below the list. Selecting a row shows that player's character, known guild, and optional reason draft. Preserve a separate draft per attacker. Each add uses the current text, including a blank reason. Keep the selection and scroll position after adding.
5. Check character and guild membership independently against the active KOS list. Gray out **Character already listed** or **Guild already listed** as appropriate and hide the guild action when the guild is unknown. Use the existing KOS add logic and preserve existing reasons. Refresh the actions on selection and list changes, including when several attackers share a guild.
6. Keep the prompt available after **Release Spirit**, including at the graveyard while the player is a ghost. Preserve the attacker list, selection, scroll position, and drafts across ordinary zoning and loading screens. Check dead or ghost state when the world returns. Release can fire PLAYER_ALIVE, so that event alone must not clear the encounter.
7. **Clean kill** dismisses the entire encounter and discards its drafts. After the first add, label it **Done**. A dismissed prompt stays closed through release and zoning. Clear encounter state on resurrection, feature disable, or profile change.
8. Verify both clients with PvE and PvP deaths, battleground suppression, long attacker lists, existing entries, shared and unknown guilds, and multiple UI scales. Type a reason before releasing and check the same row and draft at the graveyard after both same-zone and loading-screen transfers. Repeat after dismissal and confirm the prompt stays closed. Document verified behavior in README.md.

#### Client verification pending

The implementation uses the latest death recap on the next frame after PLAYER_DEAD. The generated API on the Forever 1.60.1 and Mainline branches leaves DeathRecapEventInfo fields undocumented. Confirm in both clients that player source GUIDs, names, damage amounts, and overkill are readable. The recap can cover only part of the fight. Confirm that guilds resolve when an attacker still has a visible unit token and that release preserves the prompt through a graveyard loading screen.

In-game diagnostics found no matching GUID in the manual unit scans. The direct `UnitTokenFromGUID` lookup resolved an attacker to `nameplate2`, and `GetGuildInfo` returned `UTGARD`. The prompt displayed the guild and the **Add guild** action. In a separate attempt, the same token type returned nil for the guild. The prompt now uses the direct lookup and shows the guild action only when the guild name is readable. The Forever 1.60.1 and Mainline generated `UnitDocumentation.lua` contracts allow the lookup to return a nil or restricted token.

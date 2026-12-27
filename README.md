# Chan UI

Chan UI adds customizable Friendlist and Guildlist panels, plus optional quality of life tools.

Open the settings window with `/cui` or `/chanui`. Use the sidebar to select a feature or profile. Feature switches are off by default; turn on the features you want. If a Guild Sync switch is unavailable, the label beside it tells you which sidebar switch to enable or whether ChanUI is waiting for guild information.

For social lists and Kill on Sight alerts, drag a slider and release to save, or type a number and press Enter or click away. The field shows the saved value after rounding and restores the previous number for invalid input. **Font Size** accepts 6 to 100. Position sliders span −1500 to 1500, and you can type offsets from −3000 to 3000. Beyond the slider’s reach, the thumb stays at the nearest end and the field shows the full offset.

Guild Sync shows your current guild and sharing status in both settings windows, even before your first opt-in or while sharing is paused. Both switches and **Purge received entries** apply to the displayed guild and active profile. If either changes while you click, ChanUI ignores that click. Check the updated guild name before clicking again. Sharing continues when you close Settings.

AceConfig users can also open **ChanUI** to change feature switches, appearance, alerts and profiles. You can manage the **Kill List**, **Allied-player Blacklist**, **Guild Sync** and **Static Popups** in either window. Both use the active profile. Use `/cui` for individual frame placements.

## Social lists

Enable Friendlist and Guildlist separately in the sidebar under **Socials**. Their appearance, sorting, and positioning can be configured independently. Use **Match Guildlist appearance** or **Match Friendlist appearance** to copy the other list’s appearance and follow future edits. Each list keeps its sorting, position and anchors. Edits carry over even while the matching list is disabled. Turning off Match Appearance keeps the last copied style.

The Friendlist shows online Battle.net friends grouped by game. The Guildlist shows online guild members. Left-click a name to whisper, Ctrl+left-click to invite or right-click a friend to set a note. Both lists support custom fonts, textures, borders, colors and positions. SharedMedia provides additional media choices.

Click a sortable heading to cycle through ascending, descending and off. Numbers show priority when sorting by multiple columns. Turn every column off to keep the original roster order. Each profile remembers the Guildlist order and a separate Friendlist order for each game, including when sorting is off. Copies keep those choices and can be edited independently. On WoW: Forever, Guildlist skips Realm without removing it from the saved order.

New and reset profiles sort Guildlist and WoW friends by Realm, then highest level, then Name. The Forever friend group starts with Level and Name. Other games start in roster order.

Older saves sometimes lost whole columns or the entire order. ChanUI keeps recoverable priorities and directions, using the first occurrence of a repeated column. If an older save has no order recorded for a list or game, ChanUI uses its initial order. Check the headings after upgrading and click them to restore any missing choices.

![Friendlist](https://github.com/chanpa/ChanUI/blob/main/images/friendlist_clean.png?raw=true)
![Guildlist](https://github.com/chanpa/ChanUI/blob/main/images/guildlist_clean.png?raw=true)
![Friendlist with parchment background](https://github.com/chanpa/ChanUI/blob/main/images/friendlist_parchment.png?raw=true)
![Guildlist with parchment background](https://github.com/chanpa/ChanUI/blob/main/images/guildlist_parchment.png?raw=true)

## Tweaks

### Gossip

Automatically select the first gossip option for any NPC. **Only in instances** limits automatic selection to instances. Selection cannot be restricted to specific NPCs.

### Static Popups

When Static Popups is on, ChanUI clicks **Accept** only for the dialog names on your list. New and reset profiles start with automatic acceptance off and two suggestions, `REPLACE_TRADESKILL_ENCHANT` and `CONFIRM_RESET_INSTANCES`. Each profile keeps your exact list across switches, copies and reloads. Remove every name to keep all confirmations manual.

Older saves sometimes lost the distinction between a suggested dialog and one you removed. ChanUI keeps only the names it can recover. If none survive, it accepts nothing, even with the switch on. To restore a dialog, open `/cui` → **Tweaks → Static Popups**, enter its exact name in **Dialog name** and click **Add**.

### Move Frames

Open `/cui` → **Tweaks → Move Frames**. Use `/fstack` to find the frame's exact name, then add a placement. Choose the point on the frame, the screen or another named frame as its destination, and the point on that destination. Offsets are in UI units. Positive X moves right and positive Y moves up. Click **Apply**, then turn on the sidebar switch to activate saved placements.

Placements are saved per profile and can be enabled individually. To rename one, edit its frame name and click **Apply**. A removal confirmation only applies to the saved placement you selected. Disabling, removing or renaming a placement restores the frame's anchors from before its first move.

If restoring a frame would create a loop, its row shows **Restore blocked by anchor cycle** and the frame stays in place. Move the other linked frame to **Screen** or another safe destination. ChanUI finishes the restoration as soon as you apply that edit, even if you already removed or renamed the original placement.

You can save a placement before either named frame has loaded. The row shows which frame is missing. When an addon loads that frame, ChanUI applies the placement and finishes any linked restorations that are now safe. If an addon replaces a frame under the same name, ChanUI restores the old frame and remembers the replacement’s own original anchors.

When a protected anchor blocks a change, the row shows **Waiting for combat to end**. You can keep editing or switch profiles. After combat, ChanUI checks the active profile and applies only the latest settings. ChanUI rejects frames that restrict anchoring. A game layout manager can override an applied placement.

## Kill on Sight

Use **Kill List** to add and manage entries, and **Settings** for monitoring, guild sync, and alerts.

Save characters and guilds with a reason in the current profile. **Nearby Alerts** checks opposing players on nameplates, your target, focus, and mouseover. You get one warning per opponent while any of those views remains. If the game temporarily hides part of a name or ID, ChanUI keeps the current warning history and waits for enough readable information to identify a new match.

Once an opponent leaves every view, their return can trigger another chat or screen alert. Opponents who match the same guild each have their own sound limit.

![Kill on Sight character and guild lists](https://github.com/chanpa/ChanUI/blob/main/images/kill-on-sight-lists.png?raw=true)

When Kill on Sight is enabled, an opposing player's context menu can add their character or guild to the list. The menu hides targets you already listed personally. Adding the same target again from an open menu preserves your reason. Clear the reason in the expanded row to erase it. Nearby-match alerts have a separate setting, so you can use the context-menu actions without monitoring nearby players.

Turning off Kill on Sight hides enemy menu actions, clears pending death prompts and pauses nearby alerts and Guild Sync. Your preferences and existing guild consent are preserved. Editing a reason keeps the current alert cooldown.

Choose whether a match prints in chat, shows a center-screen alert, or plays a SharedMedia sound. The sound plays at most once every five seconds per matched player. Each new screen alert replaces the previous one and stays visible for five seconds. You can adjust its font, colors and position or close Settings without interrupting the warning.

With Kill on Sight and screen text enabled, **Kill on Sight → Settings** shows a silent preview, even when **Nearby Alerts** is off. A real match takes priority. The preview returns when the warning ends if you're still on Settings. Turning off Nearby Alerts ends the live warning. Turning off screen text or Kill on Sight clears both.

![Kill on Sight settings](https://github.com/chanpa/ChanUI/blob/main/images/kill-on-sight-settings.png?raw=true)
![Kill on Sight text alert](https://github.com/chanpa/ChanUI/blob/main/images/kill-on-sight-text-alert.png?raw=true)
![Kill on Sight chat alert](https://github.com/chanpa/ChanUI/blob/main/images/kill-on-sight-chat-alert.png?raw=true)

**Show Add to KOS on death** is off by default. Enable it under Kill on Sight to review identifiable player attackers from your death recap outside battlegrounds. The prompt uses the settings window’s warm charcoal styling and Expressway type. When several attackers are identified, the list highlights your selection in coral, marks the killing blow when known, and scrolls after five rows. Select an attacker, optionally enter a reason, and add their character or known guild. Existing entries keep their reasons. The prompt stays available after Release Spirit until you resurrect or dismiss it.

![Add to Kill on Sight death prompt beneath the Release Spirit dialog](images/kill-on-sight-add-on-death-single.png)

![Add to Kill on Sight from a player's right-click menu](https://github.com/chanpa/ChanUI/blob/main/images/kill-on-sight-right-click-add.png?raw=true)

https://github.com/user-attachments/assets/5f4176f5-7f3e-45e1-985f-d2471b944d83


**Guild Sync** is optional for each profile and guild. [Copying a profile](#profiles) turns sharing off for the destination. When you enable it, ChanUI shares all of that profile’s personal KOS entries, author names, and reasons with your current guild through addon messages. Guildmates using sync see who added each target directly on its row. Expand it to see each contributor’s reason. Older entries show **Original author unknown** because they were saved before ChanUI recorded authors.

If ChanUI cannot read the complete guild roster, Settings shows **Waiting for the guild roster.** You can still see the last verified contributions. Updates resume once ChanUI can confirm guild membership.

Guild contributions remain available while their authors are offline. Removing your own entry leaves other members’ contributions in place. Turning sync off hides guild entries immediately and attempts to withdraw your shared list. Offline guildmates may retain their last copy until they receive an update or confirm you have left the guild.

## Allied-player Blacklist

Use the **Blacklist** switch in the `/cui` sidebar to get chat reminders about characters in your party or raid, including cross-faction groups. Under **Blacklist → Settings → Monitoring**, choose a SharedMedia **Alert sound** to play with the reminder. **None** is the default.

You get one reminder while a listed character stays in the group, even when you convert the party to a raid, move members between slots or briefly lose access to a name. If ChanUI cannot tell whether a raid member is you, it waits until it can identify them before sending a new reminder. Someone who leaves and rejoins can trigger another reminder.

On **Entries**, enter the full character name in one field. Use `Firstname Lastname` on WoW: Forever or `Charname-Realm` on Retail. You can also choose **CUI: Add to Allied-player Blacklist** from a non-hostile player's unit context menu to prefill the form. This includes friendly cross-faction players. Review the identity, add a reason if you like, and save. Use **Edit** or **Remove** to maintain your personal entries.

On **Settings**, guild sync is off by default. Opting in shares your personal entries, character name, and reasons with your current guild. Consent is specific to the profile and guild, and separate from Kill on Sight. [Copying a profile](#profiles) pauses sharing in the destination.

**Entries** groups reports by character. Both the reminder and the list show your personal reason first, if you have one, followed by guild reports ordered by contributor name.

If the guild roster is incomplete, sync waits for a complete roster before exchanging updates. Earlier reports remain available for reminders.

Pausing guild sync keeps the last received entries available for reminders, including reports from offline guildmates. While paused, **Purge received entries** clears only the displayed guild’s local reports, even with the Blacklist switch off. It preserves your personal entries. Contributions are visible only while you belong to the guild that shared them. Resuming shares your current list, including deletions, and can fetch available lists again.

## Profiles

Enter a name to create and switch to a profile. From each profile row, switch to it, copy it into the current profile, reset it to defaults, or delete it. Social list settings, tweaks, Kill on Sight entries, and Allied-player Blacklist entries are stored with the profile.

**Copy into current** keeps personal entries, authors and reasons in the copy. Both Guild Sync switches turn off for every guild in the destination, even if it was already sharing. The source keeps its own choices. New, reset and recreated profiles also start private. Switching back to an untouched profile can resume sharing. Guildmates may still have earlier copies of your lists.

**Upgrading from an older version?** Older sharing choices could travel with a copied profile. ChanUI keeps your entries and leaves those switches off until you opt in again. Review each list, then turn on Guild Sync under **Kill on Sight → Settings** or **Blacklist → Settings** for each profile and guild you want to share with.

Both settings windows ask you to confirm the profile name before a reset or deletion. **Reset** restores only that profile. Resetting another profile leaves your current alerts, sharing, panels, frame placements and drafts alone. Characters using the reset profile keep it selected and get its defaults at their next login.

Switching profiles, choosing **Copy into current** or resetting the current profile applies the new settings immediately. These actions discard unsaved drafts and dismiss pending profile and frame placement confirmations. Save any edits you want to keep first.

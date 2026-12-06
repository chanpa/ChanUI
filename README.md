# Chan UI

Chan UI adds customizable Friendlist and Guildlist panels, plus optional quality of life tools.

Open the standalone settings window with `/cui` or `/chanui`. The window uses dark, warm surfaces with a distinct accent for each page. Expand **Socials**, **Kill on Sight**, **Tweaks**, or **Profiles** in the sidebar and click a subcategory to open its tab. You can also switch between tabs above the settings. The adjacent On/Off button changes the feature state and keeps your current page. Features are off by default; turn on only the ones you want.

## Social lists

Enable Friendlist and Guildlist separately in the sidebar under **Socials**. Their appearance, sorting, and positioning can be configured independently. Use **Match Guildlist appearance** or **Match Friendlist appearance** to copy the other list’s appearance and follow future edits. Position and anchor settings remain independent when appearance is linked.

The Friendlist shows online Battle.net friends grouped by game, and the Guildlist shows online guild members. Click supported column headings to sort each list. The Friendlist supports whispering with a left click, inviting with Ctrl+left click, and setting a note with a right click. The Guildlist supports whispering with a left click and inviting with Ctrl+left click. Both lists can be styled with fonts, textures, borders, colors, and positions; SharedMedia provides additional media choices.

![](https://github.com/chanpa/ChanUI/blob/main/images/friendlist_clean.png?raw=true)
![](https://github.com/chanpa/ChanUI/blob/main/images/guildlist_clean.png?raw=true)
![](https://github.com/chanpa/ChanUI/blob/main/images/friendlist_parchment.png?raw=true)
![](https://github.com/chanpa/ChanUI/blob/main/images/guildlist_parchment.png?raw=true)

## Tweaks

### Gossip

Automatically select the first gossip option for any NPC. **Only in instances** limits automatic selection to instances. Current WoW clients hide NPC names and IDs from addon code, so selection cannot be restricted to specific NPCs.

### Static Popups

Automatically click **Accept** for selected dialog names. Enter each StaticPopup dialog name and add it to the list. The defaults include trade skill replacement and instance reset dialogs, but automatic acceptance is off until enabled.

## Kill on Sight

Use **Kill List** to add and manage entries, and **Settings** for monitoring, guild sync, and alerts.

Maintain character and guild entries with a reason. The list is saved with the current profile. When nearby alerts are enabled, Chan UI checks opposing player nameplates, your target, focus, and mouseover for matches. Unreadable names are skipped.

![Kill on Sight character and guild lists with entry forms and example reasons](https://github.com/chanpa/ChanUI/blob/main/images/kill-on-fish-lists.png?raw=true)

When Kill on Sight is enabled, an opposing player's context menu can add their character or guild to the list. Nearby-match alerts have a separate setting, so you can use the context-menu actions without monitoring nearby players.

Choose whether a match prints in chat, shows a center-screen alert, or plays a SharedMedia sound. The sound plays at most once every five seconds per matched player. The center-screen alert's text, colors, and position are configurable. The preview appears while the Kill on Sight settings tab is open and the screen alert option is enabled.

![Kill on Sight alert settings for chat, screen text, sound, and colors](https://github.com/chanpa/ChanUI/blob/main/images/kill-on-sigh-options.png?raw=true)

**Show Add to KOS on death** is off by default. Enable it under Kill on Sight to review identifiable player attackers from your death recap outside battlegrounds. Select an attacker, optionally enter a reason, and add their character or known guild. Existing entries keep their reasons. The prompt stays available after Release Spirit until you resurrect or dismiss it. It uses the Alerts font face at its own text sizes and shows attacker names in their class colors when class data is available.

![Add to Kill on Sight death prompt beneath the Release Spirit dialog](https://github.com/chanpa/ChanUI/blob/main/images/kill-on-sight-add-on-death.png?raw=true)

**Guild Sync** is optional for each profile and guild. When you enable it, ChanUI shares all of that profile’s personal KOS entries, author names, and reasons with your current guild through addon messages. Guildmates using sync see who added each target directly on its row. Expand it to see each contributor’s reason. Older entries show **Original author unknown** because they were saved before ChanUI recorded authors.

Guild contributions remain available while their authors are offline. Removing your own entry leaves other members’ contributions in place. Turning sync off hides guild entries immediately and attempts to withdraw your shared list. Offline guildmates may retain their last copy until they receive an update or confirm you have left the guild.

## Profiles

Enter a name to create and switch to a profile. From each profile row, switch to it, copy it into the current profile, reset it to defaults, or delete it. Social list settings, tweaks, and Kill on Sight entries are stored with the profile.

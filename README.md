# Chan UI

Chan UI adds customizable Friendlist and Guildlist panels, plus optional quality of life tools.

Open the standalone settings window with `/cui` or `/chanui`. Settings are organized into **Socials**, **Tweaks**, **Kill on Sight**, and **Profiles**. Features are off by default; turn on only the ones you want.

## Social lists

Enable Friendlist and Guildlist separately under **Socials**. Their appearance, sorting, and positioning can be configured independently. You can also choose to copy and keep the appearance settings of one list in sync with the other. Position and anchor settings remain independent when appearance is linked.

The Friendlist supports whispering with a left click, inviting with Ctrl+left click, and setting a note with a right click. The Guildlist supports whispering with a left click and inviting with Ctrl+left click. Both lists can be styled with fonts, textures, borders, colors, and positions; SharedMedia provides additional media choices.

<img src="images/friendlist_clean.png" width="500" alt="Friendlist with a clean backdrop" />
<img src="images/guildlist_clean.png" width="500" alt="Guildlist with a clean backdrop" />
<img src="images/friendlist_parchment.png" width="500" alt="Friendlist with a parchment backdrop" />
<img src="images/guildlist_parchment.png" width="500" alt="Guildlist with a parchment backdrop" />

## Tweaks

### Gossip

Automatically select the first gossip option for any NPC. **Only in instances** limits automatic selection to instances. Current WoW clients hide NPC names and IDs from addon code, so selection cannot be restricted to specific NPCs.

### Static Popups

Automatically click **Accept** for the dialog names you list, one per line. The defaults include trade skill replacement and instance reset dialogs, but automatic acceptance is off until enabled.

## Kill on Sight

Maintain character and guild entries with a reason. The list is saved with the current profile. When nearby alerts are enabled, Chan UI checks opposing player nameplates, your target, focus, and mouseover for matches. Unreadable names are skipped.

Choose whether a match prints in chat, shows a center-screen alert, or plays a SharedMedia sound. The center-screen alert's text, colors, and position are configurable. The preview appears while the Kill on Sight settings tab is open and the screen alert option is enabled.

## Profiles

Create and switch profiles, copy another profile into the current one, or reset and delete profiles. Social list settings, tweaks, and Kill on Sight entries are stored with the profile.

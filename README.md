# Chan UI
A customizable friendlist and guildlist addon.

Open the standalone settings window with `/cui` or `/chanui`. Settings are grouped into **Socials**, **Tweaks**, **Kill on Sight**, and **Profiles** tabs.
All main features are off by default; enable only the ones you want to use.


## Friendlist & Guildlist
A highly customizable friendlist and guildlist where you can invite, whisper and set notes with a click of the mouse.\
Uses SharedMedia to find fonts/textures/borders etc.\
<img src="images/friendlist_clean.png" width="500" />\
<img src="images/guildlist_clean.png" width="500" />\
<img src="images/friendlist_parchment.png" width="500" />\
<img src="images/guildlist_parchment.png" width="500" />\

## Gossip autoclick
Under **Tweaks → Gossip**, you can opt to select the first gossip option for every NPC, and limit it to instances with **Only in instances**. Current WoW clients hide NPC names and IDs from addon code, so per-NPC matching is unavailable.

## Static popup autoclick
Configure this under **Tweaks → Static Popups**. It is off by default and includes trade skill replacement and instance reset dialogs as suggested entries. Turn it on and enter one StaticPopup dialog name per line to control which dialogs are automatically accepted.

## Kill on Sight list
Under **Kill on Sight**, add character or guild names with a reason. Entries are saved to the current profile; adding an existing name of the same type updates its reason. Enable nearby alerts to check opposing player nameplates, your target, focus, and mouseover. Matching names print to chat by default. The Alerts settings let you choose a SharedMedia sound, set separate label and name colors, and configure the center-screen message's font, size, and position.

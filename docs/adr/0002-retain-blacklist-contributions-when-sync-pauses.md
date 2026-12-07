# Retain blacklist contributions when sync pauses

Turning off guild sync for the **Allied-player Blacklist** pauses publishing and fetching while preserving the last entries each recipient received. Retained entries can still trigger warnings, including while their author is offline. This lets a player stop exchanging updates without losing information they previously received.

While sync is paused, **Purge received entries** clears the local copy of guildmates' contributions and preserves personal entries. Received entries are scoped to the guild that shared them and stop appearing when the player leaves that guild. Kill on Sight handles sync-off by hiding received entries and attempting to withdraw the player's shared list.

On resume, each contributor publishes their current list as a replacement, including an empty list. This propagates edits and deletions made while paused. Resuming can fetch current lists again after a purge. A purged contribution from an offline guildmate becomes available when it can be received again.

[Allied-player blacklist issue](https://github.com/chanpa/ChanUI/issues/5) · [Kill on Sight Guild Sync](../../src/guild_sync.lua)

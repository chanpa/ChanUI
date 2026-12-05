# Issues to work on next

## Issues

### Social list roots with no tooltip

Hovering an empty Friendlist calls the undefined `SetFriendText`.
Right-clicking either social list root before its tooltip has been acquired
calls `Hide()` on a nil tooltip. These paths predate the UI refactor.

### Throttle KOS warnings

Currently the alert for KOS can sound multiple times in a few seconds if you
mouseover, target, nameplates out and in of view.

## Major Features

### Blacklist

Like KOS list, but for allies. Ninjas, scammers, etc.

## Improvments to existing features

### Guild sync KOS lists

Guild Sync implementation is ready for in-client verification. Verify the logged guild addon-message exchange on Forever with two opted-in guildmates, including realm-qualified sender names and roster completeness. Check author labels at the supported UI scale, then verify withdrawal and guild/profile changes. If eligible Forever accounts cannot exchange guild messages, add the manual import/export fallback.

### Add "add to kos" frame when death

When killed by a player there should be a popup above/below the release window
with the option to add that player (or their guild) to KOS. Disabled in BGs.
If possible, we should not only track the killing blow, but if we took dmg from
a player in the combat that killed us.

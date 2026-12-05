# Issues to work on next

## Issues

### Throttle KOS warnings

Currently the alert for KOS can sound multiple times in a few seconds if you
mouseover, target, nameplates out and in of view.

## Known implementation gaps

Source audit, 5 December 2026. These are existing discrepancies to address when working on the affected code. Remove entries as their fixes land.

| Area               | Finding and repair direction                                                                                                                                                                                                                                                                                 |
| ------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Sections and tabs  | Socials and KOS separately compute two-column widths and heights. Tab selection and the tab's `OnLeave` handler duplicate active colors. Give each layout calculation or visual state a shared owner.                                                                                                        |
| Inputs and tables  | The Profiles toolbar constructs its own text field. The KOS widget in `options.lua` implements fonts, striped rows, edit boxes, and action hit areas separately from the standalone controls. Share the field and row primitives while preserving profile draft text, KOS inline editing, and recycled rows. |
| Renderer contract  | The standalone renderer sizes rows from their layout context and ignores the schema's `width` field. `AddControlRow` draws a description at height 40 while `ControlRowHeight` normally reserves at least 68. Make supported sizing explicit and use one measurement for drawing and advancing the layout.   |
| Frame lifetime     | `RefreshOptionsWindow` hides and detaches the old content tree and allocates another on each refresh. WoW frames persist for the session. Reuse page frames or pool controls on this path, and exercise repeated tab switches, setting edits, and profile switches.                                          |
| KOS menu lifecycle | `kill_on_sight.lua` registers menu modifiers at file load. Disabling KOS suppresses their menu items but leaves the callbacks registered. Check the target client's registration and teardown contract before changing this.                                                                                 |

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

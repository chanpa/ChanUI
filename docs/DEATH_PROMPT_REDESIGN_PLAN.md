# Add to Kill on Sight death prompt redesign

## Summary

Restyle the death prompt to match ChanUI's current settings-window look while preserving its existing attacker selection, reason editing, add-to-list actions, positioning, and lifecycle. Use Expressway regardless of the configured alert font.

## Implementation changes

- In `src/kill_on_sight.lua`, restyle the popup with a warm charcoal surface, subtle grain, warm border, and Kill on Sight coral accent. Keep it compact and clamped beneath Release Spirit when available.
- Use `CUI.OptionsUI` shared controls for buttons and the bordered reason input. Give Add character the copper primary style, use secondary styling for Add guild and dismissal, and apply Expressway to popup text.
- For multiple attackers, show alternating row backgrounds with a persistent coral selected marker, class-colored names, and the killing-blow label. Show up to five rows before scrolling. Keep single-attacker display compact.
- Preserve existing behavior for per-attacker reason drafts, unknown guilds, already-listed entries, Clean kill/Done labels, resurrection, dismissal, feature disable, and profile changes. Remove the alert-font refresh path for this popup.
- Update the death prompt description in `README.md`. Replace its screenshot when a matching in-client capture is available.
- Add no setting, migration, or public API.

## Verification

- Review the diff and check Lua syntax.
- In WoW, check one attacker, multiple attackers including more than five, long names, unknown guilds, and already-listed entries.
- Verify selection and reason drafts, button behavior, positioning before and after Release Spirit, both dismissal labels, resurrection, disable/profile changes, and popup reuse after another death.
- Record the client build and any scenarios still awaiting in-client verification.

## Assumptions

- Use Expressway for all popup text, independent of the KOS alert font preference.
- Keep the popup's existing interaction model and use the shared options UI primitives for its controls.

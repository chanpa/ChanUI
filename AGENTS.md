# ChanUI contributor guide

Use this guide when adding or changing ChanUI features. Keep new work consistent with the existing addon architecture, settings UI, and lifecycle.

## Addon structure

- `ChanUI.toc` is the load order. Add a new Lua file there when introducing a module, and put shared helpers before files that use them.
- `core.lua` creates the AceAddon singleton as global `CUI` and provides shared methods such as `CUI:SetFont`, `CUI:ColorText`, and `CUI:RGBPercToHex`.
- Feature modules use `local CUI = CUI`, keep implementation helpers local, and expose only methods other files need as `function CUI:MethodName(...)`.
- `CUI:OnEnable` starts the feature modules. Prefer a feature-specific `Update...` method that enables, refreshes, or tears down its resources according to current settings. Disable paths should unregister events, cancel timers, hide frames, and clear stale state.
- New features must be disabled by default. When a feature or its setting is turned off, it must have no gameplay or UI impact: do not leave event handlers, hooks, timers, menu actions, or visible frames active. Centralize activation and teardown so both disabling the setting and changing profiles reach the same clean state.
- Defaults and AceDB profile configuration live in `options.lua`. Add persisted settings under `defaultOptions.profile`, read and write them through `CUI.db.profile`, and refresh active runtime state when a setting changes.
- `CUI:ProfileChanged` is the central profile switch/reset callback. Make sure new profile-backed settings are applied there, either directly or through a feature update method.
- Update `README.md` when a feature changes user-visible behavior or adds a setting.

## Settings UI architecture

Settings have two cooperating layers. These are not two competing options files: `options.lua` defines the settings and their behavior, while `config_window.lua` draws them in ChanUI's custom `/cui` window.

1. `options.lua` builds the AceConfig option tables: tab/group structure, descriptions, defaults, getters, setters, and callbacks.
2. `config_window.lua` renders the standalone `/cui` window itself. It does not automatically render every AceConfig option type.

The current standalone renderer understands `group`, `toggle`, `input`, `execute`, `select`, `range`, `color`, and `description`. It has custom layouts for Socials, Kill on Sight, and Profiles. A new option type needs both an option schema and an explicit renderer implementation in `config_window.lua`; do not assume AceConfigDialog will render it in this window.

### Adding an option

- Put the schema in the relevant `Get...Options()` builder in `options.lua` and add defaults in `defaultOptions.profile` if the value is persisted.
- Give sibling options explicit `order` values. `config_window.lua` also sorts equal-order items by key, so names should not be used as an implicit layout mechanism.
- Use the existing option fields: `name`, `desc`, `order`, `width`, `hideName`, `multiline`, `disabled`, and `disabledReason` where appropriate. Disabled state can be a boolean or a function.
- Implement `get` and `set` callbacks against `CUI.db.profile`. AceConfig callbacks receive `info` first. Follow nearby code for callback signatures.
- Setters should update the live feature through its existing `CUI:Update...`, `CUI:Enable...`, or appearance refresh method. The generic custom renderer refreshes after ordinary setters; still explicitly refresh when a callback changes the option schema or a custom widget's layout/data.
- For grouped panels, use `type = "group"` and `args = { ... }`. `section = true` makes the custom renderer draw the bordered panel and legend. The `inline` field is part of the AceConfig schema but does not replace the custom renderer's `section` layout behavior.
- Put every page control inside a section; do not leave headings, forms, lists, or settings floating between section panels. Use the shared section renderer so borders, legends, and spacing stay consistent across tabs. Keep the first section fully below the page title/description, and use the same gap between consecutive sections on every tab.
- The renderer calculates control height in `ControlRowHeight()` and constructs it in `AddControlRow()`. If a control's height or layout changes, keep both in sync. Update any tab-specific layout branch in `RefreshOptionsWindow()` if the feature uses a custom arrangement.
- The renderer currently lays out the Socials columns, Kill on Sight forms/table, and Profiles toolbar/list by hand. Reuse those patterns for genuinely custom layouts; ordinary controls belong in the option schema and generic renderer.
- Multiline input uses a custom `ScrollFrame` and edit box. Treat changes to its sizing, text insets, cursor tracking, clipping, or scrolling as a high-care UI change: keep text inside the border, keep the final line visible, and verify typing, focus loss, scrolling, and long content in the WoW client.

### Existing display elements

- The window is created in `CUI:CreateOptionsWindow()` in `config_window.lua`. It has a draggable header, navigation tabs, and a scrollable page body.
- The tabs are Socials, Tweaks, Kill on Sight, and Profiles. Tab labels and descriptions are declared in `CreateOptionsWindow()`; matching groups are in `CUI.configOptions` in `options.lua`.
- Keep tab colors consistent with their page accent and selected state. Hover feedback may be temporary, but moving the pointer away must restore the selected tab's appearance rather than making it look unselected. Keep each page's section border/background aligned with its tab accent; retain intentional feature colors such as the Guildlist green.
- Generic controls use the local `Font`, `Fill`, and `MakeButton` helpers and the shared palette constants at the top of `config_window.lua`.
- `section = true` groups render as bordered cards with a legend. Nested groups render headings. Disabled groups receive a tinted overlay and status label.
- Prefer shared input and list elements when multiple settings use the same interaction pattern; parameterize callbacks, colors, widths, and row actions instead of creating slightly different copies. Inputs should accept text, then activate their action on the first click without requiring an extra focus-clearing click.
- Lists should use alternating row colors, with every row action (including remove/reset) visible on both stripes. Keep list width sized to its content where practical, and contain every row inside the section without horizontal or vertical overflow. Give the current profile a clearly stronger visual treatment than inactive profiles.
- Socials uses two accented columns and dedicated appearance groups. Shared appearance copying is handled by `CUI:SyncSocialAppearance()` in `options.lua`.
- Kill on Sight has a monitoring toggle, side-by-side character/guild entry forms, a custom two-column entries table, and alert settings. Its table is the registered AceGUI widget `ChanUIKillOnSightTable` in `options.lua`.
- Context menus and small action popovers should keep their labels fully inside the menu frame and centered on both axes. Size the frame for the actual font, anchor the label explicitly, and clamp the whole menu to the screen; avoid spacers or implicit menu sizing to fix alignment.
- Profiles uses a custom toolbar, active-profile display, profile rows, and StaticPopup dialogs. Keep profile operations using AceDB and refresh the custom window after a change.

## UI and code conventions

- Match the existing Lua style: tabs for indentation, `local` for implementation details, descriptive PascalCase helper names, and uppercase names for module constants.
- Prefer shared helpers in `core.lua`, `list_utils.lua`, and `social_list.lua` before duplicating styling, positioning, popup, or list behavior.
- Options-window styling uses the Expressway font and dark surfaces with blue accents; Socials also uses green for Guildlist. Reuse the local style helpers and palette rather than introducing one-off colors or fonts without a design reason.
- Custom AceGUI widgets should register once with `AceGUI:GetWidgetVersion`, implement the widget methods used by AceGUI, and reuse their frames/rows when rerendering.
- Keep saved settings serializable: store plain tables, strings, numbers, and booleans, not frames, functions, or transient API objects.
- Keep feature state local to its module unless another module needs it. Use namespaced `CUI` methods for intentional cross-module calls.
- Follow existing event patterns: register only while enabled, update the displayed data in named callbacks, and unregister on disable. Cancel `C_Timer` handles when the feature is turned off or superseded.
- WoW APIs can return unavailable or restricted values. Follow nearby code's guards and `pcall`/secret-value checks when reading unit or client data; do not concatenate, compare, or display unreadable values.
- The addon supports the Interface versions listed in `ChanUI.toc`. Check that a new API exists on those clients or guard it and provide a suitable fallback.
- Use the WoW UI APIs and existing embedded libraries; avoid adding a dependency unless it is necessary and update `embeds.xml`/the TOC as the dependency requires.

## Shared UI elements inventory

Check this inventory before creating another control, panel, list, or popup. Some helpers are local to `config_window.lua`: they are reusable across pages rendered there, but not directly callable from other Lua files. Promote a helper to a shared module only when another module needs it.

### Standalone options window (`config_window.lua`)

- `CreateSectionPanel()` and `AddPanelLegend()` build the standard bordered section and its legend. Prefer an AceConfig group with `section = true` for ordinary settings; these helpers are for the custom page layouts. Keep controls, headings, forms, and lists inside sections, and use the shared section spacing and page accent.
- `AddSectionHeading()` renders headings for nested option groups, and `AddDisabledOverlay()` marks a disabled group and explains which parent setting enables it. Reuse these through the option renderer rather than adding separate heading or disabled-state treatments.
- `AddControlRow()` renders the standard option controls: toggle, input, execute, select, range, color, and description. Use the option schema in `options.lua` for normal settings rather than making a one-off frame. `ControlRowHeight()` is its companion layout calculation; update both if a control changes height.
- `Font()`, `Fill()`, and `MakeButton()` are the common typography, solid surface, and button primitives for the standalone window. `MakeButton()` includes the normal hover state and click callback.
- `AddListRow()` creates a configurable row with alternating backgrounds, optional active styling/accent, a label, and right-aligned action buttons. Use it for simple settings lists such as profiles/dialogs; configure row colors, active colors, widths, actions, and gaps. Keep list-specific data and behavior outside the helper.
- `CreateNumberInput()` is the numeric field used beside range sliders. It commits on Enter or focus loss, clamps/normalizes through the range callback, and reverts invalid text. For ordinary text settings use the `input` option rendered by `AddControlRow()`.
- `TAB_ACCENTS` is the palette source for the four navigation tabs and page accents. Add or adjust a tab's accent here and keep selected, hover, and inactive states readable and consistent. Do not duplicate tab colors in page-specific code.
- The select control's choice popover is already implemented inside `AddControlRow()`. Reuse the `select` option type when a setting chooses one value from a list; do not build a second dropdown for the same interaction. Build colored label fragments with `CUI:ColorText()` (and `CUI:RGBPercToHex()` when converting RGB); the same option string is used in the open list and the selected value.
- The Profiles page has a custom toolbar and uses `AddListRow()` for profile operations. Reuse its generic row helper, but keep profile-specific actions, confirmation dialogs, and AceDB behavior in the profile layout.

### Option definitions (`options.lua`)

- A “builder” is just a function that assembles and returns an option-definition table. For example, `GetTweaksOptions()` describes the Tweaks settings. These tables hold labels, descriptions, ordering, values, and get/set callbacks; they do not draw the standalone window.
- `GetFontWidget()`, `GetBorderWidget()`, `GetTextureWidget()`, and `GetPositionWidget()` build the reusable appearance option groups for font, border, background texture, and frame position settings. Use these when adding the same appearance setting to another list or feature; pass the relevant saved-value table and update callback.
- Ordinary option schemas are grouped by page (`GetSocialOptions()`, `GetTweaksOptions()`, `GetKillOnSightOptions()`, etc.) and rendered by the standalone option renderer. Keep persisted data and callbacks in these schemas, while the renderer owns their visual layout.
- `ChanUIKillOnSightTable` is a registered AceGUI widget with recycled rows, character/guild columns, reason editing, and remove behavior. It is specific to the KOS entries model and AceGUI; do not use it as a generic list. For a simple standalone settings list, use `AddListRow()` instead.

### Cross-feature helpers (`core.lua`, `list_utils.lua`, `social_list.lua`)

- `CUI:SetFont()`, `CUI:ColorText()`, and `CUI:RGBPercToHex()` provide shared font application and text/color conversion. Use these when the configured addon font or color conversion is needed outside the standalone window's fixed Expressway UI font.
- `CUI:CreatePopupDialog()` registers a StaticPopup with an edit box and accept/cancel handling. Use it for named prompts that collect text; use WoW's existing confirmation popup pattern for yes/no actions.
- `CUI:CalculateSocialListPadding()`, `CUI:UpdateListRootText()`, `CUI:UpdateFrameLook()`, and `CUI:UpdateSocialFramePosition()` cover social-list sizing, backdrop/border styling, and saved frame placement.
- `CUI:CreateSocialRoot()`, `CUI:CreateSocialListFonts()`, `CUI:UpdateSocialRootText()`, `CUI:UpdateSocialRootStyle()`, and `CUI:UpdateSocialRootPosition()` create and update the social-list root, its three font roles, header appearance, text sizing, and saved position. Use these for Friendlist/Guildlist-style in-game roots, not settings-window cards.
- `CUI:StyleSlider()` and `CUI:CreateHelpRow()` style LibQTip sliders and add centered help rows to LibQTip tooltips. They are tooltip-specific rather than standalone-window controls.

### Existing custom layouts (not generic components)

- Socials uses two side-by-side sections, with shared appearance controls above them. Friendlist follows the tab accent; Guildlist keeps its intentional green accent.
- Kill on Sight uses a monitoring section, side-by-side character/guild forms, the KOS-only entries table, then alerts. Reuse this arrangement only when the feature genuinely has the same two-column entry workflow.
- Context menus and small action popovers should keep labels fully inside their frame and centered on both axes. Size the frame for the actual font, anchor the label explicitly, and clamp the whole menu to the screen; avoid spacers or implicit menu sizing to fix alignment.

## Review and verification

- Review the final diff for accidental edits to unrelated files and for consistency between defaults, option callbacks, runtime updates, profile switching, and disable behavior.
- For settings UI changes, verify the relevant tab in the WoW client at the expected screen size/scale. Check section borders, consistent spacing and top clipping, tab selected/hover states, disabled states, button hit areas, alternating list rows and their actions, scroll behavior, whether later content still fits, and whether popup or context-menu content is centered and unclipped near screen edges.
- For behavior tied to game events or unit data, verify both the enabled path and the disable/profile-change path in the client.
- Do not claim in-client behavior was verified unless it was actually exercised in WoW.

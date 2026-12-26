<!--
SPDX-FileCopyrightText: 2026 ccontino84
SPDX-License-Identifier: LGPL-2.1-or-later
-->

# Smart Bar Stage 1 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task by task. Steps use checkbox (`- [ ]`) syntax.

**Goal:** Remove the tool row. Tools live in the suggestion bar: in Typing it ends with a quick slot and a ⋯ toggle, and ⋯ swaps the suggestions for a tool line in the same place. The bar never changes height and the keys never move.

**Design:** `smart-bar-design.md` (owner approved 2026-12-25). Stage 1 = toggle and in-place tool line; tool row, ToolHeader, ToolRow and ToolKey removed.

**Branch:** `smart-bar` off `translate-test` (assume its head after the pending re-merge; today c8506ca). Test package **1.6.2.3**.

## Scope

In: the state rules (tools.js), `ToolsBar` in the three handler bars, quick slot with the emoticon offer, auto tool line, password single tool, app suggestions win, the panel close control, tool row removal (layout, height, settings, dconf), the split landscape tools route, docs and version.

Out (later stages, seams named below): two-row translate strip (2), slide along the bar (3), context chips (4), the slide hint in the bar (3). TranslateStrip.qml stays as it is apart from its comment.

## Global constraints

- Qt 5.6: `tools/qt56-scan.sh` clean (no let/const, arrow functions, template strings, spread, `.as`/`.import` after a dot). Connections use `onFoo:`. Tests may import QtQuick 2.15; product files keep their current import versions.
- Field seam: `tests/qml/seam-scan.sh` stays green. Handlers give ToolsBar their `field`-based facts (empty field and so on); no new `MInputMethodQuick.<member>` reads in the handlers, FieldWriter or DeleteDrag.
- No hard-coding: slot sizes come from the bar height and width (Theme, not pixels); the tools come from `Tools.line(...)` and the layout's availability map; a layout without the smart bar API (no `toolsLine`) gives a bar with suggestions only, no error.
- One tool line source: the layout. ToolsBar only renders it and reports taps (`layout.runTool(tool)`).
- Transitions: 120 ms opacity crossfade (FadeAnimation duration 120 or NumberAnimation), never a height animation.
- Commits: Angular headers below, body mandatory, no attribution trailers.

## 1. State model (plugin/qml/tools.js, pure functions)

Keep: `ids` (drop "more" from the line, still ignored when read), `icon`, `keyIcon`, `tapQuietMs`, `tapCounts`, `openTool`, `panelsClosedBy`.
Remove: `rowHeight`, `place`, `pinned` (replaced by `line`). `defaultPinned` becomes `defaultOrder = "emoji clipboard edit voice translate"`.

- `line(value, available)`: the tool line, in order: the ids of `value` (tools, space separated; empty: `defaultOrder`) that are known, not duplicated and `available[id] === true`; then every other available id in `defaultOrder` order. Nothing available is ever lost (translate no longer needs pinning to be reachable).
- `quick(line)`: `line[0]` or "" (the first entry of `tools` that is available here: default emoji; in a URL field without emoji, the next one).
- `withQuick(value, id)`: the `tools` value with `id` moved first, the rest kept in order, unknown ids dropped; an empty value expands `defaultOrder` first (for the settings page).
- `controls(line)`: `{ quick, end }` for the Typing bar: two or more tools: quick = line[0], end = "toggle"; exactly one: quick = "", end = that tool (password field: edit replaces ⋯); none: quick = "", end = "" (no toggle, no empty line).
- `mode(s)`: "typing" | "tools" | "panel", from `s = { panelOpen, blocked, latched, appSuggestions, hint, emptyField, predicts, deleting }`, first rule that matches:
  1. `blocked` (voice running, Chinese composing) or `deleting` (Backspace drag over the bar): "typing".
  2. `panelOpen` (Tools.openTool not "" and not "translate"): "panel".
  3. `latched` (⋯ tapped, or the split key held): "tools".
  4. `appSuggestions` (Android suggestions or autofill) or `hint` (dictionary hint): "typing".
  5. `emptyField` or `predicts === false` (a handler that never predicts here: the plain handler): "tools".
  6. otherwise "typing". A prediction list that is empty for a moment while typing never flips the bar (no flicker).
- `latchAfterKey(latched, keyType, characterKeyType)`: false after a character key, else unchanged ("the next character key returns to Typing at once"). In a field where rule 5 holds through `predicts === false` the line stays: there is nothing to return to (decision D3).
- `endIcon(mode, end)`: "icon-m-menu" style ⋯ for "toggle" in Typing; "icon-m-keyboard" in Tools and Panel (close); the tool's own icon for a single tool. Theme names only via `icon()`, with the existing "" for emoji.
- `slotWidth(count, width, height)`: `max(height, min(1.15 * height, width / count))`; the line scrolls (Flickable) when `count * slotWidth > width`. 160x160 / 180x160 in the design come out of the bar height on the phone.

Seams for later stages: `mode()` takes an object so stage 3 (`sliding`) and stage 4 (`chip`) add fields without new signatures.

## 2. ToolsBar.qml and the handler bars

New, in plugin/qml (add to `plugin/qmldir` and the install list in `plugin/CMakeLists.txt`):

- `ToolSlot.qml` (~70 lines, BackgroundItem): one tool: icon from `Tools.keyIcon(tool, lit, !enabled)`, emoji via `EmojiUtil.source`, the offer highlight moved from EmojiBarButton. On press it judges `Tools.tapCounts(true, Clock.now() - layout.lastCharacterPress)` (the press starting on a MouseArea is the "touch starts on the control" rule); a tap that does not count does nothing. Signals `activated(bool held)` and `offerTaken()`; long press honours `layout.longPressDelay`.
- `ToolsBar.qml` (~200 lines, Item, `anchors.fill` of the TopItem, z 1): inputs `layout`, `handler`, `emptyField`, `predicts`, `appSuggestions`, `hint`, `deleting`, `offer`; outputs `mode`, `reserved` (width the quick slot and end control take in Typing), `typingOpacity` (1 in Typing, 0 otherwise, animated 120 ms). Typing: quick ToolSlot then end control at the right end. Tools/Panel: a horizontal ListView of ToolSlots (`Tools.line`), lit = `layout.openTool`, then the end control (⌨: Tools clears `layout.toolsLatched`; Panel closes the open panel through `layout.runTool(openTool)`). A tap on any tool calls `layout.runTool(tool)` and clears the latch (the panel then gives "panel"). The emoticon offer shows on the quick slot whatever tool it is: tap takes it (`handler.replaceEmoticon()`), hold runs the tool (as the emoji button did).
- The left-handed option: the quick slot and end control follow `added-keys-side` (`KeySettings.keysLeft`): on the left, mirrored, when it says left (decision D6).

Handler bars (`topItem` of ParrotfishHandler, ParrotfishCjkHandler, ParrotfishPlainHandler):

- Remove EmojiBarButton, TranslateBarButton, and the bar copies of ClipboardBarButton and EditBarButton. Delete `EmojiBarButton.qml` and `TranslateBarButton.qml` (their availability rules are already in the layout's map; `!MInputMethodQuick.hiddenText` is covered by `_fieldKind.password`, confirm in Task 3). ClipboardBarButton and EditBarButton stay for split's middle column only; drop their `toolRowOn` clause.
- Add `ToolsBar { id: toolsBar }` with: Latin `emptyField: inputHandler._emptyField`, `predicts: true`, `appSuggestions: inputHandler.showApplicationSuggestions`, `hint: hintArea.visible`, `deleting: deleteBar.covering`, `blocked` from the layout's `toolsBlocked`; Plain `predicts: false`, `appSuggestions: suggestionModel.count > 0`, empty field from `plain.field`; CJK `predicts: true`, `emptyField` from its field and `!engine.composing`, the GridButton to the left of `reserved`.
- Re-anchor `DeleteBar`, `BarHint`, `HorizontalPredictionListView` (and CJK `candidateList`, `gridButton`): `anchors.right: parent.right; anchors.rightMargin: toolsBar.reserved` instead of `translateButton.left`/`gridButton.left`; predictions and hint get `opacity: toolsBar.typingOpacity` and `enabled: opacity > 0`. DeleteBar keeps z 3 above the line.
- Voice overlay (z 2) still covers the bar; `blocked` forces Typing under it, so its cancel button keeps working.
- Pinyin `barBottom`: unchanged meaning (where the bar ends), now `splitActive ? 0 : Theme.itemSizeSmall`; the CandidateGrid fallback chain in ParrotfishCjkHandler.qml stays.

## 3. Layout (layouts/parrotfish/ParrotfishKeyboard.qml)

- Remove: `import "tools"`, the `ToolHeader {}` block and its Connections, `toolRowOn`, `toolRowHeight`, `barHosted`, `toolRowConfig`, `onToolRowOnChanged`, `onToolRowHeightChanged`, the `toolRowOn` in `on_KeyRowsChanged`. `useTopItem: !splitActive`. `barBottom: splitActive ? 0 : Theme.itemSizeSmall`.
- Rename `toolsPinned` to `toolsLine: Tools.line(toolsConfig.value, {...})` with the same availability map; add `translate`'s `translateSession` check there.
- New layout API for the bars and the split key: `property bool toolsLatched`, `property double lastCharacterPress`, `readonly property string openTool: Tools.openTool(...)`, `runTool(tool, held)` (translate no longer needs pinning: `toolsLine.indexOf("translate") >= 0`). One `Connections` on `keyboard` (only while `layoutInUse`): `onLastPressedKeyChanged` stamps `lastCharacterPress` and applies `Tools.latchAfterKey`. The latch also clears on focus change and when the keyboard hides.
- `_scaleKeyHeight()`: pass only `strip` as the last argument of `KeySettings.keyHeight` (no tool row). `keysettings.js`: rename parameter `toolRow` to `extra` and fix the comment; the math is unchanged, so the strip keeps its 80% floor and the bar alone never squeezes landscape keys.
- `TranslateStrip { layout: parrotfishLayout }` becomes the first own child (above the number row), under Jolla's bar; its comment updated. Panels keep replacing the rows (`_rowsShown`); nothing else moves.
- `row.blocked`/`row.exempt` go: the strip no longer blocks tools. Emoji taps never close the strip (panelsClosedBy already); clipboard and edit close it, as today.
- Delete `layouts/parrotfish/tools/` (ToolHeader.qml, ToolRow.qml, ToolKey.qml). `toolKey` stays in the handlers' `_keyClick` (EditKey and EditPanel use it).

## 4. Split landscape (EmojiButtonKey)

Decision D1: tap = emoji (or the offer), as now; **hold sets `layout.toolsLatched = true` and the middle column shows the tool line vertically** (a vertical ToolsBar mode, `orientation: ListView.Vertical`) with ⌨ at its foot; a plain tap picks. Not a pop-up grid of keys in stage 1: cells over the key rows would have to be Jolla keys found by `keyAt` with the ToolRow touch tracking, the same unproven touch path as stage 3's slide. The middle column is a Silica area where bar buttons already work, and it reuses the state rules. Hold-slide comes with stage 3. Drop `toolRowOn !== true` from `active`. The column's Clipboard and Edit buttons stay (hidden while the line shows).

## 5. Settings and dconf

- `tool-row`: retired by ignoring it (decision D2): never read, never written, nothing to migrate (it only switched the row on; the smart bar replaces both modes). `tools` is untouched: order kept, first entry = quick slot. A stale `tool-row` value in dconf is harmless; no %post script touches user dconf.
- `plugin/src/keyboardinfo.cpp`: drop "tool-row" from `settingKeys()` (diagnostics).
- `settings/ParrotfishLayout.qml`: remove the Tool row switch. Add a **Quick tool** ComboBox (Emoji, Clipboard history, Text editing keys, Voice typing, Translation) showing `Tools.quick(Tools.line(value, all))` and writing `Tools.withQuick(value, id)` (decision D4). Clipboard history text: "A tool in the bar shows...".

## 6. Stray-tap guard

Same rule as the row: `Tools.tapCounts(startedOnControl, msSinceCharacter)`, 200 ms quiet. `lastCharacterPress` moves from ToolRow to the layout so the bar, the split key and the middle column share it. The toggle, quick slot, line slots and end control all use ToolSlot's press check.

## 7. Tests first (by file)

tests/settings/tst_settings.qml
- `test_toolsLine`: order kept, unknown/duplicate/"more" dropped, unpinned available tools appended, nothing available gives [].
- `test_toolsQuick` and `test_toolsWithQuick`: first available; move to front keeps the rest; empty value expands the default.
- `test_toolsControls`: two or more: quick + toggle; one: single tool as end; none: nothing.
- `test_toolsMode`: one case per rule in section 1, in priority order (blocked over panel, panel over latched, app suggestions and hint over auto, empty field, predicts false, typing).
- `test_toolsLatchAfterKey`: character clears, Shift/Backspace keep.
- `test_toolsSlotWidth`: square floor, 1.15 cap, scrolling count.
- `test_quickToolChoice`: the combo writes `tools` with the id first; `test_noToolRowSwitch`: the switch is gone.
- Convert: `test_keyHeightToolRow` to `test_keyHeightStrip` (same numbers, the argument is the strip); remove `test_toolsRowHeight`, `test_toolsPlace`, `test_toolRowSwitch`, `test_toolsPinned` (replaced); `test_diagnostics`: `\ntools -\n` instead of `\ntool-row -\n`.

tests/qml/tst_panels.qml (ToolsBar with a fake layout and handler)
- `test_barTypingControls`: quick slot and ⋯ at the right end, `reserved` = their width.
- `test_barToggleShowsLine`, `test_barNextCharacterReturns`, `test_barAutoLineEmptyField`, `test_barAutoLineNoPrediction`, `test_barAppSuggestionsWin` (⋯ still there), `test_barHintWins`.
- `test_barPasswordSingleTool` (edit replaces ⋯, no quick), `test_barNoToolsNoToggle`.
- `test_barEmoticonOffer` (quick slot shows it, tap takes it, hold runs the tool).
- `test_barPanelClose` (lit tool, ⌨ closes the panel), `test_barStripOpen` (translate lit, emoji still enabled).
- `test_barTapAfterCharacterRefused` (200 ms), `test_barLineScrolls`, `test_barNoHeightChange` (height constant in every mode).
- `test_splitKeyHoldLatches` (EmojiButtonKey hold sets the latch; tap opens emoji).
- Source checks of ParrotfishKeyboard.qml: replace `test_layoutPutsToolHeaderFirst` and `test_layoutHostsTranslateTool` with `test_layoutHasNoToolRow` (no ToolHeader, no `tool-row`, `useTopItem: !splitActive`, strip first own child, `_scaleKeyHeight` passes the strip only).
- Remove: every ToolRow/ToolKey/ToolHeader test (`test_toolRow*`, `test_toolKey*`, `test_toolHeader*`, `test_emojiKeyLeavesForToolRow`) and the `toolRow`/`toolHeader` helpers; keep `toolKeys` only if the edit tests still need it.

tests/qml/tst_strip.qml: drop `toolRowOn()`; `test_stripFirstChild` checks the strip is `children[0]`; remove `test_landscapeWithToolRowAndStrip` and `test_translateButtonWithToolRow`; `test_translateToolOpensStrip` runs through `runTool` with `toolsLine` (no pinning needed); `test_stripHidesEditAndClipboardButtons` stays for the split column buttons.

tests/qml/tst_nopack.qml: `test_translateToolHiddenWithoutPack` without `tool-row`, on `toolsLine`; `test_buttonHidden` becomes "no translate slot in the line without a pack".

tests/qml/tst_handler.qml: `test_barButtonsLeaveForToolRow` and `test_emojiButtonAllowed` become ToolsBar-in-bar checks; `test_editButton` drops the tool row case; `test_editButtonInTheBars` checks EditBarButton only in the middle column and the suggestions end at `toolsBar.reserved`; the five `test_translateButton*` use the translate slot in the line (opens/closes, password hidden, layout refuses, hidden during voice, plain handler).

tests/qml/tst_cjkhandler.qml: `test_gridUnderTheBar` comment and second layout without a tool row; new `test_barBlockedWhileComposing`.

Also run: `tools/qt56-scan.sh`, `tests/qml/seam-scan.sh`, the full ctest set.

## 8. Tasks

### Task 1: State rules in tools.js
Files: plugin/qml/tools.js, tests/settings/tst_settings.qml. Tests: section 7 tst_settings list (rules only). Keep `pinned`, `rowHeight` and `place` until Task 3 so the build stays green; remove them there.
Commit: `feat(plugin): add the smart bar state rules`

### Task 2: ToolSlot and ToolsBar
Files: plugin/qml/ToolSlot.qml, plugin/qml/ToolsBar.qml, plugin/qmldir, plugin/CMakeLists.txt, tests/qml/tst_panels.qml (bar tests on a fake layout). Not yet used by a handler.
Commit: `feat(plugin): add the smart bar with quick slot, toggle and tool line`

### Task 3: Remove the tool row from the layout
Files: layouts/parrotfish/ParrotfishKeyboard.qml, plugin/qml/keysettings.js, layouts/parrotfish/tools/ (deleted), plugin/qml/tools.js (old functions removed), tests tst_panels (source checks, row tests removed), tst_strip, tst_nopack, tst_settings (keyHeight).
Commit: `refactor(layout): replace the tool row with the smart bar state`

### Task 4: Smart bar in the handler bars
Files: handler/ParrotfishHandler.qml, ParrotfishCjkHandler.qml, ParrotfishPlainHandler.qml, plugin/qml/ClipboardBarButton.qml, EditBarButton.qml, EmojiBarButton.qml and TranslateBarButton.qml (deleted), plugin/qmldir, plugin/CMakeLists.txt, tests tst_handler, tst_cjkhandler, tst_nopack, tst_strip.
Commit: `feat(handler): put the tools in the suggestion bar`

### Task 5: Split landscape tools
Files: layouts/parrotfish/emoji/EmojiButtonKey.qml, plugin/qml/ToolsBar.qml (vertical form), plugin/qml/MiddleColumn.qml, the three handlers' `verticalItem`, tst_panels.
Commit: `feat(layout): open the tools from the split emoji key`

### Task 6: Settings, diagnostics, docs, version
Files: settings/ParrotfishLayout.qml, plugin/src/keyboardinfo.cpp, tests/settings/tst_settings.qml, CHANGELOG.md (1.6.2.3 entry: the smart bar, the tool row gone, the quick tool), README.md (line 34 text), rpm/parrotfish-keyboard.spec (Version 1.6.2.3).
Commits: `feat(settings): replace the tool row switch with the quick tool` and `build(rpm): bump the test build to 1.6.2.3`

Each task: tests first and failing, then the code, then qt56-scan, seam-scan and ctest green, then review.

## 9. Device checks for the owner (1.6.2.3)

1. Portrait, Messages: Typing shows words, quick 🙂 and ⋯; ⋯ shows the line; the next letter returns; the keys never move.
2. An empty field and a browser URL field: the line shows by itself; in the URL field it stays while typing.
3. A password field: only the edit tool, in the ⋯ place; no empty line.
4. An Android app with autofill: its suggestions show, no line on top; ⋯ still works.
5. Emoticon `:)` then the quick slot: it becomes 😊-style emoji; hold opens the emoji panel.
6. Each panel (emoji, clipboard, edit, voice): opens from the line, ⌨ closes it, one panel at a time.
7. Translation: from the line; emoji still works while the strip is open; clipboard and edit close it.
8. Landscape full width: keys as tall as without the row; with the strip only the strip lowers them.
9. Split landscape: tap the emoji key, hold it for the tools in the middle column.
10. Pinyin: the candidate grid starts right under the bar.
11. Fast typing near the bar: no tool opens by accident (200 ms rule).
12. Settings: Quick tool set to Clipboard, the quick slot follows; upgrade from 1.6.2.2 with the tool row on: no row, `tools` order kept.

## 10. Risks

- Jolla's paste handler owns the bar in some fields: no tools there (as the design accepts). Check which fields on the device.
- Backspace-drag overlay and dictionary hint were anchored to the translate button: re-anchored to `reserved`; the drag must still cover the line.
- Pinyin `barBottom` changes when the row goes: tested in tst_cjkhandler and on the device.
- Voice overlay covers the bar: `blocked` keeps Typing under it; its cancel button stays on top.
- Auto line in an empty field hides the dictionary hint: the hint wins (rule 4).
- Bar slots are MouseAreas, not Jolla keys: a second finger during fast typing gets no synthesized mouse press (good), but a slide from a key into the bar must not tap; covered by the 200 ms rule and device check 11.
- The tool line can scroll with five tools plus ⌨ on narrow screens; check on the phone.
- Losing the "hide a tool" ability (unpinned tools are appended, D5); revisit if the owner wants it back.

## Decisions

- D1: split uses the middle column for the tool line on hold, no pop-up grid in stage 1.
- D2: `tool-row` ignored, never read or written; no migration code.
- D3: in fields that never predict (plain handler) the auto line stays while typing.
- D4: a Quick tool combo on the Layout page writes `tools` (first entry).
- D5: the line is `tools` order plus every other available tool, so translate needs no pinning and nothing is lost.
- D6: quick slot and end control follow the added-keys side.
- D7: EmojiBarButton.qml and TranslateBarButton.qml are deleted; ClipboardBarButton and EditBarButton remain for split's middle column.
- D8: a panel open shows the line with the open tool lit, ⌨ closes the panel.

## Controller rulings (binding, they override the decisions above)

- S1 replaces D5: the design says `tools` keeps order and pinning. The tool line shows only the entries of `tools`, in that order. When `tools` is unset, `defaultOrder` (every tool, translate included) is used. Tools not in a set `tools` value are hidden. The quick slot is the first entry.
- S2: D1, D2, D3, D4, D6, D7 and D8 are accepted as written. The dictionary hint wins over the automatic tool line in empty fields, so "Add a language" stays visible.
- S3: the test package for stage 1 is 1.6.2.4 (1.6.2.3 is already the strip-editing package on translate-test). Wherever this plan says 1.6.2.3 for stage 1, read 1.6.2.4. The plan base is translate-test b4b3bf4, not c8506ca.

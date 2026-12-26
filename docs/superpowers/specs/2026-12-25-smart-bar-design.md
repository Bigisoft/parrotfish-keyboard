<!--
SPDX-FileCopyrightText: 2026 ccontino84
SPDX-License-Identifier: LGPL-2.1-or-later
-->

# Smart bar (owner approved 2026-12-25, build stage by stage)

Remove the tool row entirely. Tools live inside the suggestion bar; the bar never changes height; keys never move.

## States
- Typing: `[ word word word | quick | ⋯ ]` 160 px. quick = first entry of dconf `tools` (default emoji; also shows the emoticon offer). ⋯ = toggle. Both ~160x160 px (10 mm).
- Tools: (tap ⋯, or automatically when the field is empty or has no prediction, e.g. URL fields) `[ 🙂 📋 ✎ 🎤 ⇄ | ⌨ ]` same height, slots ~180x160. The next character key returns to Typing at once. More than five tools: the line scrolls.
- Panel open (emoji/clipboard/edit/voice replace the key rows): ⋯ becomes ⌨ (close).
- Translate open: the bar stays for suggestions, the strip becomes two rows: `[ source text ... OK ]` and `[ EN ⇄ DE | translation ... ✕ ]` (140 px each, landscape one row). Emoji in the bar is never blocked by the strip.
- Expert path: press ⋯, slide along the bar, release on a tool.
- Context chips in the first suggestion slot, never over app suggestions/autofill: `📋 "copied text…"` for ~30 s after a copy; `Cut Copy Paste All` while text is selected.
- Transitions: 120 ms crossfade, no height animation.
- Landscape: same bar; only the strip counts against the 3/4 cap (no 80% key squeeze from the row).
- Split landscape (no bar): the existing split emoji key becomes the tools key: tap = emoji, hold-slide opens a small grid.
- Password fields: only allowed tools (edit); if only one, it replaces ⋯ directly. No empty row.
- Android app suggestions and autofill always win: no auto tool line, no chips over them; ⋯ stays.
- Discovery: tool line shows in every empty field; a bar hint for the slide on the first few uses.
- Settings: `tools` keeps order and pinning, first entry = quick slot; `tool-row` retired (migrate cleanly); left-handed side option follows the existing added-keys side.
- Accessibility: every action has a plain-tap route, targets >= 10 mm, honour the long-press delay, theme colours.
- Stray-tap guard: keep the row's rule (200 ms quiet after a character, touch must start on the control; reuse Tools.tapCounts).

## Stages (each one a test package for the owner)
1. Toggle and in-place tool line; tool row, ToolHeader.qml (and probably ToolRow/ToolKey except split) removed.
2. Two-row translate strip (after the strip-editing work lands; build on it).
3. Slide shortcut (risk: Silica bar items may not keep the touch after press; prove it first).
4. Context chips (risk: clipboard signals inside Android apps unverified).

## Files (from the fable study)
New plugin/qml/ToolsBar.qml (~250 lines) and a chips component (~120); the three handler bars in handler/ (ParrotfishHandler, ParrotfishCjkHandler, ParrotfishPlainHandler TopItem); layouts/parrotfish/ParrotfishKeyboard.qml (drop ToolHeader, row height, row blocking, barHosted/useTopItem); layouts/parrotfish/translate/TranslateStrip.qml (two-row form); layouts/parrotfish/emoji/EmojiButtonKey.qml (split tools key); plugin/qml/tools.js (state rules as pure functions); plugin/qml/keysettings.js (cap); settings/ParrotfishLayout.qml; the four *BarButton.qml (drop toolRowOn hiding); CHANGELOG, README.
Tests: tests/qml/tst_panels.qml (ToolRow tests -> ToolsBar tests; source-text assertions about useTopItem and "strip under the tool row"), tst_strip, tst_handler, tst_cjkhandler, tst_nopack, tests/settings/tst_settings; new ToolsBar tests (toggle, auto-show on empty field, next char returns, emoticon offer, strip-open, password, app suggestions win).

## Risks
Jolla's own paste handler owns the bar in some fields (no tools there); Backspace-drag overlay and bar hint are anchored to the translate button (re-anchor); Pinyin candidates use barBottom (changes when the row goes); voice overlay covers the bar (existing cancel button).

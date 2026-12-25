<!--
SPDX-FileCopyrightText: 2026 ccontino84
SPDX-License-Identifier: LGPL-2.1-or-later
-->

# Smart Bar Stage 2 Plan: the two-row translation strip

**Goal:** the open translation strip takes two rows in portrait instead of three, and the tools stay reachable in every split landscape field.

**Design:** smart-bar-design.md, "Translate open": the bar stays for suggestions, the strip becomes `[ source text ... OK ]` and `[ EN <-> DE | translation ... X ]`, landscape one row.

**Base:** `smart-bar` d58ce99 (1.6.2.4, accepted by the owner on the phone). Test package 1.6.2.5.

## Task A: the two rows (branch smart-bar-stage2)

Files: layouts/parrotfish/translate/TranslateStrip.qml, layouts/parrotfish/ParrotfishKeyboard.qml (stripHeight and its comments), tests/qml/tst_strip.qml, CHANGELOG.md, README.md if it describes the strip, rpm/parrotfish-keyboard.spec (version), tests/ci (restart guard).

1. Portrait, row 1: the source text with OK at its right end. Row 2: From, swap and To as upper-case codes, the translation (or the busy indicator, or the message), X at the right end. Each row is `Theme.itemSizeExtraSmall`; `stripHeight` is two rows. The keys move up by one row less than before; the bar does not change.
2. Landscape: one row, unchanged in order and size. The landscape height cap is unchanged.
3. Copy, Cut, Paste and Select all in portrait take row 2 up to X, over the languages and the translation, with their full labels, and give it back when the selection ends or the edit does. In a third of a row they would be far under 10 mm. The live translation in the app's field goes on meanwhile. In landscape they stay in the languages' place.
4. A message that can be retried keeps its tap area, and it is never under an edit control. Two-line messages must fit between the languages and X, or elide.
5. All editing from 1.6.2.3 stays: tap to place the cursor, handles, edge scroll, double tap, long press, clipboard rules, a word in progress finished first. Handles have to stay inside row 1 and must not take taps meant for row 2.
6. The language picker still opens from the codes, in place of the key rows, with native and English names.
7. Privacy: the strip never opens in a password or hidden field, and closes without sending anything when the field becomes one. Keep or add tests for both.
8. An update still applies with only the keyboard service restarting: stage 2 adds no unit file, no D-Bus service and no login-time file. Add a small CI test that the spec's `%posttrans` restarts maliit-server for the main package and each language package.
9. Version 1.6.2.5 and its CHANGELOG entry (also one line for task B: the tools button in split landscape e-mail and address fields).

## Task B: tools in split fields without the emoji key (branch smart-bar-stage2-split)

Files: plugin/qml/ToolsBar.qml, plugin/qml/MiddleColumn.qml, the three handlers' verticalItem if needed, one property in layouts/parrotfish/ParrotfishKeyboard.qml, tests/qml/tst_panels.qml, tests/qml/tst_handler.qml.

1. The problem: in e-mail and address fields `emojiAllowed` is false, so split landscape has no emoji key and so no toggle. Once the line is dismissed, or while app suggestions show, translate and voice cannot be reached.
2. The fix: where the split has no emoji key, the middle column shows the toggle at its foot in Typing, in the place where the close control is while the line shows. One control in one place: menu icon opens, keyboard icon closes. The layout says whether the key is there (one property); ToolsBar does not look at content types.
3. With the emoji key present nothing changes: no toggle in the column.
4. The column's suggestions, hint, clipboard and edit buttons end above the toggle, never under it. Expose the taken length as the bar does with `reserved`.
5. Fewer than two tools (a password field): no toggle, as in the bar. Blocked (voice, composing): no toggle. A panel open: the column hides, as now.
6. The rules in tools.js stay as they are. Whether the line shows by itself in split empty fields is the owner's open choice: do not change it.

## After both

Merge B into smart-bar-stage2, Checks, one opus review of the whole stage, then the release dry run on smart-bar-stage2.

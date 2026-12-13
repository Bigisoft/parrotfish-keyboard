.pragma library
// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// The field's text as the handlers read it; `mim` is MInputMethodQuick.

// The longest text before the cursor kept as context.
var contextLength = 1000

// The text before the cursor ("" where the field doesn't report it).
function before(mim) {
    if (!mim.surroundingTextValid)
        return ""
    return beforeAt(mim.surroundingText, mim.cursorPosition)
}

// The context before position `pos` of `text`.
function beforeAt(text, pos) {
    return text.substring(Math.max(0, pos - contextLength), pos)
}

// The end of `text` kept as context.
function tail(text) {
    return text.slice(-contextLength)
}

// A drag from Backspace can read the field: its text reported, not hidden,
// nothing selected.
function draggable(mim) {
    return !mim.hiddenText && mim.surroundingTextValid && !mim.hasSelection
}

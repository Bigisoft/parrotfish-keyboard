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

// The field's text is reported and nothing is selected.
function readable(mim) {
    return mim.surroundingTextValid && !mim.hasSelection
}

// A drag from Backspace can read the field (and it isn't hidden).
function draggable(mim) {
    return !mim.hiddenText && readable(mim)
}

// An Android app's field (a guess): it reports only the text before the
// cursor, and no selection anchor (native apps report it).
function android(mim) {
    return mim.anchorPosition < 0 && mim.cursorPosition >= mim.surroundingText.length
}

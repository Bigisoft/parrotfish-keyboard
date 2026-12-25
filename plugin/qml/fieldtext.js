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

// Whether two texts before the cursor are the same. One near contextLength
// may be cut at its start: compared by the ends.
function sameEnd(a, b) {
    var near = contextLength - 100
    return a.length < near || b.length < near ? a === b : a.slice(-200) === b.slice(-200)
}

// Code points in `text` (a surrogate pair counts once): one Backspace each.
function codePoints(text) {
    return text.replace(/[\uDC00-\uDFFF]/g, "").length
}

// Whether `before`, the text before the cursor, may be a late report of
// the field while `expected` was typed: it ends as `expected` does with up
// to `maxLag` of its last characters still missing.
function laggingEnd(before, expected, maxLag) {
    var tail = before.slice(-20)
    for (var lag = 0; lag <= maxLag && lag <= expected.length; ++lag) {
        var state = expected.substring(0, expected.length - lag)
        if (tail.length > 0 ? state.slice(-tail.length) === tail : state === "")
            return true
    }
    return false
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

// An Android app's field that reports no text before the cursor (a terminal
// keeps none: it sends each commit on and empties its field).
function androidEmpty(mim) {
    return mim.surroundingTextValid && android(mim) && mim.cursorPosition === 0
}

// Catalan's punt volat: a · between two l is part of the word (col·legi);
// elsewhere it is a sign (Greek ano teleia).
function middleDotInWord(text, i) {
    return text.charAt(i) === "·" && /[lL]/.test(text.charAt(i - 1)) && /[lL]/.test(text.charAt(i + 1))
}

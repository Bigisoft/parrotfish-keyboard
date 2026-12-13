.pragma library
// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// The slide on the spacebar's numbers (SpaceCursor.qml). Distances are in
// letter-key widths, speeds in key widths a second.

// The slide starts after half a key sideways; then every half key is a
// character.
var startDistance = 0.5
var charDistance = 0.5

// Gain: one character per half key below `slowSpeed`, up to `maxGain` from
// `quickSpeed`.
var slowSpeed = 2
var quickSpeed = 8
var maxGain = 3

// Edge repeat: past an end of the spacebar the cursor goes on at the rate
// the finger brought, in characters a second within these bounds.
var minRate = 3
var maxRate = 12

// The finger's speed, smoothed over about 50 ms (touch events can come close
// together): `speed` was the last value; `moved` key widths in `ms`.
function smoothSpeed(speed, moved, ms) {
    if (ms <= 0)
        return speed
    return speed + (Math.abs(moved) * 1000 / ms - speed) * ms / (ms + 50)
}

// Characters per half key at `speed`.
function gain(speed) {
    return 1 + (maxGain - 1) * Math.max(0, Math.min(1, (speed - slowSpeed) / (quickSpeed - slowSpeed)))
}

// Whole characters in `pending` (towards zero; the rest waits).
function whole(pending) {
    return pending < 0 ? Math.ceil(pending) : Math.floor(pending)
}

// The edge repeat's rate for a finger arriving at `speed`, and the ms
// between its characters.
function edgeRate(speed) {
    return Math.max(minRate, Math.min(maxRate, speed / charDistance * gain(speed)))
}
function edgeInterval(speed) {
    return 1000 / edgeRate(speed)
}

// The characters of `text` as the editor's cursor steps through them, never
// more: a code point with the marks, joiners, modifiers and flag halves that
// follow it counts once (counting fewer only stops the cursor short of the
// end). Marks of scripts other than Latin, Greek and Cyrillic are not known
// here.
function characters(text) {
    var count = 0
    var regional = false   // the last character was a flag half
    for (var i = 0; i < text.length; ++i) {
        var c = text.charCodeAt(i)
        var previous = i > 0 ? text.charCodeAt(i - 1) : 0
        var next = i + 1 < text.length ? text.charCodeAt(i + 1) : 0
        if ((c >= 0xDC00 && c <= 0xDFFF)                     // second half of a pair
                || (c >= 0x0300 && c <= 0x036F) || (c >= 0x1AB0 && c <= 0x1AFF)
                || (c >= 0x1DC0 && c <= 0x1DFF) || (c >= 0x20D0 && c <= 0x20FF)
                || (c >= 0xFE20 && c <= 0xFE2F)               // combining marks
                || (c >= 0xFE00 && c <= 0xFE0F)               // variation selectors
                || c === 0x200D || previous === 0x200D        // joiner, and what it joins
                || (c === 0x0A && previous === 0x0D)          // \r\n
                || c === 0xDB40                               // tags (region flags)
                || (c === 0xD83C && next >= 0xDFFB && next <= 0xDFFF))   // skin tones
            continue
        var flagHalf = c === 0xD83C && next >= 0xDDE6 && next <= 0xDDFF
        if (flagHalf && regional) {
            regional = false
            continue
        }
        regional = flagHalf
        ++count
    }
    return count
}

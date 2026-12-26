.pragma library
// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// The layout settings that the keyboard and the settings pages read alike;
// the values are dconf's, as ConfigurationValue gives them.

// The sticky key (sticky: true, false).
function stickyOn(value) {
    return value !== false && String(value) !== "false"
}

// The language keys: "full", "single" or "" (language-keys: true, "single",
// false; unset: the Single key while the sticky key is on).
function languageKeys(value, sticky) {
    var v = value === undefined || value === null ? "" : String(value)
    if (v === "")
        return sticky ? "single" : ""
    return v === "true" ? "full" : v === "single" ? "single" : ""
}

// The number row in this orientation (number-row, number-row-landscape:
// true, false; unset: on). Off in landscape: the digits stay behind ?123
// when the phone is turned.
function numberRowOn(value, landscapeValue, portrait) {
    if (value === false || String(value) === "false")
        return false
    return portrait || landscapeValue !== false && String(landscapeValue) !== "false"
}

// The sticky key and the language keys on the left (added-keys-side); until
// it is chosen, where 1.6.0 had a key that was on (sticky-side, language-keys-side).
function keysLeft(side, sticky, languageKeysValue, oldStickySide, oldLanguageSide) {
    var s = String(side)
    if (s === "left" || s === "right")
        return s === "left"
    return sticky && String(oldStickySide) === "left"
           || String(languageKeysValue) === "true" && String(oldLanguageSide) === "left"
}

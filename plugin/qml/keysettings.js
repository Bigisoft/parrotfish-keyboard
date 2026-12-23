.pragma library
// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// The layout settings that the keyboard and the settings pages read alike;
// the values are dconf's, as ConfigurationValue gives them.

// Jolla's own layouts among the enabled ones (enabled_layouts), for going
// back to them: English first when no letters are left (only emoji), as
// Jolla's Keyboards page requires.
function stockLayouts(enabled) {
    var out = [], letters = false
    for (var i = 0; enabled && i < enabled.length; ++i) {
        var name = String(enabled[i])
        if (name.indexOf("parrotfish") === 0)
            continue
        out.push(name)
        if (name !== "emojis.qml")
            letters = true
    }
    if (!letters)
        out.unshift("en.qml")
    return out
}

// The layout to use among `stock`: `current` if it is one of them (and not
// emoji), else the first with letters.
function stockActive(stock, current) {
    if (current !== "emojis.qml" && stock.indexOf(current) >= 0)
        return current
    for (var i = 0; i < stock.length; ++i)
        if (stock[i] !== "emojis.qml")
            return stock[i]
    return "en.qml"
}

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

// The row height: Jolla's (`jolla`) times `percent`. Taller than Jolla's in
// landscape, the keyboard (`rows` rows and, unless split, the bar above them,
// `bar`) stays within three quarters of the screen's short side; the cap
// never makes a row lower than Jolla's.
function keyHeight(jolla, percent, portrait, screenShort, bar, rows) {
    var h = Math.round(jolla * percent / 100)
    if (portrait || percent <= 100)
        return h
    var cap = Math.floor((0.75 * screenShort - bar) / rows)
    return Math.max(jolla, Math.min(h, cap))
}

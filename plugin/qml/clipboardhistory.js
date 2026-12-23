.pragma library
// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// The clipboard history: the texts copied while the keyboard runs, newest
// first, each once. Only in memory (never written anywhere, gone when the
// keyboard restarts), ten at most, each for an hour. One list for every
// layout and handler (a library: one copy in the keyboard).

var limit = 10
var keepMs = 60 * 60 * 1000
var _items = []   // newest first: [{ text, time }]

// A text copied at `now` (ms): first, once. Empty or blank texts aren't kept.
function add(text, now) {
    if (typeof text !== "string" || text.replace(/\s/g, "") === "")
        return false
    remove(text)
    _items.unshift({ "text": text, "time": now })
    if (_items.length > limit)
        _items = _items.slice(0, limit)
    return true
}

// The texts kept at `now`, newest first.
function texts(now) {
    _items = _items.filter(function(item) { return now - item.time < keepMs })
    return _items.map(function(item) { return item.text })
}

function remove(text) {
    _items = _items.filter(function(item) { return item.text !== text })
}

function clear() {
    _items = []
}

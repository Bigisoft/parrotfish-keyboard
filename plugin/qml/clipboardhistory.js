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
var maxLength = 10000
var _items = []   // newest first: [{ text, time }]

// A text copied at `now` (ms): first, once. Empty, blank and very long
// texts aren't kept.
function add(text, now) {
    prune(now)
    if (typeof text !== "string" || text.length > maxLength || text.replace(/\s/g, "") === "")
        return false
    remove(text)
    _items.unshift({ "text": text, "time": now })
    if (_items.length > limit)
        _items = _items.slice(0, limit)
    return true
}

// Drops the texts older than an hour at `now`.
function prune(now) {
    _items = _items.filter(function(item) { return now - item.time < keepMs })
}

// The texts kept at `now`, newest first.
function texts(now) {
    prune(now)
    return _items.map(function(item) { return item.text })
}

// The texts kept at `now` with their age in whole minutes, newest first:
// [{ text, minutes }].
function entries(now) {
    prune(now)
    return _items.map(function(item) {
        return { "text": item.text, "minutes": Math.floor((now - item.time) / 60000) }
    })
}

// The panel's pages for `count` texts, `perPage` on each: at least one.
function pages(count, perPage) {
    return Math.max(1, Math.ceil(count / Math.max(1, perPage)))
}

// `page` within the pages there are.
function clampPage(page, count, perPage) {
    return Math.max(0, Math.min(page, pages(count, perPage) - 1))
}

function remove(text) {
    _items = _items.filter(function(item) { return item.text !== text })
}

// Drops each of `texts` (an array) that is kept.
function removeAll(texts) {
    _items = _items.filter(function(item) { return texts.indexOf(item.text) < 0 })
}

// The panel's ticks: arrays of texts (each text is kept once), a new one
// on each change.
function ticked(list, text) {
    return list.indexOf(text) >= 0
}

function toggle(list, text) {
    return ticked(list, text) ? list.filter(function(t) { return t !== text }) : list.concat([text])
}

// The ticks of `list` whose text is still in `texts`.
function keep(list, texts) {
    return list.filter(function(t) { return texts.indexOf(t) >= 0 })
}

function clear() {
    _items = []
}

.pragma library
// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// The tool row's rules (layouts/parrotfish/tools/): which tools it shows,
// where their keys go, when a tap counts. The settings pages read them too.

// Translation is not among the default ones: its key comes only when
// pinned (the tools setting); otherwise its button stays in the bar.
var defaultPinned = "emoji clipboard edit voice"
var ids = ["emoji", "clipboard", "edit", "voice", "translate", "more"]
// A tool tap this soon after a character key is a stray hit while typing.
var tapQuietMs = 200

// The theme icon of a tool; "" for emoji (drawn with EmojiUtil).
function icon(id) {
    switch (id) {
    case "clipboard": return "icon-m-clipboard"
    case "edit": return "icon-m-text-input"
    case "voice": return "icon-m-mic"
    case "translate": return "icon-m-language-choice"
    case "more": return "icon-m-menu"
    }
    return ""
}

// The icon a key shows: the keyboard while its panel is open (`lit`), a
// tap closes it; its own while `blocked` (voice running), as it can't be
// tapped then. "" for emoji: drawn with EmojiUtil.
function keyIcon(id, lit, blocked) {
    return lit && !blocked ? "icon-m-keyboard" : icon(id)
}

// The tools of the row, in order: `value` (tools, space separated; empty:
// defaultPinned) without unknown ids, duplicates and those whose
// `available[id]` isn't true; the menu key ("more") last when `menuOn`.
function pinned(value, available, menuOn) {
    var names = typeof value === "string" && value.replace(/\s/g, "") !== "" ? value : defaultPinned
    var parts = names.split(/\s+/), out = []
    for (var i = 0; i < parts.length; ++i) {
        var id = parts[i]
        if (id === "more" || ids.indexOf(id) < 0 || out.indexOf(id) >= 0)
            continue
        if (available && available[id] === true)
            out.push(id)
    }
    if (menuOn)
        out.push("more")
    return out
}

// As tall as the bar.
function rowHeight(itemSizeSmall) {
    return Math.round(itemSizeSmall)
}

// `count` keys across `width`: [{ x, width }]. With a `gap` (split's middle
// strip) the keys go into the two halves, the fuller one left, each half's
// keys as wide as the fuller half's and centred in it.
function place(count, width, gap) {
    var out = []
    if (count <= 0)
        return out
    if (!(gap > 0)) {
        for (var i = 0; i < count; ++i)
            out.push({ "x": i * width / count, "width": width / count })
        return out
    }
    var side = (width - gap) / 2
    var left = Math.ceil(count / 2), right = count - left
    var w = side / Math.max(left, right, 1)
    for (var j = 0; j < count; ++j) {
        var onRight = j >= left
        var n = onRight ? right : left
        var start = (onRight ? side + gap : 0) + (side - n * w) / 2
        out.push({ "x": start + (onRight ? j - left : j) * w, "width": w })
    }
    return out
}

// A tool tap counts if the touch started on its key and no character key
// was pressed in the last tapQuietMs (`msSinceCharacter`; none: negative).
function tapCounts(startedOnKey, msSinceCharacter) {
    return startedOnKey === true && !(msSinceCharacter >= 0 && msSinceCharacter < tapQuietMs)
}

// The tool whose panel is open, or "". Voice first: while it runs no other
// panel is meant to be open. The translation strip (`translateOpen`) last:
// the emoji panel may be open under it.
function openTool(emojiView, clipboardView, voiceView, editView, translateOpen) {
    return voiceView ? "voice" : emojiView ? "emoji" : clipboardView ? "clipboard" : editView ? "edit"
         : translateOpen === true ? "translate" : ""
}

// The layout's panels that close as `opened` ("emoji", "clipboard",
// "edit", "voice", "translate") opens: one panel at a time. Voice is never
// among them, the handler ends it. The translation strip ("translate")
// closes the panels and is closed by the clipboard and editing panels;
// the emoji panel and voice leave it open (an emoji goes into the strip).
function panelsClosedBy(opened) {
    var own = ["emoji", "clipboard", "edit"]
    if (opened === "translate")
        return own
    if (opened !== "voice" && own.indexOf(opened) < 0)
        return []
    var closed = own.filter(function(id) { return id !== opened })
    if (opened === "clipboard" || opened === "edit")
        closed.push("translate")
    return closed
}

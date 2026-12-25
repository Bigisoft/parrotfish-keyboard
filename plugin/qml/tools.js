.pragma library
// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// The rules of the tool row (layouts/parrotfish/tools/) and of the smart
// bar that replaces it: which tools show, where, when a tap counts. The
// settings pages read them too.

// Translation is not among the default ones: its key comes only when
// pinned (the tools setting); otherwise its button stays in the bar.
var defaultPinned = "emoji clipboard edit voice"
// The smart bar's tool line while the tools setting is unset: every tool.
var defaultOrder = "emoji clipboard edit voice translate"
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

// The known tools of `value` (space separated; blank or unset: defaultOrder),
// in order, without duplicates and the menu key.
function ordered(value) {
    var names = typeof value === "string" && value.replace(/\s/g, "") !== "" ? value : defaultOrder
    var parts = names.split(/\s+/), out = []
    for (var i = 0; i < parts.length; ++i) {
        var id = parts[i]
        if (id !== "more" && ids.indexOf(id) >= 0 && out.indexOf(id) < 0)
            out.push(id)
    }
    return out
}

// The smart bar's tool line: only the entries of `value`, in order, whose
// `available[id]` is true.
function line(value, available) {
    return ordered(value).filter(function(id) { return !!available && available[id] === true })
}

// The tool in the Typing bar's quick slot: the first of the line, or "".
function quick(toolLine) {
    return toolLine.length > 0 ? toolLine[0] : ""
}

// `value` with the tool `id` first, the rest kept in order (the settings'
// Quick tool).
function withQuick(value, id) {
    var names = ordered(value)
    if (id === "more" || ids.indexOf(id) < 0)
        return names.join(" ")
    return [id].concat(names.filter(function(name) { return name !== id })).join(" ")
}

// What ends the bar in Typing: the quick slot and the end control. Two or
// more tools: the first and the "toggle"; one: that tool in the toggle's
// place; none: nothing.
function controls(toolLine) {
    if (toolLine.length > 1)
        return { "quick": quick(toolLine), "end": "toggle" }
    return { "quick": "", "end": quick(toolLine) }
}

// What the smart bar shows: "typing", "tools" (the tool line) or "panel"
// (the tool line under an open panel). `s`: { panelOpen, blocked, latched,
// appSuggestions, hint, dismissed, emptyField, predicts, deleting, toggle }.
// The first rule that matches wins. `dismissed`: the automatic line (an
// empty field, a field that never predicts) closed by its end control,
// until the layout clears it. Without the toggle (one tool or none, see
// controls()) there is no tool line: never "tools". A prediction list empty
// for a moment changes nothing, so the bar doesn't flicker while typing.
function mode(s) {
    if (s.blocked || s.deleting)
        return "typing"
    if (s.panelOpen)
        return "panel"
    if (s.latched && s.toggle)
        return "tools"
    if (s.appSuggestions || s.hint)
        return "typing"
    if (s.dismissed)
        return "typing"
    return s.toggle && (s.emptyField || s.predicts === false) ? "tools" : "typing"
}

// The tool line stays latched until the next character key.
function latchAfterKey(latched, keyType, characterKeyType) {
    return keyType === characterKeyType ? false : latched
}

// The end control's theme icon: the keyboard (closes) outside Typing; in
// Typing the menu for the "toggle", else the single tool's own ("": emoji).
function endIcon(barMode, end) {
    if (end === "")
        return ""
    if (barMode !== "typing")
        return "icon-m-keyboard"
    return icon(end === "toggle" ? "more" : end)
}

// The width of each of `count` slots in a bar `width` by `height`: at least
// square, at most 1.15 wide; the line scrolls when they don't all fit.
function slotWidth(count, width, height) {
    return Math.max(height, Math.min(1.15 * height, width / count))
}

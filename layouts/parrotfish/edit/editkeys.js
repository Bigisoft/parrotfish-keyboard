.pragma library
// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// The text editing panel's rules (EditPanel.qml): the key events each
// action sends, when a key can be used, and what selecting does next.
// Android apps take no cursor keys (App Support passes on only Enter,
// Backspace and commits): there the cursor keys are off and Delete is a
// deleting commit.

// Qt's key codes and modifiers (Qt::Key, Qt::KeyboardModifier).
var keyLeft = 0x01000012, keyUp = 0x01000013, keyRight = 0x01000014, keyDown = 0x01000015
var keyHome = 0x01000010, keyEnd = 0x01000011, keyDelete = 0x01000007
var keyA = 0x41, keyC = 0x43, keyX = 0x58
var shift = 0x02000000, control = 0x04000000

// The actions that move the cursor: while selecting they carry Shift.
var moves = ["left", "right", "up", "down", "lineStart", "lineEnd", "textStart", "textEnd"]
// The actions an Android app can't take.
var cursorActions = moves.concat(["select", "selectAll", "copy", "cut"])

// Each move's key events, in order. Text start and end send the line's key
// after Ctrl's: a one-line TextInput takes no Ctrl+Home or Ctrl+End, and
// in a TextEdit the line's key changes nothing after them.
var _moveKeys = {
    "left": [[keyLeft, 0]], "right": [[keyRight, 0]], "up": [[keyUp, 0]], "down": [[keyDown, 0]],
    "lineStart": [[keyHome, 0]], "lineEnd": [[keyEnd, 0]],
    "textStart": [[keyHome, control], [keyHome, 0]], "textEnd": [[keyEnd, control], [keyEnd, 0]]
}
var _otherKeys = {
    "selectAll": [keyA, control], "copy": [keyC, control], "cut": [keyX, control], "delete": [keyDelete, 0]
}

function isMove(action) {
    return moves.indexOf(action) >= 0
}

// The key events of `action`: [{ key, modifiers }]; none for an action
// that sends no key (select, paste, unknown ones).
function keysFor(action, selecting) {
    var steps = _moveKeys[action]
    if (steps !== undefined) {
        var out = []
        for (var i = 0; i < steps.length; ++i)
            out.push({ "key": steps[i][0], "modifiers": steps[i][1] | (selecting ? shift : 0) })
        return out
    }
    var k = _otherKeys[action]
    if (k !== undefined)
        return [{ "key": k[0], "modifiers": k[1] }]
    return []
}

// What `action` sends in an Android app instead of keys: a deleting commit
// ({ text, start, length }: maliit's sendCommit arguments) for Delete,
// else null (nothing).
function androidCommit(action) {
    return action === "delete" ? { "text": "", "start": 0, "length": 1 } : null
}

// Whether the key of `action` can be used. `state`: { android,
// hasSelection (or one made from the panel), hidden (a password field),
// pasteEnabled }.
function enabled(action, state) {
    var s = state || {}
    if (cursorActions.indexOf(action) >= 0 && s.android === true)
        return false
    if (action === "copy" || action === "cut")
        return s.hasSelection === true && s.hidden !== true
    if (action === "paste")
        return s.pasteEnabled === true
    return true
}

// Selecting after `action`: Select turns it on and off; whatever uses or
// replaces the selection ends it; moving keeps it.
function selectingAfter(action, selecting) {
    if (action === "select")
        return !selecting
    if (["copy", "cut", "paste", "backspace", "delete", "space", "enter"].indexOf(action) >= 0)
        return false
    return selecting === true
}

// Whether a selection made from the panel stands after `action` (`made`:
// one stood before): Copy enables on it before the app reports it. A move
// while selecting or Select all makes one, any other move or an edit
// drops it, Select and Copy leave it.
function selectionAfter(action, selecting, made) {
    if (action === "selectAll")
        return true
    if (isMove(action))
        return selecting === true
    if (action === "select" || action === "copy")
        return made === true
    return false
}

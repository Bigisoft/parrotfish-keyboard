// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// Sends the text editing panel's actions to the field (editkeys.js): key
// events, or in an Android app (`android`), which takes no cursor keys,
// the deleting commit for Delete and nothing else.
import QtQuick 2.6
import com.meego.maliitquick 1.0
import "editkeys.js" as EditKeys

QtObject {
    id: sender

    property QtObject field: null   // MInputMethodQuick
    property bool android: false

    // false: nothing was sent.
    function send(action, selecting) {
        if (!field)
            return false
        if (android) {
            var c = EditKeys.androidCommit(action)
            if (c === null)
                return false
            field.sendCommit(c.text, c.start, c.length)
            return true
        }
        var keys = EditKeys.keysFor(action, selecting)
        for (var i = 0; i < keys.length; ++i)
            field.sendKey(keys[i].key, keys[i].modifiers, "", Maliit.KeyClick)
        return keys.length > 0
    }
}

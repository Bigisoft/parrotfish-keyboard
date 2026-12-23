// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// A key of the text editing panel: a Jolla key (found by the touch area's
// keyAt). triggered() on a tap; with `repeats`, also once the long press
// is felt and then every `repeatInterval` ms until the finger lifts. Not
// Jolla's own repeat, which calls only the handler. The handlers leave it
// alone (toolKey): it types nothing.
import QtQuick 2.6
import Sailfish.Silica 1.0
import com.jolla.keyboard 1.0
import "../../.."
import ".."

HoldKey {
    id: editKey

    property string action
    property bool repeats: false
    property int repeatInterval: 60
    property bool lit: false
    readonly property bool toolKey: true

    signal triggered()

    objectName: "edit-" + action
    holdable: repeats
    onTapped: triggered()
    // A long press felt after the panel hid or the key turned off (its
    // timer was running): nothing.
    onHeld: {
        if (!visible || !enabled)
            return
        triggered()
        repeater.start()
    }
    onPressedChanged: if (!pressed) repeater.stop()
    onEnabledChanged: if (!enabled) repeater.stop()
    onVisibleChanged: if (!visible) repeater.stop()

    Timer {
        id: repeater
        interval: editKey.repeatInterval
        repeat: true
        onTriggered: editKey.triggered()
    }

    // Select while it is on.
    Rectangle {
        anchors { fill: parent; margins: Theme.paddingSmall }
        radius: Theme.paddingSmall
        color: Theme.highlightBackgroundColor
        opacity: Theme.highlightBackgroundOpacity
        visible: editKey.lit
    }
}

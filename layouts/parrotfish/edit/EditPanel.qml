// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// The text editing panel, in place of a layout's rows: arrows, line and
// text start and end, Select (a sticky key: the moves select while it is
// on), Select all, Copy, Cut, Paste, Delete, and Jolla's own Backspace,
// Enter and space keys, which go through the handler as on the letters.
// Its rules are editkeys.js, its key events EditSender's. It knows nothing
// of the layout: state comes in through properties and goes out through
// signals. Its keys are Jolla's, so Jolla's touch area taps them as any key.
//
//   [ text start ] [  up  ] [ text end ] [ Select all ] [ Backspace ]
//   [    left    ] [Select] [  right   ] [    Copy    ] [    Cut    ]
//   [ line start ] [ down ] [ line end ] [   Paste    ] [           ]
//   [  keyboard  ] [      space        ] [   Delete   ] [   Enter   ]
import QtQuick 2.6
import Sailfish.Silica 1.0
import com.jolla.keyboard 1.0
import "../../.."
import ".."
import "editkeys.js" as EditKeys

Item {
    id: panel

    property int keyHeight
    property bool landscape: false
    property int longPressDelay: 500
    property int repeatInterval: 60
    property QtObject field: null   // MInputMethodQuick: the keys go there
    // The field's state (the layout's bindings).
    // The Android guess (FieldText.android), live. It may flip while the
    // panel is in use, which would move keys under the finger: `android`
    // reads it as the panel opens and, for androidSettle ms, after another
    // field takes the focus (its first reports), and holds it otherwise.
    property bool androidField: false
    property int androidSettle: 500
    property bool android: androidField
    onAndroidFieldChanged: if (!visible || androidSettling.running) android = androidField
    property bool hasSelection: false
    property bool hidden: false
    property bool pasteEnabled: false

    signal closeRequested()
    signal pasteRequested()
    // Before each key event or commit the panel sends: the layout has a
    // word still in preedit go in first (EditSession.beforeKeys).
    signal keysAboutToSend()

    // Select is on: the moves carry Shift.
    property bool selecting: false
    // A selection made here stands (the app may report it late).
    property bool _selectionMade: false
    function _reset() {
        selecting = false
        _selectionMade = false
    }
    onVisibleChanged: {
        _reset()
        android = androidField
    }
    Connections {
        target: panel.field
        onFocusTargetChanged: {
            panel._reset()
            panel.android = panel.androidField
            androidSettling.restart()
        }
    }
    Timer {
        id: androidSettling
        interval: panel.androidSettle
    }

    readonly property var _state: ({ "android": android, "hasSelection": hasSelection || _selectionMade,
                                     "hidden": hidden, "pasteEnabled": pasteEnabled })
    function usable(action) {
        return EditKeys.enabled(action, _state)
    }

    // A key of the panel: its action, then what selecting does next.
    function run(action) {
        if (!visible || !usable(action))
            return
        if (action === "paste")
            pasteRequested()
        else if (action !== "select")
            _send(action)
        after(action)
    }
    // After `action` (also Backspace, Enter, space: the handler's).
    function after(action) {
        var was = selecting
        _selectionMade = EditKeys.selectionAfter(action, was, _selectionMade)
        selecting = EditKeys.selectingAfter(action, was)
    }

    function _send(action) {
        keysAboutToSend()
        sender.send(action, selecting)
    }

    property QtObject sender: EditSender {
        field: panel.field
        android: panel.android
    }

    // Android apps: the cursor keys are off, a line says why.
    readonly property int _noteHeight: android ? Math.round(height / 9) : 0
    readonly property real _rowHeight: (height - _noteHeight) / 4
    readonly property real _columnWidth: width / 5

    Label {
        objectName: "note"
        width: panel.width
        height: panel._noteHeight
        visible: panel.android
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        color: Theme.secondaryHighlightColor
        font.pixelSize: Theme.fontSizeExtraSmall
        textFormat: Text.PlainText
        text: qsTr("This app takes no cursor keys")
    }

    Item {
        id: grid
        y: panel._noteHeight
        width: panel.width
        height: panel.height - panel._noteHeight

        Repeater {
            // [action, column, row, icon or "", caption, repeats]
            model: [
                ["textStart", 0, 0, "icon-m-page-up", "", false],
                ["up", 1, 0, "icon-m-up", "", true],
                ["textEnd", 2, 0, "icon-m-page-down", "", false],
                ["selectAll", 3, 0, "", qsTr("Select all"), false],
                ["left", 0, 1, "icon-m-left", "", true],
                ["select", 1, 1, "", qsTr("Select"), false],
                ["right", 2, 1, "icon-m-right", "", true],
                ["copy", 3, 1, "", qsTr("Copy"), false],
                ["cut", 4, 1, "", qsTr("Cut"), false],
                ["lineStart", 0, 2, "icon-m-previous", "", true],
                ["down", 1, 2, "icon-m-down", "", true],
                ["lineEnd", 2, 2, "icon-m-next", "", true],
                ["paste", 3, 2, "", qsTr("Paste"), false],
                ["delete", 3, 3, "", qsTr("Delete"), true]
            ]

            EditKey {
                action: modelData[0]
                x: modelData[1] * panel._columnWidth
                y: modelData[2] * panel._rowHeight
                width: panel._columnWidth
                height: panel._rowHeight
                icon.source: modelData[3] !== "" ? "image://theme/" + modelData[3] : ""
                caption: modelData[4]
                repeats: modelData[5]
                delay: panel.longPressDelay
                repeatInterval: panel.repeatInterval
                enabled: panel.usable(action)
                lit: action === "select" && panel.selecting
                background.visible: false
                onTriggered: panel.run(action)
            }
        }

        BackspaceKey {
            x: 4 * panel._columnWidth
            width: panel._columnWidth
            height: panel._rowHeight
            onClicked: panel.after("backspace")
        }

        FunctionKey {
            objectName: "edit-keyboard"
            y: 3 * panel._rowHeight
            width: panel._columnWidth
            height: panel._rowHeight
            readonly property bool toolKey: true
            icon.source: "image://theme/icon-m-keyboard"
            background.visible: false
            onClicked: panel.closeRequested()
        }

        SpacebarKey {
            x: panel._columnWidth
            y: 3 * panel._rowHeight
            width: 2 * panel._columnWidth
            height: panel._rowHeight
            languageLabel: ""
            onClicked: panel.after("space")
        }

        // Two rows tall: the corner Undo would have had.
        EnterKey {
            x: 4 * panel._columnWidth
            y: 2 * panel._rowHeight
            width: panel._columnWidth
            height: 2 * panel._rowHeight
            onClicked: panel.after("enter")
        }
    }
}

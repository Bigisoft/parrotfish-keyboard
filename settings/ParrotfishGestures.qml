// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// Gestures on the keys: dragging Backspace, sliding the spacebar, the swipe
// between keyboards.
import QtQuick 2.0
import Sailfish.Silica 1.0
import Nemo.Configuration 1.0

Page {
    id: page

    SettingFlag { id: swipeTyping; name: "swipe-typing" }

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        Column {
            id: column

            width: parent.width

            PageHeader {
                title: qsTr("Gestures")
            }

            KeyboardPreview {
                page: page
            }

            SettingSwitch {
                key: "backspace-drag"
                defaultValue: true
                text: qsTr("Drag Backspace to delete words")
                description: qsTr("Slide left from Backspace to delete words, back right to bring them back")
            }

            SettingSwitch {
                id: spaceCursorSwitch
                key: "space-cursor"
                text: qsTr("Slide the spacebar to move the cursor")
                description: qsTr("Experimental. Not in Android apps")
            }

            SettingSwitch {
                key: "space-cursor-repeat"
                enabled: spaceCursorSwitch.on
                text: qsTr("Keep moving past the spacebar's ends")
                description: qsTr("Hold past an end of the spacebar: the cursor goes on at the slide's speed")
            }

            // dconf swipe: "normal" or "off" (anything else: on). Off while
            // swipe typing (the Typing page) is on, whatever the key says.
            TextSwitch {
                automaticCheck: false
                enabled: !swipeTyping.on
                text: qsTr("Swipe to switch keyboards")
                description: swipeTyping.on ? qsTr("Off while swipe typing is on (Typing page)")
                                            : qsTr("Long-press the spacebar to switch too")
                checked: swipeConfig.value !== "off" && !swipeTyping.on
                onClicked: swipeConfig.value = swipeConfig.value === "off" ? "normal" : "off"

                ConfigurationValue {
                    id: swipeConfig
                    key: "/apps/parrotfish-keyboard/swipe"
                    defaultValue: "normal"
                }
            }
        }

        VerticalScrollDecorator {}
    }
}

// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// Layout: which keys the keyboard has.
import QtQuick 2.0
import Sailfish.Silica 1.0
import Parrotfish.Keyboard 1.0
import Nemo.Configuration 1.0

Page {
    id: page

    ConfigurationValue {
        id: numberRowConfig
        key: "/apps/parrotfish-keyboard/number-row"
        defaultValue: true
    }

    ConfigurationValue {
        id: numpadConfig
        key: "/apps/parrotfish-keyboard/numpad"
        defaultValue: false
    }

    ConfigurationValue {
        id: numberRowHeightConfig
        key: "/apps/parrotfish-keyboard/number-row-height"
        defaultValue: "75"
    }

    ConfigurationValue {
        id: languageKeysConfig
        key: "/apps/parrotfish-keyboard/language-keys"   // read with KeySettings
        defaultValue: ""
    }

    ConfigurationValue {
        id: languagesConfig
        key: "/apps/parrotfish-keyboard/languages"
        defaultValue: ""
    }

    ConfigurationValue {
        id: stickyConfig
        key: "/apps/parrotfish-keyboard/sticky"
        defaultValue: true
    }

    ConfigurationValue {
        id: activeLayoutConfig
        key: "/sailfish/text_input/active_layout"   // Jolla's: the layout in use (parrotfish_jcuken.qml)
        defaultValue: ""
    }

    ConfigurationValue {
        id: stickySignConfig
        key: "/apps/parrotfish-keyboard/sticky-key"   // the keyboard's stickySign
        defaultValue: "letter"
    }

    ConfigurationValue {
        id: sideConfig
        key: "/apps/parrotfish-keyboard/added-keys-side"   // read with KeySettings
        defaultValue: ""
    }

    ConfigurationValue {
        id: oldStickySideConfig
        key: "/apps/parrotfish-keyboard/sticky-side"
        defaultValue: "right"
    }

    ConfigurationValue {
        id: oldLanguageSideConfig
        key: "/apps/parrotfish-keyboard/language-keys-side"
        defaultValue: "right"
    }

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        Column {
            id: column

            width: parent.width

            PageHeader {
                title: qsTr("Layout")
            }

            KeyboardPreview {
                page: page
            }

            // Three keys, one choice: number-row (on, off), its height, and
            // numpad (which turns the number row off).
            ComboBox {
                id: numberRowBox

                readonly property bool numpad: String(numpadConfig.value) === "true"
                readonly property bool on: numberRowConfig.value !== false && numberRowConfig.value !== "false"
                readonly property bool smaller: String(numberRowHeightConfig.value) !== "100"

                width: parent.width
                label: qsTr("Digits")
                description: numpad ? qsTr("A keypad behind the ?123 key") : !on ? qsTr("Digits behind the ?123 key") : ""
                currentIndex: numpad ? 3 : !on ? 0 : smaller ? 2 : 1
                menu: ContextMenu {
                    MenuItem {
                        text: qsTr("No row")
                        onClicked: {
                            numpadConfig.value = false
                            numberRowConfig.value = false
                        }
                    }
                    MenuItem {
                        text: qsTr("Normal row")
                        onClicked: {
                            numpadConfig.value = false
                            numberRowHeightConfig.value = "100"
                            numberRowConfig.value = true
                        }
                    }
                    MenuItem {
                        text: qsTr("Smaller row")
                        onClicked: {
                            numpadConfig.value = false
                            numberRowHeightConfig.value = "75"
                            numberRowConfig.value = true
                        }
                    }
                    MenuItem {
                        text: qsTr("Numpad")
                        onClicked: numpadConfig.value = true
                    }
                }
            }

            SettingSwitch {
                key: "number-row-landscape"
                defaultValue: true
                visible: numberRowBox.on && !numberRowBox.numpad
                text: qsTr("Number row in landscape")
                description: qsTr("Off: digits behind the ?123 key while the phone is turned")
            }

            ComboBox {
                id: languageKeys

                readonly property string mode: KeySettings.languageKeys(languageKeysConfig.value, sticky.on)
                readonly property var codes: Languages.selected(languagesConfig.value)
                readonly property bool anyLetters: {
                    for (var i = 0; i < codes.length; ++i)
                        if (Languages.extraKeys(codes[i]) !== "")
                            return true
                    return false
                }
                // The Single key's letters for the typing languages (`apostrophe`:
                // then ' for those without one).
                function singleLetters(apostrophe) {
                    var out = [], none = codes.length === 0
                    for (var i = 0; i < codes.length; ++i) {
                        var c = Languages.singleKey(codes[i])
                        if (c === "")
                            none = true
                        else if (out.indexOf(c) < 0)
                            out.push(c)
                    }
                    if (none && apostrophe)
                        out.push("'")
                    return out.join(" ")
                }

                width: parent.width
                label: qsTr("Language keys")
                description: mode === "single" && sticky.on
                             ? (singleLetters(false) !== "" ? qsTr("On the sticky key's long press: %1").arg(singleLetters(false))
                                                            : qsTr("None of your typing languages has a letter for it"))
                             : mode === "single" ? qsTr("One key that follows the language you type: %1").arg(singleLetters(true))
                             : mode === "full" && !anyLetters ? qsTr("None of your typing languages uses them")
                             : qsTr("Accented letters that follow the language you type")
                currentIndex: mode === "single" ? 1 : mode === "full" ? 2 : 0
                menu: ContextMenu {
                    MenuItem {
                        text: qsTr("Off", "language keys")
                        onClicked: languageKeysConfig.value = false
                    }
                    MenuItem {
                        text: qsTr("Single key")
                        onClicked: {
                            if (sticky.on)
                                stickySignConfig.value = "letter"
                            languageKeysConfig.value = "single"
                        }
                    }
                    MenuItem {
                        text: qsTr("Full set")
                        onClicked: languageKeysConfig.value = true
                    }
                }
            }

            // Not for the other scripts' layouts, which keep Jolla's keys: said, not disabled.
            ComboBox {
                id: sticky
                readonly property bool on: KeySettings.stickyOn(stickyConfig.value)
                readonly property bool otherScript: /parrotfish_(jcuken|greek)/.test(String(activeLayoutConfig.value))

                width: parent.width
                label: qsTr("Sticky key")
                description: otherScript ? qsTr("Only for the Latin layouts")
                             : qsTr("Keeps the last sign picked from its long press")
                currentIndex: on ? 1 : 0
                menu: ContextMenu {
                    MenuItem {
                        text: qsTr("Off", "sticky key")
                        onClicked: stickyConfig.value = false
                    }
                    MenuItem {
                        text: qsTr("On", "sticky key")
                        onClicked: {
                            if (languageKeys.mode === "single")
                                stickySignConfig.value = "letter"
                            stickyConfig.value = true
                        }
                    }
                }
            }

            ComboBox {
                readonly property bool keysLeft: KeySettings.keysLeft(sideConfig.value, sticky.on, languageKeysConfig.value,
                                                                      oldStickySideConfig.value, oldLanguageSideConfig.value)

                width: parent.width
                visible: sticky.on || languageKeys.mode !== ""
                label: qsTr("Side")
                description: languageKeys.mode === "full" && sticky.on ? qsTr("For the language keys and the sticky key")
                             : sticky.on ? qsTr("For the sticky key")
                             : languageKeys.mode === "full" ? qsTr("For the language keys")
                             : qsTr("For the language key")
                currentIndex: keysLeft ? 1 : 0
                menu: ContextMenu {
                    MenuItem {
                        text: qsTr("Right")
                        onClicked: sideConfig.value = "right"
                    }
                    MenuItem {
                        text: qsTr("Left")
                        onClicked: sideConfig.value = "left"
                    }
                }
            }

            SettingSwitch {
                key: "clipboard-history"
                text: qsTr("Clipboard history")
                description: qsTr("A button in the bar, or in the tool row, shows the last 10 texts copied on the phone, passwords copied in other apps too, for an hour, only in memory. Not while a password field is open. Long-press a text to tick the ones to delete")
            }

            SettingSwitch {
                key: "edit-panel"
                defaultValue: true
                text: qsTr("Text editing keys")
                description: qsTr("Arrow keys, select, copy, cut and paste on a panel. In Android apps only Backspace, Delete, Paste, Enter and space work: they take no cursor keys")
            }

            SettingSwitch {
                key: "tool-row"
                text: qsTr("Tool row")
                description: qsTr("Emoji, clipboard history and voice typing on a row of their own above the suggestions, which then use the whole bar. In landscape the keys get a little lower to make room. Translation keeps its button in the bar")
            }
        }

        VerticalScrollDecorator {}
    }
}

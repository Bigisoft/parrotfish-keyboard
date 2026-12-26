// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// Stand-in for Jolla's SpacebarKey.qml: a CharacterKey that types a space,
// with its language label.
import QtQuick 2.15

CharacterKey {
    property string languageLabel
    caption: " "
    captionShifted: " "
    text: " "
    showPopper: false
    key: Qt.Key_Space
}

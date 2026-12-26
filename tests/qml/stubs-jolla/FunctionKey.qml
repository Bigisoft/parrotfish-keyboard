// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// Stand-in for Jolla's FunctionKey.qml: a KeyBase with an icon, a caption
// and a background the panels reach into (icon.source, background.visible).
import QtQuick 2.15
import com.jolla.keyboard 1.0

KeyBase {
    id: functionKey

    property alias icon: icon
    property alias background: background
    property bool separator

    keyType: KeyType.FunctionKey
    showPopper: false

    Rectangle {
        id: background
        anchors.fill: parent
        color: "transparent"
    }
    Image {
        id: icon
        anchors.centerIn: parent
    }
    Text {
        anchors.centerIn: parent
        text: functionKey.caption
    }
}

// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// One control of the translation strip or a language of its picker: a label
// or an icon, highlighted while the finger is on it. Touches are the
// parent's to read (TranslateStrip.qml, LanguageGrid.qml).
import QtQuick 2.6
import Sailfish.Silica 1.0

Item {
    id: control

    property bool down: false
    property bool chosen: false
    property string label
    property string icon
    property real fontSize: Theme.fontSizeSmall

    Rectangle {
        anchors.fill: parent
        anchors.margins: Theme.paddingSmall / 2
        radius: Theme.paddingSmall
        color: Theme.highlightBackgroundColor
        opacity: Theme.highlightBackgroundOpacity
        visible: control.down
    }

    Label {
        anchors.fill: parent
        anchors.leftMargin: Theme.paddingSmall
        anchors.rightMargin: Theme.paddingSmall
        visible: control.icon === ""
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
        font.pixelSize: control.fontSize
        color: control.down || control.chosen ? Theme.highlightColor : Theme.primaryColor
        text: control.label
    }

    Icon {
        anchors.centerIn: parent
        visible: control.icon !== ""
        source: control.icon
        highlighted: control.down
    }
}

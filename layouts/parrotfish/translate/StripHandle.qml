// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// A drag handle of the translation strip's text, under its cursor or an end
// of its selection, in the look of Silica's text fields: a dot in the
// highlight colour on a short stem. Touches are the strip's to read
// (TranslateStrip.qml).
import QtQuick 2.6
import Sailfish.Silica 1.0

Item {
    id: handle

    // Where the cursor or the end is, in the parent's coordinates.
    property real position
    property bool down: false
    readonly property real size: Math.round(Theme.paddingMedium * 1.25)

    x: position - width / 2
    width: size
    height: stem.height + size

    Rectangle {
        id: stem
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.max(2, Math.round(Theme.pixelRatio))
        height: Math.round(Theme.paddingSmall / 2)
        color: Theme.highlightColor
    }

    Rectangle {
        y: stem.height
        width: handle.size
        height: handle.size
        radius: width / 2
        color: Theme.highlightColor
        opacity: handle.down ? 1 : 0.85
    }
}

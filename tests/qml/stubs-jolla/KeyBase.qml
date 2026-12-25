// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
import QtQuick 2.15
import Sailfish.Silica 1.0
// Stand-in for jolla-keyboard's KeyBase and what its keys add.
Item {
    property int keyType: 0
    property string caption
    property string captionShifted
    property string keyText
    property string text
    property int key: 0
    property bool pressed: false
    property int separator: 0
    property bool implicitSeparator: true
    property bool showHighlight: true
    property bool showPopper: true
    property bool active: true
    property bool fixedWidth: false
    property real leftPadding: 0
    property real rightPadding: 0
    property QtObject palette: QtObject {
        property color primaryColor: Theme.primaryColor
        property color secondaryColor: Theme.secondaryColor
        property color highlightColor: Theme.highlightColor
        property color highlightBackgroundColor: Theme.highlightBackgroundColor
        property int colorScheme: 0
    }
    signal clicked()
}

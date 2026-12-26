// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// Stand-in for Jolla's KeyBase.qml (com/jolla in maliit's plugins): its
// properties, as there, and what its keys add that the layout sets;
// CharacterKey and FunctionKey add their own. Jolla's touch area
// (KeyboardBase) sets pressed while the finger is down and, when it lifts,
// calls clicked() before clearing pressed; the tests do the same.
import QtQuick 2.15
import Sailfish.Silica 1.0
import com.jolla.keyboard 1.0

Item {
    property real leftPadding: 2
    property real rightPadding: 2
    property bool pressed
    property bool repeat
    property string text
    property string caption
    property string captionShifted
    property string keyText: caption
    property int key: Qt.Key_unknown
    property bool showPopper: true
    property int keyType: KeyType.UnknownKey
    property bool active: true
    property int separator: SeparatorState.AutomaticSeparator
    property bool implicitSeparator: true
    property bool showHighlight: true
    property bool fixedWidth: false
    property QtObject palette: QtObject {
        property color primaryColor: Theme.primaryColor
        property color secondaryColor: Theme.secondaryColor
        property color highlightColor: Theme.highlightColor
        property color highlightBackgroundColor: Theme.highlightBackgroundColor
        property int colorScheme: 0
    }

    signal clicked()
}

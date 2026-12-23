// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// Stand-in for Jolla's KeyBase.qml (com/jolla in maliit's plugins): its
// properties, as there; CharacterKey and FunctionKey add their own.
// Jolla's touch area (KeyboardBase) sets pressed while the finger is down
// and, when it lifts, calls clicked() before clearing pressed; the tests
// do the same.
import QtQuick 2.15
import com.jolla.keyboard 1.0

Item {
    property int leftPadding: 2
    property int rightPadding: 2
    property bool pressed
    property bool repeat
    property string text
    property string caption
    property string keyText: caption
    property int key: Qt.Key_unknown
    property bool showPopper: true
    property int keyType: KeyType.UnknownKey
    property bool active: true

    signal clicked()
}

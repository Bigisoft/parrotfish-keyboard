// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// Stand-in for Jolla's KeyBase.qml (com/jolla in maliit's plugins): the
// properties our panels and keys set or read. Jolla's touch area sets
// pressed and calls clicked(); the tests do the same.
import QtQuick 2.15
import com.jolla.keyboard 1.0

Item {
    property int keyType: KeyType.CharacterKey
    property string caption
    property string captionShifted
    property string symView
    property string symView2
    property string text
    property string keyText
    property int key
    property bool pressed
    property bool repeat
    property bool active: true
    property bool showPopper: true
    property bool showHighlight: true
    property int separator
    property real leftPadding
    property real rightPadding
    property real topPadding
    property real bottomPadding

    signal clicked()
}

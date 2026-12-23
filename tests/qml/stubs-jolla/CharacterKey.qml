// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// Stand-in for Jolla's CharacterKey.qml: a KeyBase that types its text,
// with the properties Jolla's adds that our keys set.
import QtQuick 2.15
import com.jolla.keyboard 1.0

KeyBase {
    property string captionShifted
    property string symView
    property string symView2
    property int separator: SeparatorState.AutomaticSeparator
    property bool showHighlight: true

    keyType: KeyType.CharacterKey
}

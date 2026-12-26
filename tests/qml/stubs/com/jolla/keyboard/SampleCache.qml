// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
// Stand-in for SampleCache (com.jolla.keyboard's plugin): counts the
// sounds played.
pragma Singleton
import QtQuick 2.15
QtObject {
    property bool outputEnabled: true
    property int played: 0
    property string lastSound
    function play(file) {
        played++
        lastSound = file
    }
}

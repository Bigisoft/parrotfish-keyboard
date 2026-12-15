// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// A TextSwitch for one boolean dconf key (SettingFlag); unset: `defaultValue`.
import QtQuick 2.0
import Sailfish.Silica 1.0

TextSwitch {
    id: toggle

    property string key
    property bool defaultValue: false
    readonly property alias on: flag.on

    automaticCheck: false
    checked: on
    onClicked: flag.value = !on

    SettingFlag {
        id: flag
        name: toggle.key
        byDefault: toggle.defaultValue
    }
}

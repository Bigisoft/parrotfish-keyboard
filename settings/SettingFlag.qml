// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// One boolean dconf key under /apps/parrotfish-keyboard/ (true/false, also
// as strings); unset: `byDefault`.
import QtQuick 2.0
import Nemo.Configuration 1.0

ConfigurationValue {
    property string name
    property bool byDefault: false
    readonly property bool on: value === undefined || value === null || value === ""
                               ? byDefault : value === true || value === "true"

    key: "/apps/parrotfish-keyboard/" + name
}

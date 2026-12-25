// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
import QtQuick 2.15
QtObject {
    enum Effect { Undefined, Press, PressWeak, PressStrong }
    property int effect: 0
    function play() {}
}

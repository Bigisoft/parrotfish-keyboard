// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
import QtQuick 2.15
KeyBase {
    property alias icon: image
    property alias background: rectangle
    Rectangle { id: rectangle; anchors.fill: parent; color: "transparent" }
    Image { id: image; anchors.centerIn: parent }
}

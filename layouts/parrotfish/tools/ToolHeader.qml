// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// The layout's first child while the tool row is on (Jolla's bar loader is
// off then, useTopItem): the tool row, then the handler's bar. The Loader
// is Jolla's (KeyboardLayout.qml:89-103, Sailfish OS 5.2). A bar looks
// names up on its Loader first: keyboardLayout is the one property it
// may have, its bindings go through it, and it has no id.
import QtQuick 2.6
import Sailfish.Silica 1.0

Column {
    id: header

    property Item layout: null   // reads toolRowHeight, barHosted, layoutIndex, handler
    property alias row: toolRow

    ToolRow {
        id: toolRow
        width: header.width
        height: header.layout ? header.layout.toolRowHeight : 0
    }

    Loader {
        readonly property Item keyboardLayout: header.layout

        active: keyboardLayout !== null && keyboardLayout.barHosted === true && keyboardLayout.layoutIndex >= 0
        // Evaluated while inactive too.
        sourceComponent: active && keyboardLayout.handler ? keyboardLayout.handler.topItem : null
        width: parent.width
        visible: active
        clip: keyboard.moving || keyboard.hasHorizontalPadding
        asynchronous: false
        opacity: keyboardLayout !== null && canvas.activeIndex === keyboardLayout.layoutIndex ? 1.0 : 0.0

        Behavior on opacity { FadeAnimation {} }
    }
}

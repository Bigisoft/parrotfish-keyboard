// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// The clipboard history's button at the foot of split landscape's middle
// column (the bar has the clipboard tool, ToolsBar), for the layout's panel
// (layout.clipboardView, which the handler changes on toggleRequested).
// The user of it sets its size: none while it isn't available, as while
// the translation strip is open (one panel at a time), or while the tools
// setting leaves the clipboard out of the layout's toolsLine (as the bar).
import QtQuick 2.6
import Sailfish.Silica 1.0

BackgroundItem {
    id: button

    property var layout: null   // keyboard.layout
    property bool allowed: true   // the switch is on, no voice input
    signal toggleRequested()

    readonly property bool available: allowed && layout !== null && layout !== undefined
                                      && layout.clipboardView !== undefined && layout.clipboardAllowed === true
                                      && layout.stripOpen !== true
                                      && (layout.toolsLine === undefined || layout.toolsLine.indexOf("clipboard") >= 0)
    readonly property bool open: available && layout.clipboardView === true

    visible: available
    onClicked: toggleRequested()

    Icon {
        anchors.centerIn: parent
        source: button.open ? "image://theme/icon-m-keyboard" : "image://theme/icon-m-clipboard"
        highlighted: button.highlighted
    }
}

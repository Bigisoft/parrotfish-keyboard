// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// The text editing panel's button in split landscape's middle column (the
// bar has the edit tool, ToolsBar), for the layout's panel (layout.editView,
// which the handler changes on toggleRequested). None while it isn't
// available: the switch is off (layout.editAllowed), voice runs or Chinese
// is composed (allowed), the layout has no such panel, the translation
// strip is open (one panel at a time), or the tools setting leaves edit
// out of the layout's toolsLine (as the bar).
import QtQuick 2.6
import Sailfish.Silica 1.0

BackgroundItem {
    id: button

    property var layout: null   // keyboard.layout
    property bool allowed: true   // no voice input, no composing
    signal toggleRequested()

    readonly property bool available: allowed && layout !== null && layout !== undefined
                                      && layout.editView !== undefined && layout.editAllowed === true
                                      && layout.stripOpen !== true
                                      && (layout.toolsLine === undefined || layout.toolsLine.indexOf("edit") >= 0)
    readonly property bool open: available && layout.editView === true
    readonly property string iconSource: open ? "image://theme/icon-m-keyboard" : "image://theme/icon-m-text-input"

    visible: available
    onClicked: toggleRequested()

    Icon {
        anchors.centerIn: parent
        source: button.iconSource
        highlighted: button.highlighted
    }
}

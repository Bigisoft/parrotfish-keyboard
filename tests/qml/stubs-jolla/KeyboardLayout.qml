// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
import QtQuick 2.15
// Stand-in for jolla-keyboard's KeyboardLayout: a column that sets the row
// height (updateSizes) and gives every child its width.
Column {
    property var handler
    property var model: ({ "handler": "PARROTFISH" })
    property string languageCode: "PARROTFISH"
    property QtObject attributes: QtObject {
        property bool inSymView: false
        property bool inSymView2: false
        property bool isShifted: false
    }
    property real keyHeight: 0
    // Jolla's bar loader (off in split landscape, which has the middle
    // column instead), the layout's place in the canvas (none here).
    property bool useTopItem: true
    property int layoutIndex: -1
    property bool portraitMode: true
    property bool splitSupported: false
    property bool splitActive: false
    property real avoidanceWidth: 0
    property real shiftKeyWidth: 162
    property real shiftKeyWidthNarrow: 130
    property real functionKeyWidth: 162
    property real punctuationKeyWidth: 108
    function updateSizes() {
        keyHeight = portraitMode ? geometry.keyHeightPortrait : geometry.keyHeightLandscape
        for (var i = 0; i < children.length; ++i) {
            var child = children[i]
            child.width = width
            if (child.followRowHeight === true)
                child.height = keyHeight
        }
    }
    onPortraitModeChanged: updateSizes()
    onWidthChanged: updateSizes()
    Component.onCompleted: updateSizes()
}

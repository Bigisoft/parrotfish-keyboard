// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// A handler's verticalItem, the landscape split's middle bar: empty while
// one of the layout's panels (emoji, clipboard history, text editing) is
// open (the panel is under it).
import QtQuick 2.6

Item {
    property var layout: null
    visible: !(layout && (layout.emojiView === true || layout.clipboardView === true
                             || layout.editView === true))
}

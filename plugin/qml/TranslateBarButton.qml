// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// The bar's translate button, left of the emoji button: opens and closes the
// layout's translation strip for `handler`. Shown once a language pack is
// installed, where the strip can open, and not while the layout's tool row
// has the translate key.
import QtQuick 2.6
import Sailfish.Silica 1.0
import com.meego.maliitquick 1.0
import Parrotfish.Keyboard 1.0

BackgroundItem {
    id: button
    objectName: "translateBarButton"

    property var layout: null    // keyboard.layout
    property var handler: null   // the handler that types into the strip
    property bool allowed: true   // e.g. not during voice input

    readonly property bool _available: Translator.available && allowed && layout !== null && layout !== undefined
                                       && layout.translateAllowed === true && !!layout.translateSession
                                       && !MInputMethodQuick.hiddenText
                                       && !(layout.toolRowOn === true && !!layout.toolsPinned
                                            && layout.toolsPinned.indexOf("translate") >= 0)
    readonly property bool open: _available && layout.translateSession.open
    // The theme may lack the language icon.
    property bool _noIcon: false

    width: _available ? height : 0
    visible: _available
    onClicked: {
        if (open)
            layout.translateSession.end()
        else
            layout.translateSession.begin(handler)
    }

    Icon {
        anchors.centerIn: parent
        source: button.open ? "image://theme/icon-m-keyboard"
                : button._noIcon ? "image://theme/icon-m-about" : "image://theme/icon-m-language-choice"
        highlighted: button.highlighted
        onStatusChanged: if (status === Image.Error && !button.open) button._noIcon = true
    }
}

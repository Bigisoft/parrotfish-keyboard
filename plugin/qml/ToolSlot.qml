// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// One tool of the smart bar (ToolsBar): its icon, highlighted while its
// panel is open (lit, a tap closes it), or an offered emoji (offer), which
// a tap takes. With a label the text is beside the icon, as in Jolla's paste
// button. A press right after a character key does nothing
// (Tools.tapCounts); the touch starts on it, as any MouseArea's press does.
import QtQuick 2.6
import Sailfish.Silica 1.0
import Parrotfish.Keyboard 1.0

BackgroundItem {
    id: slot

    property var layout: null   // lastCharacterPress (ms, Clock), longPressDelay
    property string tool
    property bool lit
    // The lit highlight; the close control has its own icon instead.
    property bool litShown: true
    property string offer: ""
    property string iconName: Tools.icon(tool)
    property string label: ""
    // The width that shows the icon and the whole label.
    readonly property real labelledWidth: icon.width + slotLabel.implicitWidth + Theme.paddingSmall
                                          + 2 * Theme.paddingMedium

    signal activated(bool held)
    signal offerTaken()

    property bool _counts: false
    property bool _held: false
    // The theme may lack the language icon.
    property bool _noLanguageIcon: false
    readonly property bool _offered: offer !== "" && !lit
    readonly property bool _emoji: _offered || (tool === "emoji" && iconName === "")

    onPressedChanged: {
        if (!pressed) {
            hold.stop()
            return
        }
        _held = false
        _counts = Tools.tapCounts(true, Clock.now() - ((layout && layout.lastCharacterPress) || 0))
        if (_counts)
            hold.restart()
    }
    onClicked: {
        if (!_counts || _held)
            return
        if (_offered)
            offerTaken()
        else
            activated(false)
    }

    // A Timer: Qt 5.6's MouseArea has no settable long press delay.
    Timer {
        id: hold
        interval: slot.layout && slot.layout.longPressDelay > 0 ? slot.layout.longPressDelay : 500
        onTriggered: {
            if (!slot.pressed || !slot.containsMouse)
                return
            slot._held = true
            slot.activated(true)
        }
    }

    // The offered emoji's highlight, and the lit tool's.
    Rectangle {
        objectName: slot._offered ? "offerHighlight" : "litHighlight"
        anchors.centerIn: parent
        width: Math.round(Math.min(parent.width, parent.height) * 0.8)
        height: width
        radius: width / 4
        color: Theme.highlightBackgroundColor
        opacity: Theme.highlightBackgroundOpacity
        visible: slot._offered || slot.lit && slot.litShown
    }

    Icon {
        id: icon
        anchors.verticalCenter: parent.verticalCenter
        x: slot.label !== "" ? Math.min(Theme.paddingMedium, Math.max(0, (parent.width - width) / 2))
                             : (parent.width - width) / 2
        visible: !slot._emoji
        source: !visible || slot.iconName === "" ? ""
                : slot._noLanguageIcon && slot.iconName === "icon-m-language-choice" ? "image://theme/icon-m-about"
                : "image://theme/" + slot.iconName
        highlighted: slot.highlighted || slot.lit && slot.litShown
        onStatusChanged: if (status === Image.Error && slot.iconName === "icon-m-language-choice")
                             languageFallback.start()
    }

    Label {
        id: slotLabel
        objectName: "slotLabel"
        anchors.verticalCenter: parent.verticalCenter
        x: icon.x + icon.width + Theme.paddingSmall
        width: Math.max(0, Math.min(implicitWidth, slot.width - x))
        visible: slot.label !== ""
        text: slot.label
        textFormat: Text.PlainText
        font.pixelSize: Theme.fontSizeSmall
        maximumLineCount: 1
        truncationMode: TruncationMode.Fade
        highlighted: slot.highlighted
    }

    // Later: the status changes while source is being bound.
    Timer {
        id: languageFallback
        interval: 0
        onTriggered: slot._noLanguageIcon = true
    }

    Image {
        anchors.centerIn: parent
        visible: slot._emoji
        readonly property int side: Math.round(Math.min(slot.width, slot.height) * 0.55)
        width: side
        height: side
        sourceSize.width: side
        sourceSize.height: side
        source: !slot._emoji || side <= 0 ? ""
                : EmojiUtil.source(slot._offered ? slot.offer : "\uD83D\uDE42")
    }
}

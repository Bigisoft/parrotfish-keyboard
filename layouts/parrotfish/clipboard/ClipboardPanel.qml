// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// The clipboard history, in place of a layout's rows: the texts copied while
// the keyboard runs (ClipboardHistory), newest first, one per key (two
// columns in landscape), page by page. A tap types a text. A long press
// on a text or the Select key starts selecting: taps tick texts, Delete
// removes the ticked ones. It knows nothing of the layout: state comes in
// through properties and goes out through signals. Its keys are Jolla's,
// so Jolla's touch area taps them as any key.
import QtQuick 2.6
import Sailfish.Silica 1.0
import com.jolla.keyboard 1.0
import "../../.."
import ".."
import Parrotfish.Keyboard 1.0

Item {
    id: panel

    property int keyHeight
    property bool landscape: false
    property int longPressDelay: 500

    signal picked(string text)
    signal closeRequested()

    // Read when shown, after a change here and every minute while shown
    // (texts expire, ages grow; copying needs another app).
    // Emptied when hidden: nothing is kept here past its hour or a Clear.
    property var texts: []
    property var minutes: []   // each text's age
    property int page: 0
    function refresh() {
        var entries = ClipboardHistory.entries(Clock.now())
        texts = entries.map(function(e) { return e.text })
        minutes = entries.map(function(e) { return e.minutes })
        ticks = ClipboardHistory.keep(ticks, texts)
        page = ClipboardHistory.clampPage(page, texts.length, perPage)
    }
    onVisibleChanged: {
        page = 0
        selecting = false
        _holding = false
        if (visible)
            refresh()
        else
            texts = []
    }

    Timer {
        interval: 60000
        repeat: true
        running: panel.visible
        onTriggered: panel.refresh()
    }

    // Selecting: the texts ticked, across pages. Nothing is typed meanwhile.
    property bool selecting: false
    property var ticks: []
    onSelectingChanged: if (!selecting) ticks = []
    function toggle(text) {
        ticks = ClipboardHistory.toggle(ticks, text)
    }

    // From a long press until the finger lifts (Jolla's KeyboardBase then
    // clears lastPressedKey, after the click of the key lifted from): the
    // keys the finger slides onto neither tick nor act.
    property bool _holding: false
    Connections {
        target: typeof keyboard !== "undefined" ? keyboard : null
        onLastPressedKeyChanged: if (!keyboard.lastPressedKey) panel._holding = false
    }

    readonly property int columns: landscape ? 2 : 1
    readonly property int rows: keyHeight > 0 ? Math.max(1, Math.floor(height / keyHeight) - 1) : 1
    readonly property int perPage: rows * columns
    readonly property int pages: ClipboardHistory.pages(texts.length, perPage)
    // A rotation changes perPage.
    onPagesChanged: page = ClipboardHistory.clampPage(page, texts.length, perPage)
    readonly property real _rowHeight: (height - keyHeight) / rows

    Label {
        anchors { left: parent.left; right: parent.right; top: parent.top; bottom: controls.top }
        anchors.margins: Theme.paddingLarge
        visible: panel.texts.length === 0
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        wrapMode: Text.Wrap
        color: Theme.secondaryHighlightColor
        font.pixelSize: Theme.fontSizeSmall
        text: qsTr("Texts you copy are kept here for an hour, only in memory")
    }

    Repeater {
        // Not emptied when the panel closes: a pick closes it inside the
        // key's own click, which Jolla's touch area finishes afterwards.
        model: panel.perPage

        HoldKey {
            id: textKey
            readonly property int item: panel.page * panel.perPage + index
            readonly property string value: item < panel.texts.length ? panel.texts[item] : ""
            readonly property string age: qsTr("%1 min").arg(item < panel.minutes.length ? panel.minutes[item] : 0)
            readonly property bool ticked: panel.selecting && ClipboardHistory.ticked(panel.ticks, value)
            x: (index % panel.columns) * (panel.width / panel.columns)
            y: Math.floor(index / panel.columns) * panel._rowHeight
            width: panel.width / panel.columns
            height: panel._rowHeight
            visible: value !== ""
            delay: panel.longPressDelay
            onTapped: {
                if (value === "" || panel._holding)
                    return
                if (panel.selecting)
                    panel.toggle(value)
                else
                    panel.picked(value)
            }
            onHeld: {
                if (value === "" || panel._holding)
                    return
                panel._holding = true
                panel.selecting = true
                panel.toggle(value)
            }

            Rectangle {
                anchors { fill: parent; margins: Theme.paddingSmall }
                radius: Theme.paddingSmall
                color: Theme.highlightBackgroundColor
                opacity: Theme.highlightBackgroundOpacity
                visible: textKey.ticked
            }

            Rectangle {
                id: tickBox
                x: Theme.paddingLarge
                anchors.verticalCenter: parent.verticalCenter
                width: Theme.iconSizeSmall
                height: Theme.iconSizeSmall
                radius: Theme.paddingSmall
                color: "transparent"
                border.color: Theme.primaryColor
                border.width: Math.max(1, Math.round(1.5 * Theme.pixelRatio))
                visible: panel.selecting
                Image {
                    anchors.fill: parent
                    sourceSize.width: width
                    sourceSize.height: height
                    source: textKey.ticked ? "image://theme/icon-s-checkmark" : ""
                }
            }

            Label {
                id: ageLabel
                anchors { right: parent.right; rightMargin: Theme.paddingLarge * 1.5; verticalCenter: parent.verticalCenter }
                color: Theme.secondaryColor
                font.pixelSize: Theme.fontSizeExtraSmall
                textFormat: Text.PlainText
                text: textKey.age
            }

            Label {
                anchors {
                    fill: parent
                    leftMargin: panel.selecting ? tickBox.x + tickBox.width + Theme.paddingMedium : Theme.paddingLarge * 1.5
                    rightMargin: ageLabel.width + Theme.paddingLarge * 2
                }
                verticalAlignment: Text.AlignVCenter
                elide: Text.ElideRight
                maximumLineCount: textKey.height > Theme.itemSizeMedium ? 2 : 1
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeSmall
                objectName: "text"
                textFormat: Text.PlainText   // as copied: no markup, no images fetched
                text: textKey.value.slice(0, 200).replace(/\s+/g, " ")
            }
        }
    }

    // Back to the letters, the pages, selecting and clearing the history;
    // while selecting: Cancel, the pages, All and Delete.
    // (Not `bottom`: inside the keys that's an anchor line.)
    Item {
        id: controls
        y: panel.height - panel.keyHeight
        width: panel.width
        height: panel.keyHeight
        readonly property real keyWidth: width / 5

        FunctionKey {
            width: controls.keyWidth
            height: controls.height
            visible: !panel.selecting
            icon.source: "image://theme/icon-m-keyboard"
            background.visible: false
            onClicked: if (!panel._holding) panel.closeRequested()
        }
        FunctionKey {
            objectName: "cancel"
            width: controls.keyWidth
            height: controls.height
            visible: panel.selecting
            icon.source: "image://theme/icon-m-cancel"
            onClicked: if (!panel._holding) panel.selecting = false
        }
        FunctionKey {
            x: controls.keyWidth
            width: controls.keyWidth
            height: controls.height
            enabled: panel.page > 0
            caption: "‹"
            onClicked: if (!panel._holding && panel.page > 0) panel.page--
        }
        FunctionKey {
            x: 2 * controls.keyWidth
            width: controls.keyWidth
            height: controls.height
            enabled: panel.page < panel.pages - 1
            caption: "›"
            onClicked: if (!panel._holding && panel.page < panel.pages - 1) panel.page++
        }
        FunctionKey {
            objectName: "select"
            x: 3 * controls.keyWidth
            width: controls.keyWidth
            height: controls.height
            visible: !panel.selecting
            enabled: panel.texts.length > 0
            icon.source: "image://theme/icon-m-select-all"
            onClicked: if (!panel._holding && panel.texts.length > 0) panel.selecting = true
        }
        FunctionKey {
            objectName: "all"
            x: 3 * controls.keyWidth
            width: controls.keyWidth
            height: controls.height
            visible: panel.selecting
            icon.source: "image://theme/icon-m-acknowledge"
            onClicked: {
                if (!panel._holding)
                    panel.ticks = panel.ticks.length === panel.texts.length ? [] : panel.texts.slice()
            }
        }
        FunctionKey {
            x: 4 * controls.keyWidth
            width: controls.keyWidth
            height: controls.height
            visible: !panel.selecting
            enabled: panel.texts.length > 0
            caption: qsTr("Clear")
            onClicked: {
                if (panel._holding)
                    return
                ClipboardHistory.clear()
                panel.refresh()
            }
        }
        FunctionKey {
            id: deleteKey
            objectName: "delete"
            x: 4 * controls.keyWidth
            width: controls.keyWidth
            height: controls.height
            visible: panel.selecting
            enabled: panel.ticks.length > 0
            icon.source: "image://theme/icon-m-delete"
            onClicked: {
                if (panel._holding || panel.ticks.length === 0)
                    return
                ClipboardHistory.removeAll(panel.ticks)
                panel.selecting = false
                panel.refresh()
            }
            // How many, beside the icon.
            Label {
                anchors { left: parent.horizontalCenter; leftMargin: Theme.paddingLarge * 1.5; verticalCenter: parent.verticalCenter }
                font.pixelSize: Theme.fontSizeSmall
                textFormat: Text.PlainText
                text: panel.ticks.length > 0 ? String(panel.ticks.length) : ""
            }
        }
    }
}

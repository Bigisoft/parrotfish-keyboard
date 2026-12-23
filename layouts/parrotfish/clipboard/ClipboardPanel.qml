// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// The clipboard history, in place of a layout's rows: the texts copied while
// the keyboard runs (ClipboardHistory), newest first, one per key (two
// columns in landscape), page by page. A tap types a text. It knows nothing
// of the layout: state comes in through properties and goes out through
// signals. Its keys are Jolla's, so Jolla's touch area taps them as any key.
import QtQuick 2.6
import Sailfish.Silica 1.0
import com.jolla.keyboard 1.0
import "../../.."
import Parrotfish.Keyboard 1.0

Item {
    id: panel

    property int keyHeight
    property bool landscape: false

    signal picked(string text)
    signal closeRequested()

    // Read when shown and after a change here: the list doesn't change
    // while the panel is open (copying needs another app).
    // Emptied when hidden: nothing is kept here past its hour or a Clear.
    property var texts: []
    property int page: 0
    function refresh() {
        texts = ClipboardHistory.texts(Clock.now())
        page = ClipboardHistory.clampPage(page, texts.length, perPage)
    }
    onVisibleChanged: {
        page = 0
        if (visible)
            refresh()
        else
            texts = []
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

        FunctionKey {
            id: textKey
            readonly property int item: panel.page * panel.perPage + index
            readonly property string value: item < panel.texts.length ? panel.texts[item] : ""
            x: (index % panel.columns) * (panel.width / panel.columns)
            y: Math.floor(index / panel.columns) * panel._rowHeight
            width: panel.width / panel.columns
            height: panel._rowHeight
            visible: value !== ""
            onClicked: if (value !== "") panel.picked(value)

            Label {
                anchors { fill: parent; leftMargin: Theme.paddingLarge * 1.5; rightMargin: Theme.paddingLarge * 1.5 }
                verticalAlignment: Text.AlignVCenter
                elide: Text.ElideRight
                maximumLineCount: textKey.height > Theme.itemSizeMedium ? 2 : 1
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeSmall
                text: textKey.value.slice(0, 200).replace(/\s+/g, " ")
            }
        }
    }

    // Back to the letters, the pages, and clearing the history.
    // (Not `bottom`: inside the keys that's an anchor line.)
    Item {
        id: controls
        y: panel.height - panel.keyHeight
        width: panel.width
        height: panel.keyHeight
        readonly property real keyWidth: width / 4

        FunctionKey {
            width: controls.keyWidth
            height: controls.height
            icon.source: "image://theme/icon-m-keyboard"
            background.visible: false
            onClicked: panel.closeRequested()
        }
        FunctionKey {
            x: controls.keyWidth
            width: controls.keyWidth
            height: controls.height
            enabled: panel.page > 0
            caption: "‹"
            onClicked: if (panel.page > 0) panel.page--
        }
        FunctionKey {
            x: 2 * controls.keyWidth
            width: controls.keyWidth
            height: controls.height
            enabled: panel.page < panel.pages - 1
            caption: "›"
            onClicked: if (panel.page < panel.pages - 1) panel.page++
        }
        FunctionKey {
            x: 3 * controls.keyWidth
            width: controls.keyWidth
            height: controls.height
            enabled: panel.texts.length > 0
            caption: qsTr("Clear")
            onClicked: {
                ClipboardHistory.clear()
                panel.refresh()
            }
        }
    }
}

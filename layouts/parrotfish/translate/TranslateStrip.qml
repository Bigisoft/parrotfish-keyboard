// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// The translation strip between Jolla's bar and the keys, the layout's first
// row while its session (TranslateSession) is open. Portrait: the languages,
// the text being typed with OK, the translation. Landscape: the same in one
// row. Touches are read from Jolla's touch area as in ../voice/VoicePanel.qml.
import QtQuick 2.6
import Sailfish.Silica 1.0
import Parrotfish.Keyboard 1.0
import "../toucharea.js" as TouchArea

Item {
    id: strip
    objectName: "translateStrip"

    property Item layout: null

    readonly property QtObject session: layout ? layout.translateSession : null
    readonly property QtObject field: session ? session.field : null
    readonly property bool landscapeForm: layout !== null && !layout.portraitMode
    readonly property real _row: Theme.itemSizeExtraSmall

    // What went wrong, or "" (the translation shows).
    readonly property string message: {
        if (Translator.state === "failed") {
            var error = Translator.error
            if (error === "missing" || error === "damaged" || error === "unsupported")
                return qsTr("%1 needs to be downloaded again").arg(Translator.nativeName(_failedLanguage()))
            if (error === "cannot run")
                return qsTr("Translation cannot start on this device")
            return qsTr("Translation stopped. Tap to try again")
        }
        return session && session.notice === "cap" ? qsTr("That is as long as a translation can be") : ""
    }
    readonly property bool _canRetry: Translator.state === "failed"
                                      && (Translator.error === "stopped" || Translator.error === "memory")

    // The pack to download again: the one the helper named, else the pair's
    // language that isn't English.
    function _failedLanguage() {
        if (Translator.errorLanguage !== "")
            return Translator.errorLanguage
        return Translator.from !== "en" ? Translator.from : Translator.to
    }

    function _name(code) {
        return landscapeForm ? code.toUpperCase() : Translator.nativeName(code)
    }

    // Tried again: a helper given up after crashes starts only after
    // refresh().
    function _retry() {
        Translator.refresh()
        Translator.translate(field.text)
    }

    width: parent ? parent.width : 0
    height: layout ? layout.stripHeight : 0
    visible: session !== null && session.open

    property Item _touchArea: null
    Component.onCompleted: _touchArea = typeof keyboard !== "undefined" ? TouchArea.find(keyboard) : null

    // The control the finger pressed, by name, or "".
    property string _pressed: ""
    property int _pointId: -1

    function _controlAt(point) {
        var controls = [fromControl, swapControl, toControl, closeControl, okControl, messageControl]
        for (var i = 0; i < controls.length; ++i) {
            if (!controls[i].visible)
                continue
            var p = controls[i].mapFromItem(_touchArea, point.x, point.y)
            if (p.x >= 0 && p.x < controls[i].width && p.y >= 0 && p.y < controls[i].height)
                return controls[i].objectName
        }
        return ""
    }

    function _activate(name) {
        if (name === "from" || name === "to") {
            var same = layout.pickerOpen && layout.pickerSide === name
            layout.pickerSide = name
            layout.pickerOpen = !same
        } else if (name === "swap") {
            session.choose(Translator.to, Translator.from)
        } else if (name === "close") {
            session.end()
        } else if (name === "ok") {
            session.accept()
        } else if (name === "message") {
            _retry()
        }
    }

    onVisibleChanged: {
        _pressed = ""
        _pointId = -1
    }

    Connections {
        target: strip.visible ? strip._touchArea : null
        onPressed: {
            if (strip._pointId !== -1)
                return
            for (var i = 0; i < touchPoints.length; ++i) {
                var p = strip.mapFromItem(strip._touchArea, touchPoints[i].x, touchPoints[i].y)
                if (p.x >= 0 && p.x < strip.width && p.y >= 0 && p.y < strip.height) {
                    keyboard.interactive = false   // no swipe to another layout
                    strip._pointId = touchPoints[i].pointId
                    strip._pressed = strip._controlAt(touchPoints[i])
                    return
                }
            }
        }
        onUpdated: {
            var p = TouchArea.point(touchPoints, strip._pointId)
            if (p && strip._pressed !== "" && strip._controlAt(p) !== strip._pressed)
                strip._pressed = ""   // slid off: nothing happens on release
        }
        onReleased: {
            if (!TouchArea.point(touchPoints, strip._pointId))
                return
            var control = strip._pressed
            strip._pressed = ""
            strip._pointId = -1
            if (control !== "")
                strip._activate(control)
        }
        onCanceled: {
            if (TouchArea.point(touchPoints, strip._pointId)) {
                keyboard.interactive = true
                strip._pressed = ""
                strip._pointId = -1
            }
        }
    }

    // Portrait: from, swap, to, close; the source and OK; the translation.
    // Landscape: from, swap, to, the source, the translation, OK, close.
    readonly property real _languageWidth: landscapeForm ? _row : (width - 2 * _row) / 2
    readonly property real _textWidth: landscapeForm ? Math.max(0, width - 5 * _row) / 2 : 0

    StripControl {
        id: fromControl
        objectName: "from"
        width: strip._languageWidth
        height: strip._row
        down: strip._pressed === objectName
        label: strip._name(Translator.from)
    }

    StripControl {
        id: swapControl
        objectName: "swap"
        x: fromControl.width
        width: strip._row
        height: strip._row
        down: strip._pressed === objectName
        label: "\u21c4"
    }

    StripControl {
        id: toControl
        objectName: "to"
        x: swapControl.x + swapControl.width
        width: strip._languageWidth
        height: strip._row
        down: strip._pressed === objectName
        label: strip._name(Translator.to)
    }

    StripControl {
        id: closeControl
        objectName: "close"
        x: strip.width - width
        width: strip._row
        height: strip._row
        down: strip._pressed === objectName
        icon: "image://theme/icon-m-dismiss"
    }

    // The text being typed, scrolled so that the cursor shows.
    Item {
        id: sourceArea
        x: strip.landscapeForm ? toControl.x + toControl.width + Theme.paddingSmall : Theme.horizontalPageMargin
        y: strip.landscapeForm ? 0 : strip._row
        width: strip.landscapeForm ? Math.max(0, strip._textWidth - 2 * Theme.paddingSmall)
                                   : Math.max(0, okControl.x - x - Theme.paddingSmall)
        height: strip._row
        clip: true

        readonly property int cursor: strip.field ? strip.field.cursorPosition : 0

        Row {
            height: parent.height
            x: Math.min(0, sourceArea.width - before.width - cursorMark.width)

            Text {
                id: before
                objectName: "sourceBefore"
                height: parent.height
                verticalAlignment: Text.AlignVCenter
                textFormat: Text.PlainText
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.primaryColor
                text: strip.field ? strip.field.surroundingText.substring(0, sourceArea.cursor) + strip.field.preedit
                                  : ""
            }
            Rectangle {
                id: cursorMark
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(2, Math.round(Theme.pixelRatio * 2))
                height: Theme.fontSizeSmall * 1.2
                color: Theme.highlightColor
            }
            Text {
                height: parent.height
                verticalAlignment: Text.AlignVCenter
                textFormat: Text.PlainText
                font: before.font
                color: Theme.primaryColor
                text: strip.field ? strip.field.surroundingText.substring(sourceArea.cursor) : ""
            }
        }
    }

    StripControl {
        id: okControl
        objectName: "ok"
        x: strip.landscapeForm ? closeControl.x - width : strip.width - width
        y: strip.landscapeForm ? 0 : strip._row
        width: strip._row * (strip.landscapeForm ? 1 : 1.5)
        height: strip._row
        down: strip._pressed === objectName
        label: qsTr("OK")
    }

    // The translation, a busy indicator while the model loads, or what went
    // wrong.
    Item {
        id: outputArea
        x: strip.landscapeForm ? toControl.x + toControl.width + strip._textWidth + Theme.paddingSmall
                               : Theme.horizontalPageMargin
        y: strip.landscapeForm ? 0 : 2 * strip._row
        width: strip.landscapeForm ? Math.max(0, okControl.x - x - Theme.paddingSmall)
                                   : Math.max(0, strip.width - 2 * x)
        height: strip._row

        readonly property bool _loading: strip.message === "" && Translator.state === "loading"

        BusyIndicator {
            anchors.verticalCenter: parent.verticalCenter
            size: BusyIndicatorSize.ExtraSmall
            running: strip.visible && outputArea._loading
            visible: outputArea._loading
        }

        // The end of a long translation: what was typed last.
        Label {
            objectName: "translation"
            anchors.fill: parent
            visible: strip.message === "" && !outputArea._loading
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideLeft
            textFormat: Text.PlainText
            font.pixelSize: Theme.fontSizeSmall
            color: Theme.highlightColor
            text: Translator.result === "" ? ""
                  : (strip.landscapeForm ? "\u2192 " : "") + Translator.result.replace(/\n/g, " ")
        }

        StripControl {
            id: messageControl
            objectName: "message"
            anchors.fill: parent
            visible: strip.message !== "" && strip._canRetry
            down: strip._pressed === objectName
        }

        Label {
            anchors.fill: parent
            visible: strip.message !== ""
            verticalAlignment: Text.AlignVCenter
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
            font.pixelSize: Theme.fontSizeExtraSmall
            color: Theme.secondaryHighlightColor
            text: strip.message
        }
    }
}

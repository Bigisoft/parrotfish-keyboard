// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// The translation strip between Jolla's bar and the keys, the layout's first
// row while its session (TranslateSession) is open. Portrait: the text being
// typed with OK; under it the languages, the translation and X. Landscape:
// the same in one row. Touches are read from Jolla's touch area as in
// ../voice/VoicePanel.qml.
// The text is edited as in a text field: a tap places the cursor, its handle
// drags it, a double tap or a long press selects a word, the selection's
// handles drag its ends; Copy, Cut, Paste and Select all then show in place
// of the languages, in portrait of the translation too.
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

    // The control the finger pressed, by name, "source" (the text), or "".
    property string _pressed: ""
    property int _pointId: -1

    // On the text: the handle taken ("cursor", "start", "end", or "": the
    // text itself), where the finger went down (in the touch area) and was
    // last seen, whether it moved, whether it was held (a long press).
    property string _grab: ""
    property real _pressX
    property real _pressY
    property real _pressScroll
    property var _lastPoint: null
    property bool _moved: false
    property bool _held: false
    // The last tap on the text (ms and where), for a double tap.
    property double _lastTap: 0
    property real _lastTapX
    readonly property int _doubleTapTime: Qt.styleHints && Qt.styleHints.mouseDoubleClickInterval > 0
                                          ? Qt.styleHints.mouseDoubleClickInterval : 400
    // A handle held at an end of the line: the way it scrolls (-1, 1), or 0.
    property int _edge: 0
    // How far the line is scrolled (the cursor kept in sight).
    property real _scroll: 0
    readonly property real sourceScroll: _scroll
    // Paste and Select all, after a long press on the cursor's handle or
    // where there is no word.
    property bool _pasteControls: false

    // Copy, Cut, Paste and Select all, in place of the languages (portrait:
    // of all of row 2 but X, for targets wide enough): Copy and Cut with a
    // selection, Paste with something on the clipboard (as
    // Silica's fields), Select all with text.
    readonly property var _editNames: {
        if (field === null || (!field.hasSelection && !_pasteControls))
            return []
        var names = field.hasSelection ? ["copy", "cut"] : []
        if (Clipboard.text)
            names.push("paste")
        if (field.text !== "")
            names.push("selectAll")
        return names
    }
    readonly property bool editControls: _editNames.length > 0
    readonly property real _editWidth: (landscapeForm ? 3 * _row : closeControl.x) / Math.max(1, _editNames.length)

    function _controlAt(point) {
        var controls = [fromControl, swapControl, toControl, copyControl, cutControl, pasteControl,
                        selectAllControl, closeControl, okControl, messageControl]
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
        } else if (name === "copy") {
            session.copy()
        } else if (name === "cut") {
            session.cut()
        } else if (name === "paste") {
            _pasteControls = false
            session.paste()
        } else if (name === "selectAll") {
            _pasteControls = false
            session.selectAll()
        }
    }

    onVisibleChanged: {
        if (_pressed === "source" && _moved && _grab !== "" && session)
            session.editEnd()
        _pressed = ""
        _pointId = -1
        _grab = ""
        _edge = 0
        _lastTap = 0
        _scroll = 0
        _pasteControls = false
        holdTimer.stop()
    }

    // Where character `index` of the text starts, from the line's start.
    function _advance(index) {
        if (!field || index <= 0)
            return 0
        return metrics.advanceWidth(field.text.substring(0, index))
    }

    // Where character `index` of the text (field.text, the word being typed
    // included) shows on the source line, from its left edge.
    function sourceX(index) {
        return _advance(index) - _scroll
    }

    // The position in the text nearest to `point` (in the touch area), on
    // the line as scrolled; never inside a character (StripField.boundary).
    function _indexAt(point) {
        var text = field.text
        var x = sourceArea.mapFromItem(_touchArea, point.x, point.y).x + _scroll
        var low = 0, high = text.length
        while (low < high) {
            var middle = Math.ceil((low + high) / 2)
            if (_advance(middle) <= x)
                low = middle
            else
                high = middle - 1
        }
        if (low < text.length && _advance(low + 1) - x < x - _advance(low))
            ++low
        var before = field.boundary(low, -1), after = field.boundary(low, 1)
        return after !== before && _advance(after) - x < x - _advance(before) ? after : before
    }

    // `point` (in the touch area) is on the source line, not a control.
    function _onSource(point) {
        var p = sourceArea.mapFromItem(_touchArea, point.x, point.y)
        return p.y >= 0 && p.y < sourceArea.height && p.x >= -Theme.horizontalPageMargin
                && p.x < sourceArea.width + Theme.paddingSmall
    }

    // The handle under `point`: "cursor", "start", "end", or "". Handles are
    // taken below the text, within half a row of them.
    function _handleAt(point) {
        var p = sourceArea.mapFromItem(_touchArea, point.x, point.y)
        if (p.y < sourceArea.height / 2 + Theme.paddingSmall)
            return ""
        var handles = field.hasSelection ? [["start", field.selectionStart], ["end", field.selectionEnd]]
                                         : (cursorHandle.visible ? [["cursor", sourceArea.cursor]] : [])
        var found = "", nearest = _row / 2
        for (var i = 0; i < handles.length; ++i) {
            var distance = Math.abs(sourceX(handles[i][1]) - p.x)
            if (distance < nearest) {
                nearest = distance
                found = handles[i][0]
            }
        }
        return found
    }

    // The line scrolled so that the cursor shows.
    function _follow() {
        if (!field)
            return
        var cursor = _advance(sourceArea.cursor)
        var room = Math.max(0, sourceArea.width - Theme.paddingSmall)
        var scroll = _scroll
        if (cursor - scroll > room)
            scroll = cursor - room
        if (cursor < scroll)
            scroll = cursor
        _scrollTo(scroll)
    }
    function _scrollTo(scroll) {
        var most = Math.max(0, _advance(field ? field.text.length : 0) + Theme.paddingSmall - sourceArea.width)
        _scroll = Math.max(0, Math.min(scroll, most))
    }

    // The handle taken goes to `point`: the cursor, or the end of the
    // selection it holds (the ends never cross).
    // Through the session, which first puts in a word typed meanwhile with
    // another finger.
    function _dragTo(point) {
        var index = _indexAt(point)
        if (_grab === "cursor") {
            session.moveCursor(index, index)
        } else if (_grab === "start") {
            var end = field.selectionEnd
            session.moveCursor(end, index < end ? index : field.boundary(end - 1, -1))
        } else if (_grab === "end") {
            var start = field.selectionStart
            session.moveCursor(start, index > start ? index : field.boundary(start + 1, 1))
        }
    }

    function _sourcePressed(point) {
        _pressed = "source"
        _grab = _handleAt(point)
        _pressX = point.x
        _pressY = point.y
        _pressScroll = _scroll
        _lastPoint = { "x": point.x, "y": point.y }
        _moved = false
        _held = false
        _edge = 0
        _pasteControls = false
        holdTimer.restart()
    }

    function _sourceMoved(point) {
        if (!_moved) {
            if (Math.abs(point.x - _pressX) < Theme.startDragDistance
                    && Math.abs(point.y - _pressY) < Theme.startDragDistance)
                return
            _moved = true
            holdTimer.stop()
            if (_grab !== "")
                session.editBegin()   // the word being typed goes in first
        }
        _lastPoint = { "x": point.x, "y": point.y }
        if (_grab === "") {
            _scrollTo(_pressScroll - (point.x - _pressX))   // the line follows the finger
            return
        }
        var x = sourceArea.mapFromItem(_touchArea, point.x, point.y).x
        var zone = Theme.paddingLarge
        _edge = x < zone ? -1 : (x > sourceArea.width - zone ? 1 : 0)
        _dragTo(point)
    }

    function _sourceReleased(point, canceled) {
        holdTimer.stop()
        var grab = _grab, moved = _moved, held = _held
        _grab = ""
        _edge = 0
        if (moved && grab !== "")
            session.editEnd()
        else if (!moved && !held && !canceled)
            _tap(point)
    }

    // A tap places the cursor; a second one at the same place soon after
    // selects the word there.
    function _tap(point) {
        var index = _indexAt(point)
        var now = Date.now()
        if (now - _lastTap < _doubleTapTime && Math.abs(point.x - _lastTapX) < Theme.startDragDistance) {
            _lastTap = 0
            session.selectWordAt(index)
            return
        }
        _lastTap = now
        _lastTapX = point.x
        session.moveCursor(index, index)
    }

    // Held still: on the cursor's handle Paste and Select all show, on the
    // text the word there is selected.
    function _hold() {
        if (_pressed !== "source" || _moved)
            return
        _held = true
        _lastTap = 0
        if (_grab === "cursor") {
            _pasteControls = true
        } else if (_grab === "") {
            session.selectWordAt(_indexAt(_lastPoint))
            if (!field.hasSelection)
                _pasteControls = true   // no word there: Paste and Select all
        }
    }

    Timer {
        id: holdTimer
        interval: strip.layout && strip.layout.longPressDelay > 0 ? strip.layout.longPressDelay : 400
        onTriggered: strip._hold()
    }

    // A handle held at an end of the line scrolls it.
    Timer {
        interval: 50
        repeat: true
        running: strip._edge !== 0 && strip._pressed === "source" && strip._grab !== ""
        onTriggered: {
            strip._scrollTo(strip._scroll + strip._edge * Theme.paddingMedium)
            strip._dragTo(strip._lastPoint)
        }
    }

    Connections {
        target: strip.field
        onTextChanged: {
            strip._pasteControls = false
            strip._follow()
        }
        onCursorPositionChanged: {
            strip._pasteControls = false
            strip._follow()
        }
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
                    if (strip._pressed === "" && strip.field && strip._onSource(touchPoints[i]))
                        strip._sourcePressed(touchPoints[i])
                    return
                }
            }
        }
        onUpdated: {
            var p = TouchArea.point(touchPoints, strip._pointId)
            if (p && strip._pressed === "source")
                strip._sourceMoved(p)
            else if (p && strip._pressed !== "" && strip._controlAt(p) !== strip._pressed)
                strip._pressed = ""   // slid off: nothing happens on release
        }
        onReleased: {
            var p = TouchArea.point(touchPoints, strip._pointId)
            if (!p)
                return
            var control = strip._pressed
            strip._pressed = ""
            strip._pointId = -1
            keyboard.interactive = true
            if (control === "source")
                strip._sourceReleased(p, false)
            else if (control !== "")
                strip._activate(control)
        }
        onCanceled: {
            var p = TouchArea.point(touchPoints, strip._pointId)
            if (p) {
                var control = strip._pressed
                keyboard.interactive = true
                strip._pressed = ""
                strip._pointId = -1
                if (control === "source")
                    strip._sourceReleased(p, true)
            }
        }
    }

    // Portrait: the source and OK; from, swap, to, the translation, close.
    // Landscape: from, swap, to, the source, the translation, OK, close.
    readonly property real _textWidth: landscapeForm ? Math.max(0, width - 5 * _row) / 2 : 0
    // Where the row of the languages, the edit controls, the translation
    // and close starts.
    readonly property real _secondRow: landscapeForm ? 0 : _row

    // In portrait a code longer than two letters shows in full (ZH-HANS and
    // ZH-HANT differ only at the end).
    function _codeWidth(label) {
        var font = metrics.font   // again once the font is known
        return landscapeForm ? _row : Math.max(_row, Math.ceil(metrics.advanceWidth(label)) + 3 * Theme.paddingSmall)
    }

    StripControl {
        id: fromControl
        visible: !strip.editControls
        objectName: "from"
        y: strip._secondRow
        width: strip._codeWidth(label)
        height: strip._row
        down: strip._pressed === objectName
        label: Translator.from.toUpperCase()
    }

    StripControl {
        id: swapControl
        visible: !strip.editControls
        objectName: "swap"
        x: fromControl.width
        y: strip._secondRow
        width: strip._row
        height: strip._row
        down: strip._pressed === objectName
        label: "\u21c4"
    }

    StripControl {
        id: toControl
        visible: !strip.editControls
        objectName: "to"
        x: swapControl.x + swapControl.width
        y: strip._secondRow
        width: strip._codeWidth(label)
        height: strip._row
        down: strip._pressed === objectName
        label: Translator.to.toUpperCase()
    }

    // Copy, Cut, Paste and Select all (while there is a selection; after a
    // long press on the cursor's handle Paste and Select all), in place of
    // the languages (and the translation: outputArea).
    StripControl {
        id: copyControl
        objectName: "copy"
        visible: strip.editControls && strip._editNames.indexOf(objectName) >= 0
        x: Math.max(0, strip._editNames.indexOf(objectName)) * strip._editWidth
        y: strip._secondRow
        width: strip._editWidth
        height: strip._row
        down: strip._pressed === objectName
        fontSize: strip.landscapeForm ? Theme.fontSizeExtraSmall : Theme.fontSizeSmall
        label: qsTr("Copy")
    }

    StripControl {
        id: cutControl
        objectName: "cut"
        visible: strip.editControls && strip._editNames.indexOf(objectName) >= 0
        x: Math.max(0, strip._editNames.indexOf(objectName)) * strip._editWidth
        y: strip._secondRow
        width: strip._editWidth
        height: strip._row
        down: strip._pressed === objectName
        fontSize: strip.landscapeForm ? Theme.fontSizeExtraSmall : Theme.fontSizeSmall
        label: qsTr("Cut")
    }

    StripControl {
        id: pasteControl
        objectName: "paste"
        visible: strip.editControls && strip._editNames.indexOf(objectName) >= 0
        x: Math.max(0, strip._editNames.indexOf(objectName)) * strip._editWidth
        y: strip._secondRow
        width: strip._editWidth
        height: strip._row
        down: strip._pressed === objectName
        fontSize: strip.landscapeForm ? Theme.fontSizeExtraSmall : Theme.fontSizeSmall
        label: qsTr("Paste")
    }

    StripControl {
        id: selectAllControl
        objectName: "selectAll"
        visible: strip.editControls && strip._editNames.indexOf(objectName) >= 0
        x: Math.max(0, strip._editNames.indexOf(objectName)) * strip._editWidth
        y: strip._secondRow
        width: strip._editWidth
        height: strip._row
        down: strip._pressed === objectName
        fontSize: strip.landscapeForm ? Theme.fontSizeExtraSmall : Theme.fontSizeSmall
        label: strip.landscapeForm ? qsTr("All") : qsTr("Select all")
    }

    StripControl {
        id: closeControl
        objectName: "close"
        x: strip.width - width
        y: strip._secondRow
        width: strip._row
        height: strip._row
        down: strip._pressed === objectName
        icon: "image://theme/icon-m-dismiss"
    }

    // The text being typed (the word being typed included), scrolled so
    // that the cursor shows; the selection highlighted; the handles below.
    Item {
        id: sourceArea
        objectName: "source"
        x: strip.landscapeForm ? toControl.x + toControl.width + Theme.paddingSmall : Theme.horizontalPageMargin
        width: strip.landscapeForm ? Math.max(0, strip._textWidth - 2 * Theme.paddingSmall)
                                   : Math.max(0, okControl.x - x - Theme.paddingSmall)
        height: strip._row
        clip: true
        onWidthChanged: strip._follow()

        // The cursor, in the text shown: after the word being typed.
        readonly property int cursor: strip.field ? strip.field.cursorPosition + strip.field.preedit.length : 0
        readonly property bool selecting: strip.field !== null && strip.field.hasSelection
        // The handles hang from the text's foot, inside this row also with
        // a large font.
        readonly property real handleY: Math.min(cursorMark.y + cursorMark.height, height - cursorHandle.height)

        FontMetrics {
            id: metrics
            font: sourceText.font
        }

        Item {
            x: -strip._scroll
            width: sourceText.width
            height: parent.height

            Rectangle {
                objectName: "selection"
                visible: sourceArea.selecting
                x: strip._advance(strip.field ? strip.field.selectionStart : 0)
                y: cursorMark.y
                width: strip._advance(strip.field ? strip.field.selectionEnd : 0) - x
                height: cursorMark.height
                color: Theme.highlightBackgroundColor
                opacity: Theme.highlightBackgroundOpacity
            }

            Text {
                id: sourceText
                objectName: "sourceText"
                height: parent.height
                verticalAlignment: Text.AlignVCenter
                textFormat: Text.PlainText
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.primaryColor
                text: strip.field ? strip.field.text : ""
            }

            Rectangle {
                id: cursorMark
                visible: !sourceArea.selecting
                x: strip._advance(sourceArea.cursor) - width / 2
                y: Math.round((parent.height - height) / 2)
                width: Math.max(2, Math.round(Theme.pixelRatio * 2))
                height: Math.round(Theme.fontSizeSmall * 1.2)
                color: Theme.highlightColor
            }

            StripHandle {
                id: cursorHandle
                objectName: "cursorHandle"
                visible: strip.field !== null && strip.field.text !== "" && !sourceArea.selecting
                position: cursorMark.x + cursorMark.width / 2
                y: sourceArea.handleY
                down: strip._grab === "cursor" && strip._moved
            }
            StripHandle {
                objectName: "startHandle"
                visible: sourceArea.selecting
                position: strip._advance(strip.field ? strip.field.selectionStart : 0)
                y: sourceArea.handleY
                down: strip._grab === "start"
            }
            StripHandle {
                objectName: "endHandle"
                visible: sourceArea.selecting
                position: strip._advance(strip.field ? strip.field.selectionEnd : 0)
                y: sourceArea.handleY
                down: strip._grab === "end"
            }
        }
    }

    StripControl {
        id: okControl
        objectName: "ok"
        x: strip.landscapeForm ? closeControl.x - width : strip.width - width
        width: strip._row * (strip.landscapeForm ? 1 : 1.5)
        height: strip._row
        down: strip._pressed === objectName
        label: qsTr("OK")
    }

    // The translation, a busy indicator while the model loads, or what went
    // wrong. In portrait the edit controls take its place: a message to
    // retry is never under them.
    Item {
        id: outputArea
        visible: strip.landscapeForm || !strip.editControls
        x: toControl.x + toControl.width + strip._textWidth + Theme.paddingSmall
        y: strip._secondRow
        width: Math.max(0, (strip.landscapeForm ? okControl.x : closeControl.x) - x - Theme.paddingSmall)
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

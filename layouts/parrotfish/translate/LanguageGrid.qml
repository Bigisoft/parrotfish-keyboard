// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// The strip's From and To picker, in place of the key rows: the installed
// languages and English, by their own names with the English name under
// each. A tap picks, a drag scrolls. Touches are read from
// Jolla's touch area as in ../voice/VoicePanel.qml.
import QtQuick 2.6
import Sailfish.Silica 1.0
import Parrotfish.Keyboard 1.0
import "../toucharea.js" as TouchArea

Item {
    id: grid
    objectName: "languageGrid"

    property Item layout: null

    readonly property QtObject session: layout ? layout.translateSession : null
    // Sorted by the languages' own names (Translator.languages is by code).
    readonly property var codes: {
        var sorted = Array.prototype.slice.call(Translator.languages)
        sorted.sort(function(a, b) {
            return Translator.nativeName(a).localeCompare(Translator.nativeName(b))
        })
        return sorted
    }
    readonly property string side: layout ? layout.pickerSide : "from"
    readonly property int columns: layout && !layout.portraitMode ? 6 : 3
    readonly property real _cellWidth: width / columns
    readonly property real _cellHeight: Theme.itemSizeExtraSmall
    readonly property real _maxScroll: Math.max(0, cells.height - height)

    width: parent ? parent.width : 0
    clip: true

    property Item _touchArea: null
    Component.onCompleted: _touchArea = typeof keyboard !== "undefined" ? TouchArea.find(keyboard) : null

    property string _pressed: ""   // the language under the finger, or ""
    property int _pointId: -1
    property real _pressY
    property real _pressScroll
    property bool _dragged: false
    property real _scroll: 0

    onVisibleChanged: {
        _pressed = ""
        _pointId = -1
        _scroll = 0
    }

    function _codeAt(point) {
        var p = cells.mapFromItem(_touchArea, point.x, point.y)
        var column = Math.floor(p.x / _cellWidth), row = Math.floor(p.y / _cellHeight)
        var i = row * columns + column
        return column >= 0 && column < columns && row >= 0 && i < codes.length ? codes[i] : ""
    }

    // The other side's language: the two swap.
    function _pick(code) {
        var from = Translator.from, to = Translator.to
        if (side === "from") {
            to = code === to ? from : to
            from = code
        } else {
            from = code === from ? to : from
            to = code
        }
        layout.pickerOpen = false
        session.choose(from, to)
    }

    Connections {
        target: grid.visible ? grid._touchArea : null
        onPressed: {
            if (grid._pointId !== -1)
                return
            for (var i = 0; i < touchPoints.length; ++i) {
                var p = grid.mapFromItem(grid._touchArea, touchPoints[i].x, touchPoints[i].y)
                if (p.x >= 0 && p.x < grid.width && p.y >= 0 && p.y < grid.height) {
                    keyboard.interactive = false   // no swipe to another layout
                    grid._pointId = touchPoints[i].pointId
                    grid._pressY = touchPoints[i].y
                    grid._pressScroll = grid._scroll
                    grid._dragged = false
                    grid._pressed = grid._codeAt(touchPoints[i])
                    return
                }
            }
        }
        onUpdated: {
            var p = TouchArea.point(touchPoints, grid._pointId)
            if (!p)
                return
            if (!grid._dragged && Math.abs(p.y - grid._pressY) < Theme.startDragDistance) {
                if (grid._codeAt(p) !== grid._pressed)
                    grid._pressed = ""
                return
            }
            grid._dragged = true
            grid._pressed = ""
            grid._scroll = Math.max(0, Math.min(grid._maxScroll, grid._pressScroll - (p.y - grid._pressY)))
        }
        onReleased: {
            if (!TouchArea.point(touchPoints, grid._pointId))
                return
            var code = grid._pressed
            grid._pressed = ""
            grid._pointId = -1
            if (code !== "")
                grid._pick(code)
        }
        onCanceled: {
            if (TouchArea.point(touchPoints, grid._pointId)) {
                keyboard.interactive = true
                grid._pressed = ""
                grid._pointId = -1
            }
        }
    }

    Grid {
        id: cells
        y: -grid._scroll
        columns: grid.columns

        Repeater {
            model: grid.visible ? grid.codes : []
            StripControl {
                objectName: "lang_" + modelData
                width: grid._cellWidth
                height: grid._cellHeight
                down: grid._pressed === modelData
                chosen: modelData === (grid.side === "from" ? Translator.from : Translator.to)
                label: Translator.nativeName(modelData)
                secondary: Translator.englishName(modelData) !== label ? Translator.englishName(modelData) : ""
            }
        }
    }
}

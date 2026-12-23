// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// No layout swipe while two fingers are down (fast typing: the next key
// before the last one lifts). Jolla's keyboard, a PagedView, follows the
// fingers as one mouse: with two down, a move of one is measured from the
// other's press, the swipe takes the touch and Jolla's touch area isn't told
// (KeyTouches.qml): a letter is lost, the layout slides, or a key stays
// pressed until its long-press menu opens. Jolla's own guard (handlePressed:
// two touch points) misses it, as the first key is typed and its point
// dropped before the count. Turning `interactive` off also drops the press
// the pager tracks.
import QtQuick 2.6
import "toucharea.js" as TouchArea

Item {
    id: guard

    property bool active: true      // this layout is the one shown
    property QtObject area: null    // toucharea.js: find()
    property QtObject pager: null   // Jolla's keyboard
    property bool _off: false       // turned off here

    Component.onCompleted: if (!area && pager) area = TouchArea.find(pager)
    onActiveChanged: if (!active) _release()

    KeyTouches {
        id: touches
        area: guard.area
        pager: guard.pager
        onPressed: guard._check()
        onReleased: guard._check()
    }

    Connections {
        // Jolla's keyboard turns it on when its own touch points are gone,
        // which can be before the fingers are.
        target: guard._off ? guard.pager : null
        onInteractiveChanged: guard._check()
    }

    function reset() {
        touches.reset()
        _release()
    }

    function _check() {
        if (!active || !pager)
            return
        if (touches.held >= 2)
            _off = true
        if (!_off)
            return
        if (touches.held === 0)
            _release()
        else if (pager.interactive)
            pager.interactive = false
    }

    function _release() {
        if (!_off)
            return
        _off = false
        if (pager)
            pager.interactive = true   // as Jolla's handleReleased()
    }
}

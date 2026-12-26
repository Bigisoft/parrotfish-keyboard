// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// The text editing panel's session with the input handler: the layout
// calls begin() as the panel opens and end() as it closes. The handler
// treats the panel as the slide on the spacebar (cursorSlideBegin: the
// word being typed goes in as typed, no word is taken back while the
// cursor moves). A handler may refuse (canSlideCursor: the Chinese one
// during a composition); the plain one has neither call.
import QtQuick 2.6

QtObject {
    id: session

    // The handler told of the open panel, or null.
    property var _handler: null

    function _allows(handler) {
        return !(handler && typeof handler.canSlideCursor === "function" && !handler.canSlideCursor())
    }

    // false: the handler refuses, the panel stays shut.
    function begin(handler) {
        if (!_allows(handler))
            return false
        if (handler && typeof handler.cursorSlideBegin === "function") {
            handler.cursorSlideBegin()
            _handler = handler
        }
        return true
    }

    function end() {
        var handler = _handler
        _handler = null
        if (handler && typeof handler.cursorSlideEnd === "function")
            handler.cursorSlideEnd()
    }

    // Before the panel sends a key: a word still in preedit goes in first,
    // as a TextEdit doesn't commit a preedit when the cursor moves.
    function beforeKeys() {
        if (_handler && typeof _handler.preedit === "string" && _handler.preedit !== "")
            _handler.cursorSlideBegin()
    }
}

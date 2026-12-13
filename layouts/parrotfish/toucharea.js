// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
.pragma library

// Jolla's touch area (a MultiPointTouchArea): a child of the keyboard,
// searched two levels deep.
function find(item, depth) {
    var children = item ? item.children : null
    if (!children || (depth || 0) > 2)
        return null
    for (var i = 0; i < children.length; ++i) {
        if (children[i].maximumTouchPoints !== undefined && children[i].mouseEnabled !== undefined)
            return children[i]
    }
    for (i = 0; i < children.length; ++i) {
        var found = find(children[i], (depth || 0) + 1)
        if (found)
            return found
    }
    return null
}

// The touch point `pointId` among `points`, or null.
function point(points, pointId) {
    for (var i = 0; i < points.length; ++i) {
        if (points[i].pointId === pointId)
            return points[i]
    }
    return null
}

// `item` is `ancestor` or inside it.
function within(item, ancestor) {
    for (; item; item = item.parent) {
        if (item === ancestor)
            return true
    }
    return false
}

.pragma library
// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// A small loop drawn on a key during a swipe (SwipeTyping.qml): it doubles
// the key's letter.

// How much travel a loop may take, how far it turns, how close it comes
// back, in key widths (the turn in radians).
var travel = 3.5
var turn = 1.5 * Math.PI
var close = 0.5

// A loop's area, at least this share of its bounding square: a round loop
// has 0.79, a stroke there and back (p-o-p) almost none.
var round = 0.3

// Whether points from..to of `path`, closed, enclose a round area.
function _round(path, from, to) {
    var area = 0, minX = path[2 * from], maxX = minX, minY = path[2 * from + 1], maxY = minY
    for (var i = from; i <= to; ++i) {
        var j = i < to ? i + 1 : from
        area += path[2 * i] * path[2 * j + 1] - path[2 * j] * path[2 * i + 1]
        minX = Math.min(minX, path[2 * i])
        maxX = Math.max(maxX, path[2 * i])
        minY = Math.min(minY, path[2 * i + 1])
        maxY = Math.max(maxY, path[2 * i + 1])
    }
    var size = Math.max(maxX - minX, maxY - minY)
    return size > 0 && Math.abs(area) / 2 >= round * size * size
}

// Whether segments p1-p2 and p3-p4 cross.
function _cross(x1, y1, x2, y2, x3, y3, x4, y4) {
    var d = (x2 - x1) * (y4 - y3) - (y2 - y1) * (x4 - x3)
    if (d === 0)
        return false
    var t = ((x3 - x1) * (y4 - y3) - (y3 - y1) * (x4 - x3)) / d
    var u = ((x3 - x1) * (y2 - y1) - (y3 - y1) * (x2 - x1)) / d
    return t > 0 && t <= 1 && u >= 0 && u < 1
}

// The loop that ends at the last point of `path` (x, y, x, y...) and starts
// after point `after`, as {from, to} point indices; null if none. It comes
// back near its start, or crosses its own path (few points: a quick loop).
function find(path, after, keyWidth) {
    var last = path.length / 2 - 1
    var turned = 0, travelled = 0, angle = null
    var minX = path[2 * last], maxX = minX, minY = path[2 * last + 1], maxY = minY
    for (var i = last; i > after; --i) {
        var dx = path[2 * i] - path[2 * i - 2], dy = path[2 * i + 1] - path[2 * i - 1]
        var step = Math.sqrt(dx * dx + dy * dy)
        if (step < 0.02 * keyWidth)
            continue
        travelled += step
        if (travelled > travel * keyWidth)
            return null
        var a = Math.atan2(dy, dx)
        if (angle !== null) {
            var d = angle - a
            while (d > Math.PI)
                d -= 2 * Math.PI
            while (d <= -Math.PI)
                d += 2 * Math.PI
            turned += d
        }
        angle = a
        var x = path[2 * i - 2], y = path[2 * i - 1]
        // A crossing: the loop starts between this point and the next.
        var inner = Math.max(maxX - minX, maxY - minY)
        var crossed = i < last - 1 && _cross(path[2 * last - 2], path[2 * last - 1], path[2 * last], path[2 * last + 1],
                                             x, y, path[2 * i], path[2 * i + 1])
        minX = Math.min(minX, x)
        maxX = Math.max(maxX, x)
        minY = Math.min(minY, y)
        maxY = Math.max(maxY, y)
        var size = Math.max(maxX - minX, maxY - minY)
        var gap = Math.sqrt(Math.pow(x - path[2 * last], 2) + Math.pow(y - path[2 * last + 1], 2))
        if (Math.abs(turned) < turn)
            continue
        if (crossed && inner >= 0.2 * keyWidth && inner <= 1.3 * keyWidth && _round(path, i, last - 1))
            return {"from": i, "to": last}
        if (gap < close * keyWidth && size >= 0.2 * keyWidth && size <= 1.3 * keyWidth && _round(path, i - 1, last))
            return {"from": i - 1, "to": last}
    }
    return null
}

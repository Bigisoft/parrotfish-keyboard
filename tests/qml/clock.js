.pragma library
// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// Stand-in for plugin/qml/clock.js: real time plus what the tests let pass.

var skew = 0

function now() {
    return Date.now() + skew
}

function advance(ms) {
    skew += ms
}

.pragma library
// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// The handlers' clock for their time windows (the tests put a stand-in in
// its place that they can move on).

function now() {
    return Date.now()
}

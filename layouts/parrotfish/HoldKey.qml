// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// A function key that tells a tap from a long press: held() after `delay`
// ms with the finger down (felt as the popper's long press), tapped() on
// lifting before that. Jolla's touch area still calls clicked() after a
// long press; it is not a tap then.
import QtQuick 2.6
import com.jolla.keyboard 1.0
import "../.."

FunctionKey {
    id: holdKey

    property int delay: 500
    // false: a long press does nothing, not even felt (a key that refuses
    // this touch).
    property bool holdable: true
    // The finger that pressed the key is still down: a long press stays one
    // until it lifts, also if it slides off the key and back. The default
    // knows no more than the key: down while pressed.
    property bool fingerDown: pressed
    property bool _held: false

    signal held()
    signal tapped()

    onPressedChanged: {
        if (pressed) {
            if (!_held)
                hold.restart()
        } else {
            hold.stop()
        }
    }
    onFingerDownChanged: if (!fingerDown) _held = false
    onClicked: if (!_held) tapped()

    Timer {
        id: hold
        interval: holdKey.delay
        onTriggered: {
            if (!holdKey.holdable)
                return
            holdKey._held = true
            if (typeof SampleCache !== "undefined")
                SampleCache.play("/usr/share/sounds/jolla-ambient/stereo/keyboard_letter.wav")
            if (typeof buttonPressEffect !== "undefined")
                buttonPressEffect.play()
            holdKey.held()
        }
    }
}

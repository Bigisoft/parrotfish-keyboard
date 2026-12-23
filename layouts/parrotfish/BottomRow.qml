// SPDX-FileCopyrightText: Jolla Ltd.
// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: BSD-3-Clause AND LGPL-2.1-or-later
//
// The bottom row of the Parrotfish layouts. Based on SpacebarRow.qml of
// jolla-keyboard 0.10.4 (Jolla Ltd., BSD-3-Clause). Changes: comma and
// period with a KeyBackground, a LongPressHint and the typing languages'
// signs on long press (the comma's too); the layout's gap; the widths set
// by the layout; the mic glyph; the numpad's 0 and a sign after the
// spacebar; the Cyrillic layouts' - or ' after the symbol key, as on
// Jolla's ru.qml, bg.qml and uk.qml, with more signs on long press;
// full-width ， and 。 on the pinyin layout; the slide on the spacebar that
// moves the cursor.
import QtQuick 2.6
import Sailfish.Silica 1.0
import com.meego.maliitquick 1.0
import com.jolla.keyboard 1.0
import Parrotfish.Keyboard 1.0
import "../.."
import "arrangements.js" as Arrangements

KeyboardRow {
    id: bottomRow

    splitIndex: 4   // the extra key counts, shown or not

    // The layout's gap instead of Jolla's paddingMedium, so that the rows line up.
    Component.onCompleted: {
        for (var i = 0; i < children.length; ++i) {
            var key = children[i]
            for (var j = 0; j < key.children.length; ++j) {
                var item = key.children[j]
                if (item.radius !== undefined && item.styled === undefined && item.anchors
                        && item.anchors.margins === Theme.paddingMedium)
                    item.anchors.margins = Qt.binding(function() {
                        return bottomRow.parent && bottomRow.parent.keyGap !== undefined
                                ? bottomRow.parent.keyGap : Theme.paddingMedium
                    })
            }
        }
    }

    readonly property var _punctuation: parent && parent.punctuation !== undefined ? parent.punctuation : null
    // Chinese full-width signs (the pinyin layout), not where only Latin belongs.
    readonly property bool _chinese: !!parent && parent.script === "Hans" && !parent.latinField
    readonly property bool _numpad: !!parent && parent.numpadShown === true
    readonly property var _numpadSpec: parent && parent.numpad !== undefined ? parent.numpad : Arrangements.numpad
    readonly property string _numpadBottom: _numpadSpec.bottom
    readonly property var _numpadMore: parent && parent.arrangementKey !== undefined
                                       ? Arrangements.numpadMore[parent.arrangementKey] || {} : {}
    readonly property bool _voice: !!parent && parent.voiceEnabled === true
    // The spacebar label's room clear of the mic: centred on the key, or
    // beside the mic (_spaceBesideMic: between the space cursor's left
    // arrow and the mic).
    property bool _spaceBesideMic: false
    property Item _spaceLabel: null
    property real _spaceLabelX: 0   // Jolla's
    readonly property bool _besideMic: _voice && _spaceBesideMic
    readonly property real _besideX: Math.max(_spaceLabelX, spaceCursor.arrowRoom + Theme.paddingSmall)
    readonly property real _spaceTextWidth: !_spaceLabel ? 0
                                            : _voice ? space.width - 2 * (Theme.paddingLarge + mic.width + Theme.paddingSmall)
                                            : space.width - 2 * _spaceLabelX
    readonly property real _spaceTextWidthBeside: _spaceLabel && _voice ? mic.x - Theme.paddingSmall - _besideX
                                                                        : _spaceTextWidth
    // Other scripts: the spacebar's label, the layout's rowsLabel or a
    // shorter form of it (rowsShortLabels, shortest last).
    readonly property var _spaceForms: {
        var layout = parent
        if (!layout || typeof layout.rowsLabel !== "string" || layout.rowsLabel === "")
            return []
        var forms = [layout.rowsLabel], shorter = layout.rowsShortLabels || []
        for (var i = 0; i < shorter.length; i++)
            forms.push(shorter[i])
        return forms
    }
    on_SpaceFormsChanged: _fitSpaceLabel()
    on_SpaceTextWidthChanged: _fitSpaceLabel()
    on_SpaceTextWidthBesideChanged: _fitSpaceLabel()
    Connections {
        target: bottomRow._spaceLabel
        onHeightChanged: bottomRow._fitSpaceLabel()
    }
    TextMetrics { id: spaceMetrics }

    // The form shown largest (the first on a tie); the shortest if none is
    // readable. Centred unless only the room beside the mic shows it that large.
    function _fitSpaceLabel() {
        var forms = _spaceForms
        if (!_spaceLabel || forms.length === 0)
            return
        var beside = _spaceTextWidthBeside
        var best = 0, size = _spaceTextSize(forms[0], beside)
        for (var i = 1; i < forms.length - 1; i++) {
            var s = _spaceTextSize(forms[i], beside)
            if (Math.floor(s) > Math.floor(size)) {
                best = i
                size = s
            }
        }
        if (size >= 0 && size < Theme.fontSizeExtraSmall && forms.length > 1) {
            best = forms.length - 1
            size = _spaceTextSize(forms[best], beside)
        }
        _spaceBesideMic = Math.floor(_spaceTextSize(forms[best], _spaceTextWidth)) < Math.floor(size)
        if (size > 0 && _spaceLabel.font.pixelSize !== Math.floor(size))
            _spaceLabel.font.pixelSize = Math.floor(size)
        if (space.languageLabel !== forms[best])
            space.languageLabel = forms[best]
    }

    // The pixel size at which text ("<br>" between lines) fits `room` in the
    // spacebar's label, at most Jolla's; -1 if it can't be measured.
    function _spaceTextSize(text, room) {
        var label = _spaceLabel
        if (room <= 0 || label.height <= 0)
            return -1
        var lines = text.split("<br>")
        var size = Theme.fontSizeSmall   // Jolla's
        spaceMetrics.font.family = label.font.family
        spaceMetrics.font.pixelSize = size
        var widest = 0
        for (var i = 0; i < lines.length; i++) {
            spaceMetrics.text = lines[i]
            widest = Math.max(widest, spaceMetrics.advanceWidth)
        }
        return Math.min(size, size * room / Math.max(1, widest),
                        size * label.height / (lines.length * spaceMetrics.height))
    }
    // The letters' width, from the layout's last relayout().
    property real _letterWidth: 0

    // Outside split landscape. Set when the layout sizes the rows: bindings
    // may not have followed the setting or the layout's width yet.
    function _setWidths() {
        var percent = parent && parent.spaceWidthPercent !== undefined ? parent.spaceWidthPercent : 100
        var widest = parent && parent.spaceWidthMaxPercent !== undefined ? parent.spaceWidthMaxPercent : 100
        var unit = _numpad ? width / _numpadSpec.units : width / 10
        // Narrow Shift and Backspace (a key more in the last row): comma and period as wide
        // as the letters; at the widest spacebar, comma and period under the
        // first and last letter of the row above, narrower from there.
        var narrow = !_numpad && !extra.active && !!parent && parent.narrowEnds === true
        var punctuation = splitActive ? punctuationKeyWidth
                        : narrow && _letterWidth > 0 ? Math.min(unit, _letterWidth) : unit
        var space = (width - 2 * (functionKeyWidth + punctuationKeyWidth)) * percent / 100
        var letters = narrow ? parent.row3Letters() : 0
        var under = letters > 2 ? (width - letters * punctuation) / 2 : narrow ? parent.endWidth() : 0
        // The numpad's 0 under its 8: the ends 1.5 keys wide, as 1/2 and Backspace.
        var end = splitActive ? functionKeyWidth : _numpad ? unit * 1.5
                : narrow ? under + Math.max(0, (width - 2 * (under + punctuation)) * (widest - percent) / (2 * widest))
                : Math.max(shiftKeyWidth, (width - space) / 2 - punctuation)
        // The extra key (more letters a row): signs as wide as the letters;
        // ?123 and Enter as on the ten-key rows up to 100 %, from there down to
        // Shift and Backspace at the widest spacebar; the spacebar takes the rest.
        if (extra.active && !splitActive && _letterWidth > 0) {
            // At most a ten-key row's: _letterWidth can be landscape's until
            // relayout(), and the spacebar's rest would then narrow the letters.
            punctuation = Math.min(unit, _letterWidth)
            if (percent > 100 && widest > 100)
                end -= (end - Math.min(end, parent.endWidth())) * (percent - 100) / (widest - 100)
        }
        if (comma.implicitWidth !== punctuation)
            comma.implicitWidth = punctuation
        if (period.implicitWidth !== punctuation)
            period.implicitWidth = punctuation
        if (extra.implicitWidth !== punctuation)
            extra.implicitWidth = punctuation
        if (symbol.implicitWidth !== end)
            symbol.implicitWidth = end
        if (enter.implicitWidth !== end)
            enter.implicitWidth = end
        var keys = [afterSpace1, afterSpace2]
        for (var i = 0; i < keys.length; ++i)
            if (keys[i].implicitWidth !== punctuation)
                keys[i].implicitWidth = punctuation
    }
    // KeyboardRow's, with the widths set first: the layout reads them
    // before it calls relayout().
    function maximumBasicButtonWidth(shareableWidth) {
        _setWidths()
        if (avoidanceWidth > 0) {
            var split = splitIndex > 0 ? splitIndex : Math.floor(children.length / 2)
            shareableWidth = (shareableWidth - avoidanceWidth) / 2
            return Math.min(_maximumButtonWidthPart(shareableWidth, 0, split),
                            _maximumButtonWidthPart(shareableWidth, split, children.length))
        }
        return _maximumButtonWidthPart(shareableWidth, 0, children.length)
    }
    function relayout(basicButtonWidth) {
        _letterWidth = basicButtonWidth
        _setWidths()
        if (avoidanceWidth > 1) {
            var shareableWidth = width - avoidanceWidth
            var split = splitIndex > 0 ? splitIndex : Math.floor(children.length / 2)
            _relayoutPart(basicButtonWidth, 0, split, 0, shareableWidth / 2)
            _relayoutPart(basicButtonWidth, split, children.length, width / 2 + avoidanceWidth / 2, shareableWidth / 2)
        } else {
            _relayoutPart(basicButtonWidth, 0, children.length, 0, width)
        }
    }

    SymbolKey {
        id: symbol
        symbolCaption: bottomRow.parent && bottomRow.parent.arrangement
                       && bottomRow.parent.arrangement.symbolCaption ? bottomRow.parent.arrangement.symbolCaption : "ABC"
    }
    LetterKey {
        id: extra
        readonly property var _layout: bottomRow.parent
        readonly property var _a: _layout && _layout.arrangement ? _layout.arrangement : null
        active: !bottomRow._numpad && _a !== null && _a.bottomSign !== undefined
        caption: active ? _a.bottomSign : ""
        captionShifted: caption
        accents: active ? Arrangements.signsAfter(caption) : ""
        accentsShifted: accents
        fixedWidth: !splitActive
    }
    ContextAwareCommaKey {
        id: comma
        property bool popupAlways: true   // as PeriodKey: also in the symbol view
        caption: MInputMethodQuick.contentType === Maliit.UrlContentType ? "/"
                 : MInputMethodQuick.contentType === Maliit.EmailContentType ? "@"
                 : bottomRow._chinese ? "，" : ","
        accents: caption === "，" ? "，、；：" : caption !== "," ? ""
                 : bottomRow._punctuation ? bottomRow._punctuation.comma : ":,;"
        accentsShifted: accents
        showHighlight: !commaBackground.styled
        KeyBackground { id: commaBackground }
        LongPressHint { frame: commaBackground }
    }
    SpacebarKey {
        id: space
        // Jolla's label is the layout's language code; the Latin handler
        // sets the language, the Chinese one doesn't, other scripts' rows
        // are set here (_fitSpaceLabel).
        Component.onCompleted: {
            if (bottomRow.parent && bottomRow.parent.script === "Hans")
                languageLabel = "拼音"
            // Jolla's language label (centred, shrunk to its width).
            for (var i = 0; i < children.length; ++i) {
                var label = children[i]
                if (label.fontSizeMode === Text.Fit) {
                    bottomRow._spaceLabelX = label.x
                    label.x = Qt.binding(function() {
                        return bottomRow._besideMic ? bottomRow._besideX : bottomRow._spaceLabelX
                    })
                    label.width = Qt.binding(function() {
                        return bottomRow._besideMic ? mic.x - Theme.paddingSmall - bottomRow._besideX
                                                    : space.width - 2 * bottomRow._spaceLabelX
                    })
                    label.textFormat = Text.StyledText   // "<br>", the handler's "<i>"
                    bottomRow._spaceLabel = label
                    bottomRow._fitSpaceLabel()
                    break
                }
            }
        }
        Icon {
            id: mic
            visible: bottomRow._voice
            anchors { right: parent.right; rightMargin: Theme.paddingLarge; verticalCenter: parent.verticalCenter }
            width: Math.round(parent.height * 0.42)
            height: width
            sourceSize.width: width
            sourceSize.height: height
            source: "image://theme/icon-m-mic"
            opacity: 0.6
        }
        SpaceCursor { id: spaceCursor; layout: bottomRow.parent }
    }
    // The numpad's bottom keys.
    LetterKey {
        id: afterSpace1
        active: bottomRow._numpad
        caption: bottomRow._numpadBottom.charAt(0)
        captionShifted: caption
        accents: bottomRow._numpadMore[caption] || ""
        accentsShifted: accents
        popupAlways: accents !== ""
        fixedWidth: true
        pad: caption === "0"
    }
    LetterKey {
        id: afterSpace2
        active: afterSpace1.active
        caption: bottomRow._numpadBottom.charAt(1)
        captionShifted: caption
        fixedWidth: true
        pad: caption === "0"
    }
    SpacebarKey {
        active: splitActive
        languageLabel: ""
        SpaceCursor { layout: bottomRow.parent }
    }
    PeriodKey {
        id: period
        caption: bottomRow._chinese && MInputMethodQuick.contentType === Maliit.FreeTextContentType ? "。" : "."
        captionShifted: caption
        accents: caption === "。" ? "！。？…" : bottomRow._punctuation ? bottomRow._punctuation.period : "!.?"
        accentsShifted: accents
        showHighlight: !periodBackground.styled
        KeyBackground { id: periodBackground }
        LongPressHint { frame: periodBackground }
    }
    EnterKey {
        id: enter
    }
}

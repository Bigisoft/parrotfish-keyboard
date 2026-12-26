// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
// Silica's clipboard: tests set its text.
pragma Singleton
import QtQuick 2.15
QtObject {
    property string text: ""
    readonly property bool hasText: text !== ""
}

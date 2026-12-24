// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// A translation language on ParrotfishTranslate.qml, in one of its sections.
// Installed: its size, deleted from the context menu. Damaged, to update or
// to download: its size or its download's state, and the download icon
// (✕ while it runs).
import QtQuick 2.0
import Sailfish.Silica 1.0
import Parrotfish.Keyboard 1.0

ListItem {
    id: item

    // An entry of TranslatePacks.languages, the section ("installed",
    // "update" or "download") and the page (its download helpers).
    property var pack
    property string section
    property Item translatePage

    // A tap downloads it.
    readonly property bool gettable: section !== "installed" || pack.broken
    readonly property bool busy: gettable && translatePage.busy(translatePage.jobs[pack.code])
    readonly property string subtitle: {
        if (gettable) {
            // Before the job: a failed one stays until the next download,
            // and that tap must still be warned about.
            if (translatePage.armed === pack.code && !busy)
                return qsTr("Mobile data: tap again to download (%1 MB)")
                        .arg(translatePage.megabytes(pack.downloadSize))
            var state = translatePage.jobText(translatePage.jobs[pack.code], pack.downloadSize)
            if (state !== "")
                return state
            if (pack.broken)
                return qsTr("Damaged: tap to download again")
        }
        var bytes = section === "installed" ? pack.bytes : pack.downloadSize
        return pack.name + " · " + qsTr("%1 MB").arg(translatePage.megabytes(bytes))
    }

    // Here, not in the menu: the menu is gone when the remorse runs its callback.
    function removePack() {
        var code = pack.code
        Remorse.popupAction(translatePage, qsTr("Deleting %1").arg(pack.native),
                            function() { TranslatePacks.remove(code) })
    }

    contentHeight: Theme.itemSizeMedium
    onClicked: if (gettable) translatePage.getPack(pack.code)
    menu: section === "installed" ? deleteMenu : null

    Component {
        id: deleteMenu
        ContextMenu {
            MenuItem {
                text: qsTr("Delete")
                onClicked: item.removePack()
            }
        }
    }

    Column {
        anchors {
            left: parent.left
            leftMargin: Theme.horizontalPageMargin
            right: actionButton.left
            rightMargin: Theme.paddingMedium
            verticalCenter: parent.verticalCenter
        }

        Label {
            width: parent.width
            truncationMode: TruncationMode.Fade
            text: item.pack.native
            color: item.highlighted ? Theme.highlightColor : Theme.primaryColor
        }
        Label {
            width: parent.width
            wrapMode: Text.Wrap
            font.pixelSize: Theme.fontSizeExtraSmall
            color: item.highlighted ? Theme.secondaryHighlightColor : Theme.secondaryColor
            text: item.subtitle
        }
    }

    IconButton {
        id: actionButton
        anchors {
            right: parent.right
            rightMargin: Theme.horizontalPageMargin - Theme.paddingMedium
            verticalCenter: parent.verticalCenter
        }
        visible: item.gettable
        icon.source: item.busy ? "image://theme/icon-m-clear" : "image://theme/icon-m-cloud-download"
        onClicked: item.busy ? TranslatePacks.cancel(item.pack.code) : item.translatePage.getPack(item.pack.code)
    }
}

// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// The languages translated to and from English (TranslatePacks, rows in
// TranslatePackItem.qml): the ones on the phone, their updates, and the
// ones to download. Nothing is downloaded without a tap.
import QtQuick 2.0
import Sailfish.Silica 1.0
import Parrotfish.Keyboard 1.0

Page {
    id: page

    // Read once per change: each read of the property converts every entry.
    readonly property var languages: TranslatePacks.languages
    readonly property var jobs: TranslatePacks.jobs
    // One row per language in each section, shown or hidden: rows rebuilt
    // under an open menu or a remorse break the page.
    readonly property int languageCount: languages.length
    readonly property int installedShown: {
        var n = 0
        for (var i = 0; i < languages.length; ++i)
            n += languages[i].installed || languages[i].broken ? 1 : 0
        return n
    }
    readonly property int updateCount: {
        var n = 0
        for (var i = 0; i < languages.length; ++i)
            n += languages[i].update ? 1 : 0
        return n
    }
    readonly property bool mobileData: mobileDataLoader.item ? mobileDataLoader.item.mobileData : false
    // Tapped once on mobile data: the next tap downloads it.
    property string armed: ""

    function megabytes(bytes) {
        return Math.max(1, Math.round(bytes / 1000000))
    }

    function errorText(error) {
        var parts = error.split(" ")
        var kind = parts[0]
        if (kind === "network")
            return qsTr("No connection. Tap to continue")
        if (kind === "space")
            return qsTr("Not enough space (needs %1 MB)").arg(megabytes(Number(parts[1])))
        if (kind === "checksum")
            return qsTr("The file did not match and was removed")
        if (kind === "unavailable")
            return qsTr("No longer available: update the keyboard")
        if (kind === "write")
            return qsTr("Could not write the files")
        return qsTr("The download stopped")
    }

    // A job of TranslatePacks.jobs as a description, or "" if none. Until the
    // downloader exits a job may say "failed" with no error yet (still
    // running), and "" once it has finished.
    function jobText(job, size) {
        if (!job || job.state === "")
            return ""
        if (job.state === "queued")
            return qsTr("Waiting")
        if (job.state === "verifying")
            return qsTr("Checking...")
        if (job.state === "failed" && job.error)
            return errorText(job.error)
        return qsTr("%1 of %2 MB").arg((job.received / 1000000).toFixed(1)).arg(megabytes(job.total || size))
    }

    function busy(job) {
        return !!job && job.state !== "" && !(job.state === "failed" && !!job.error)
    }

    // On mobile data the first tap only warns.
    function getPack(code) {
        if (busy(jobs[code]))
            return
        if (mobileData && armed !== code) {
            armed = code
            return
        }
        armed = ""
        TranslatePacks.download(code)
    }

    Loader {
        id: mobileDataLoader
        source: "ParrotfishMobileData.qml"
    }

    Component.onCompleted: TranslatePacks.refresh()

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        Column {
            id: column

            width: parent.width

            PageHeader {
                title: qsTr("Translation")
            }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                wrapMode: Text.Wrap
                color: Theme.highlightColor
                font.pixelSize: Theme.fontSizeSmall
                text: qsTr("Translate while you type, on the phone.")
            }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                wrapMode: Text.Wrap
                color: Theme.highlightColor
                font.pixelSize: Theme.fontSizeSmall
                text: qsTr("Nothing you type is sent anywhere.")
            }

            SectionHeader {
                visible: page.installedShown > 0
                text: qsTr("Installed")
            }

            // All of them on disk.
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                visible: page.installedShown > 0
                horizontalAlignment: Text.AlignRight
                color: Theme.secondaryHighlightColor
                font.pixelSize: Theme.fontSizeExtraSmall
                text: qsTr("%1 MB").arg(page.megabytes(TranslatePacks.installedBytes))
            }

            Repeater {
                model: page.languageCount

                TranslatePackItem {
                    translatePage: page
                    pack: page.languages[index]
                    section: "installed"
                    visible: pack.installed || pack.broken
                }
            }

            SectionHeader {
                visible: page.updateCount > 0
                text: qsTr("Updates")
            }

            Repeater {
                model: page.languageCount

                TranslatePackItem {
                    translatePage: page
                    pack: page.languages[index]
                    section: "update"
                    visible: pack.update
                }
            }

            SectionHeader {
                visible: page.installedShown < page.languageCount
                text: qsTr("Download")
            }

            Repeater {
                model: page.languageCount

                TranslatePackItem {
                    translatePage: page
                    pack: page.languages[index]
                    section: "download"
                    visible: !pack.installed && !pack.broken
                }
            }

            Item {
                width: 1
                height: Theme.paddingLarge
            }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                wrapMode: Text.Wrap
                color: Theme.secondaryHighlightColor
                font.pixelSize: Theme.fontSizeExtraSmall
                text: qsTr("English is included with any language.")
            }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                wrapMode: Text.Wrap
                color: Theme.secondaryHighlightColor
                font.pixelSize: Theme.fontSizeExtraSmall
                text: qsTr("Between two languages other than English, the translation goes through English.")
            }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                wrapMode: Text.Wrap
                color: Theme.secondaryHighlightColor
                font.pixelSize: Theme.fontSizeExtraSmall
                text: qsTr("Models by Mozilla (Firefox Translations), MPL 2.0.")
            }
        }

        VerticalScrollDecorator {}
    }
}

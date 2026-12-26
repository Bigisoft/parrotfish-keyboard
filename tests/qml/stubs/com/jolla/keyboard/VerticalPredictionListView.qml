import QtQuick 2.15
ListView {
    id: view
    property Item handler
    property bool canRemove
    property bool showRemoveButton
    property real _buttonMargin
    property real _maximumLabelWidth
    signal predictionsChanged()
    // Jolla's paste button is the list's header: it fades and is disabled
    // with the list.
    header: Component {
        MouseArea {
            readonly property bool shown: typeof keyboard !== "undefined" && keyboard.pasteEnabled === true
            objectName: "pasteHeader"
            visible: shown
            width: view.width; height: shown ? 100 : 0
            onClicked: view.handler.paste("header")
        }
    }
}

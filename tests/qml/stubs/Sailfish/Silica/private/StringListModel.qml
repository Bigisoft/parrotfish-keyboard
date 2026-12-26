import QtQuick 2.15
// Stand-in for Silica's StringListModel: one row per string, the string in
// the role `propertyName` (count follows strings, as on the phone).
ListModel {
    id: model
    property string propertyName
    property var strings: []
    function _fill() {
        clear()
        var list = strings || []
        for (var i = 0; i < list.length; ++i) {
            var row = {}
            row[propertyName || "text"] = list[i]
            append(row)
        }
    }
    onStringsChanged: _fill()
    Component.onCompleted: _fill()
}

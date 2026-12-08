import QtQuick

Item {
    width: 57
    height: 18

    Component.onCompleted: CavaService.viewers++
    Component.onDestruction: CavaService.viewers--

    Repeater {
        model: 10

        Rectangle {
            required property int index

            x: index * 6
            anchors.verticalCenter: parent.verticalCenter
            width: 3
            height: CavaService.levels[index] ?? 3
            color: Colors.border
            radius: 1.5
        }
    }
}

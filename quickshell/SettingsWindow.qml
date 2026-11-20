pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Window
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell

FloatingWindow {
    id: root

    property var targetScreen: null
    signal closeRequested()

    function activate() {
        minimized = false;
        windowContent.Window.window?.requestActivate();
    }

    title: "Quickshell Settings"
    Component.onCompleted: if (targetScreen) screen = targetScreen
    visible: true
    implicitWidth: 960
    implicitHeight: 720
    minimumSize: Qt.size(720, 480)
    color: Colors.background
    onClosed: closeRequested()

    ColumnLayout {
        id: windowContent
        anchors.fill: parent
        spacing: 0

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 44
            color: Colors.alpha(Colors.text, 0.04)

            MouseArea {
                anchors.fill: parent
                anchors.rightMargin: 136
                onPressed: root.startSystemMove()
                onDoubleClicked: root.maximized = !root.maximized
            }
            Text {
                anchors.left: parent.left
                anchors.leftMargin: 20
                anchors.verticalCenter: parent.verticalCenter
                text: "Quickshell  /  Settings"
                color: Colors.text
                font.pixelSize: 12
                font.weight: Font.DemiBold
            }
            Row {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                ToolButton {
                    text: "−"
                    palette.buttonText: Colors.text
                    Accessible.name: "Minimize settings"
                    onClicked: root.minimized = true
                }
                ToolButton {
                    text: root.maximized ? "❐" : "□"
                    palette.buttonText: Colors.text
                    Accessible.name: "Maximize or restore settings"
                    onClicked: root.maximized = !root.maximized
                }
                ToolButton {
                    text: "×"
                    palette.buttonText: Colors.text
                    Accessible.name: "Close settings"
                    onClicked: root.closeRequested()
                }
            }
        }

        FeatureSettings {
            objectName: "settingsContent"
            Layout.fillWidth: true
            Layout.fillHeight: true
            onCloseRequested: root.closeRequested()
        }
    }

    // Compositor-assisted resize also works on desktops without window borders.
    Repeater {
        model: [Qt.TopEdge, Qt.BottomEdge, Qt.LeftEdge, Qt.RightEdge,
                Qt.TopEdge | Qt.LeftEdge, Qt.TopEdge | Qt.RightEdge,
                Qt.BottomEdge | Qt.LeftEdge, Qt.BottomEdge | Qt.RightEdge]
        MouseArea {
            required property int modelData
            readonly property bool corner: (modelData & (Qt.TopEdge | Qt.BottomEdge)) !== 0 && (modelData & (Qt.LeftEdge | Qt.RightEdge)) !== 0
            x: (modelData & Qt.RightEdge) ? root.width - width : 0
            y: (modelData & Qt.BottomEdge) ? root.height - height : 0
            width: corner ? 8 : ((modelData & (Qt.LeftEdge | Qt.RightEdge)) ? 4 : root.width)
            height: corner ? 8 : ((modelData & (Qt.TopEdge | Qt.BottomEdge)) ? 4 : root.height)
            cursorShape: corner ? ((modelData === (Qt.TopEdge | Qt.LeftEdge) || modelData === (Qt.BottomEdge | Qt.RightEdge)) ? Qt.SizeFDiagCursor : Qt.SizeBDiagCursor) : ((modelData & (Qt.LeftEdge | Qt.RightEdge)) ? Qt.SizeHorCursor : Qt.SizeVerCursor)
            onPressed: root.startSystemResize(modelData)
        }
    }
}

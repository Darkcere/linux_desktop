import Quickshell
import QtQuick
import QtQuick.Controls 
import Quickshell.Io 
import Quickshell.Widgets

Item {
    
    id: pickerWindow
    Shortcut {
        sequence: "Escape"
        enabled: pickerWindow.isOpen
        onActivated: pickerWindow.closeRequested()
    }
    property bool isOpen: false
    signal closeRequested()

    readonly property var allWallpapersData: [{
        name: "Random Wallpaper",
        path: "random_trigger",
        rawPath: "random_trigger",
        subfolder: "Surprise Me"
    }].concat(WallpaperCatalog.entries)
    property var currentWallpapers: []
    readonly property var wallpaperDirectories: WallpaperCatalog.directories
    readonly property string activeWallpaperPath: WallpaperCatalog.activePath
    property int selectedIndex: 0
    property bool foldersViewOpen: false
    property real wallpaperScrollOffset: 0
    property bool folderBrowserOpen: false
    property string folderBrowserPath: Quickshell.env("HOME")
    property var folderEntries: []
    property var stagedRandomEntry: null
    property string requestedPath: ""
    property string applyError: ""

    Component.onCompleted: {
        WallpaperCatalog.start();
        updateWallpapers();
    }

    onAllWallpapersDataChanged: updateWallpapers()

    function updateWallpapers() {
        const previous = currentWallpapers[selectedIndex]?.rawPath;
        const stagedPath = stagedRandomEntry?.rawPath;
        stagedRandomEntry = WallpaperCatalog.entries.find(entry => entry.rawPath === stagedPath) ?? null;
        if (!stagedRandomEntry) rollRandomWallpaper();
        filterWallpapers(searchInput?.text ?? "");
        const index = currentWallpapers.findIndex(entry => entry.rawPath === previous);
        if (index >= 0) selectedIndex = index;
    }

    Connections {
        target: WallpaperCatalog
        function onWallpaperApplied(path) {
            if (path === pickerWindow.requestedPath) {
                pickerWindow.requestedPath = "";
                pickerWindow.closeRequested();
            }
        }
        function onApplyFailed(path) {
            if (path === pickerWindow.requestedPath) {
                pickerWindow.requestedPath = "";
                pickerWindow.applyError = "Could not set the wallpaper.";
            }
        }
    }

    Timer {
        id: focusTimer
        interval: 50
        onTriggered: searchInput.forceActiveFocus()
    }

    Timer {
        id: searchDebounce
        interval: 200
        onTriggered: pickerWindow.filterWallpapers(searchInput.text)
    }
    
    onIsOpenChanged: {
        if (isOpen) focusTimer.restart();
        else focusTimer.stop();
    }

    Shortcut {
        sequence: "Ctrl+R"
        enabled: pickerWindow.isOpen
        onActivated: WallpaperCatalog.refresh()
    }

    function rollRandomWallpaper() {
        const wallpapers = WallpaperCatalog.entries;
        if (wallpapers.length > 0) {
            stagedRandomEntry = wallpapers[Math.floor(Math.random() * wallpapers.length)];
        }
    }

    function setWallpaper(entry) {
        const target = entry?.rawPath === "random_trigger" ? stagedRandomEntry : entry;
        if (!target) return;
        applyError = "";
        requestedPath = target.rawPath;
        WallpaperCatalog.select(requestedPath);
    }

    // 💡 THE FIX: Native JS array filtering instead of ListModel building!
    function filterWallpapers(query) {
        let lowerQuery = query.toLowerCase();
        
        if (lowerQuery === "") {
            pickerWindow.currentWallpapers = pickerWindow.allWallpapersData;
        } else {
            pickerWindow.currentWallpapers = pickerWindow.allWallpapersData.filter(
                item => item.name.toLowerCase().includes(lowerQuery) || 
                        item.subfolder.toLowerCase().includes(lowerQuery)
            );
        }
        
        pickerWindow.selectedIndex = 0;
        if (pickerWindow.foldersViewOpen) pickerWindow.wallpaperScrollOffset = 0;
    }

    function toggleFoldersView() {
        const grid = wallpaperPane.item?.grid;
        if (grid) wallpaperScrollOffset = grid.contentY - grid.originY;
        foldersViewOpen = !foldersViewOpen;
    }

    function openFolderBrowser() {
        pickerWindow.folderBrowserPath = Quickshell.env("HOME");
        pickerWindow.folderBrowserOpen = true;
        folderEntriesProcess.running = true;
    }

    function navigateFolder(path) {
        pickerWindow.folderBrowserPath = path;
        folderEntriesProcess.running = true;
    }

    function chooseFolder() {
        if (!wallpaperDirectories.includes(folderBrowserPath)) {
            WallpaperCatalog.setDirectories(wallpaperDirectories.concat([folderBrowserPath]));
        }
        folderBrowserOpen = false;
    }

    function removeFolder(path) {
        WallpaperCatalog.setDirectories(wallpaperDirectories.filter(folder => folder !== path));
    }

    Process {
        id: folderEntriesProcess
        command: ["find", WallpaperCatalog.expandPath(folderBrowserPath), "-mindepth", "1", "-maxdepth", "1", "-type", "d", "-print"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    pickerWindow.folderEntries = text.split("\n")
                        .filter(path => path !== "")
                        .sort((a, b) => a.localeCompare(b))
                        .map(path => ({
                            "name": path.split("/").pop(),
                            "path": path
                        }));
                } catch (error) {
                    pickerWindow.folderEntries = [];
                }
            }
        }
    }

    Column {
        anchors.fill: parent
        anchors.margins: 20
        spacing: 15

        Rectangle {
            width: parent.width
            height: 45
            color: Qt.rgba(Colors.workspaceempty.r, Colors.workspaceempty.g, Colors.workspaceempty.b, 0.1) 
            radius: 8
            border.color: Colors.border
            border.width: 2 
            
            TextInput {
                id: searchInput
                anchors.left: parent.left
                anchors.right: foldersToggle.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                verticalAlignment: TextInput.AlignVCenter
                color: Colors.workspaceactive
                font.pixelSize: 16
                focus: true 
                
                Text {
                    text: "Search Wallpapers... (Ctrl+R to refresh)"
                    color: Colors.workspaceactive
                    opacity: 0.4
                    font.pixelSize: 16
                    anchors.verticalCenter: parent.verticalCenter
                    visible: !parent.text
                }
                
                onTextChanged: searchDebounce.restart()
                
                Keys.onDownPressed: (event) => {
                    event.accepted = true;
                    if (pickerWindow.currentWallpapers.length > 0) {
                        pickerWindow.selectedIndex = Math.min(pickerWindow.selectedIndex + 1, pickerWindow.currentWallpapers.length - 1);
                        wallpaperPane.item?.grid.positionViewAtIndex(pickerWindow.selectedIndex, GridView.Contain);
                    }
                }
                Keys.onUpPressed: (event) => {
                    event.accepted = true;
                    if (pickerWindow.currentWallpapers.length > 0) {
                        pickerWindow.selectedIndex = Math.max(pickerWindow.selectedIndex - 1, 0);
                        wallpaperPane.item?.grid.positionViewAtIndex(pickerWindow.selectedIndex, GridView.Contain);
                    }
                }
                Keys.onReturnPressed: (event) => {
                    event.accepted = true;
                    if (pickerWindow.selectedIndex >= 0 && pickerWindow.selectedIndex < pickerWindow.currentWallpapers.length) {
                        pickerWindow.setWallpaper(pickerWindow.currentWallpapers[pickerWindow.selectedIndex]);
                    }
                }
            }

            Button {
                id: foldersToggle
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.rightMargin: 6
                width: 120
                height: 35
                z: 10
                text: pickerWindow.foldersViewOpen ? "Wallpapers" : "Folders"
                onClicked: pickerWindow.toggleFoldersView()

                background: Rectangle {
                    radius: 6
                    color: foldersToggle.hovered || pickerWindow.foldersViewOpen ? Colors.workspaceactive : Qt.rgba(Colors.workspaceactive.r, Colors.workspaceactive.g, Colors.workspaceactive.b, 0.35)
                    border.color: Colors.workspaceactive
                    border.width: 2
                }

                contentItem: Text {
                    text: pickerWindow.foldersViewOpen ? "Wallpapers" : "Folders"
                    color: foldersToggle.hovered || pickerWindow.foldersViewOpen ? Colors.background : Colors.workspaceactive
                    font.pixelSize: 13
                    font.bold: true
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }
            }
        }

        Text {
            visible: pickerWindow.applyError !== ""
            text: pickerWindow.applyError
            color: Colors.workspaceurgent
        }

        Rectangle {
            width: parent.width
            height: parent.height - 130
            visible: pickerWindow.foldersViewOpen
            color: "transparent"
            border.color: Colors.border
            border.width: 2
            radius: 8

            Column {
                anchors.fill: parent
                anchors.margins: 15
                spacing: 10

                Row {
                    width: parent.width
                    height: 38
                    spacing: 10

                    Text {
                        width: parent.width - addFolderButton.width - 10
                        text: pickerWindow.folderBrowserOpen ? pickerWindow.folderBrowserPath : "Wallpaper folders"
                        color: Colors.workspaceactive
                        font.pixelSize: 17
                        font.bold: true
                        elide: Text.ElideMiddle
                        verticalAlignment: Text.AlignVCenter
                    }

                    Rectangle {
                        id: addFolderButton
                        width: 125
                        height: parent.height
                        radius: 6
                        color: addFolderMouseArea.containsMouse ? Colors.workspaceactive : Qt.rgba(Colors.workspaceactive.r, Colors.workspaceactive.g, Colors.workspaceactive.b, 0.2)
                        border.color: Colors.workspaceactive

                        Text {
                            anchors.centerIn: parent
                            text: pickerWindow.folderBrowserOpen ? "Choose" : "Add folder"
                            color: addFolderMouseArea.containsMouse ? Colors.background : Colors.workspaceactive
                            font.pixelSize: 13
                            font.bold: true
                        }

                        MouseArea {
                            id: addFolderMouseArea
                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: {
                                if (pickerWindow.folderBrowserOpen) {
                                    pickerWindow.chooseFolder();
                                } else {
                                    pickerWindow.openFolderBrowser();
                                }
                            }
                        }
                    }
                }

                Rectangle {
                    width: parent.width
                    height: parent.height - 48
                    color: "transparent"
                    visible: !pickerWindow.folderBrowserOpen

                    ListView {
                        anchors.fill: parent
                        clip: true
                        model: pickerWindow.wallpaperDirectories
                        spacing: 6

                        delegate: Rectangle {
                            width: ListView.view.width
                            height: 44
                            radius: 6
                            color: folderRowMouseArea.containsMouse ? Qt.rgba(Colors.workspaceactive.r, Colors.workspaceactive.g, Colors.workspaceactive.b, 0.2) : Qt.rgba(Colors.workspaceempty.r, Colors.workspaceempty.g, Colors.workspaceempty.b, 0.1)
                            border.color: Colors.border

                            Text {
                                anchors.left: parent.left
                                anchors.leftMargin: 12
                                anchors.right: removeFolderButton.left
                                anchors.rightMargin: 10
                                anchors.verticalCenter: parent.verticalCenter
                                text: modelData
                                color: Colors.workspaceactive
                                elide: Text.ElideMiddle
                            }

                            Rectangle {
                                id: removeFolderButton
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.rightMargin: 8
                                width: 78
                                height: 30
                                radius: 5
                                color: removeFolderMouseArea.containsMouse ? Colors.workspaceactive : "transparent"
                                border.color: Colors.border

                                Text {
                                    anchors.centerIn: parent
                                    text: "Remove"
                                    color: removeFolderMouseArea.containsMouse ? Colors.background : Colors.workspaceactive
                                    font.pixelSize: 12
                                }

                                MouseArea {
                                    id: removeFolderMouseArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    onClicked: pickerWindow.removeFolder(modelData)
                                }
                            }

                            MouseArea {
                                id: folderRowMouseArea
                                anchors.fill: parent
                                anchors.rightMargin: 90
                                hoverEnabled: true
                                acceptedButtons: Qt.NoButton
                            }
                        }
                    }
                }

                Column {
                    width: parent.width
                    height: parent.height - 48
                    spacing: 8
                    visible: pickerWindow.folderBrowserOpen

                    Row {
                        width: parent.width
                        height: 32
                        spacing: 8

                        Rectangle {
                            width: 34
                            height: parent.height
                            radius: 5
                            color: upFolderMouseArea.containsMouse ? Colors.workspaceactive : "transparent"
                            border.color: Colors.border

                            Text { anchors.centerIn: parent; text: ".."; color: Colors.workspaceactive; font.bold: true }

                            MouseArea {
                                id: upFolderMouseArea
                                anchors.fill: parent
                                hoverEnabled: true
                                onClicked: {
                                    let path = pickerWindow.folderBrowserPath;
                                    while (path.length > 1 && path.endsWith("/")) path = path.slice(0, -1);
                                    let parentPath = path.substring(0, path.lastIndexOf("/"));
                                    pickerWindow.navigateFolder(parentPath || "/");
                                }
                            }
                        }

                        Text {
                            width: parent.width - 42
                            height: parent.height
                            text: "Choose a folder"
                            color: Colors.workspace
                            opacity: 0.7
                            verticalAlignment: Text.AlignVCenter
                        }
                    }

                    ListView {
                        width: parent.width
                        height: parent.height - 40
                        clip: true
                        model: pickerWindow.folderEntries
                        spacing: 3

                        delegate: Rectangle {
                            width: ListView.view.width
                            height: 32
                            radius: 5
                            color: browserFolderMouseArea.containsMouse ? Qt.rgba(Colors.workspaceactive.r, Colors.workspaceactive.g, Colors.workspaceactive.b, 0.2) : "transparent"

                            Text {
                                anchors.left: parent.left
                                anchors.leftMargin: 10
                                anchors.verticalCenter: parent.verticalCenter
                                text: modelData.name + "/"
                                color: Colors.workspaceactive
                            }

                            MouseArea {
                                id: browserFolderMouseArea
                                anchors.fill: parent
                                hoverEnabled: true
                                onClicked: pickerWindow.navigateFolder(modelData.path)
                            }
                        }
                    }
                }
            }
        }

        Loader {
            id: wallpaperPane
            width: parent.width
            height: parent.height - 130
            active: !pickerWindow.foldersViewOpen
            visible: active

            onLoaded: {
                const grid = item.grid;
                grid.forceLayout();
                const maxOffset = Math.max(0, grid.contentHeight - grid.height);
                grid.contentY = grid.originY + Math.max(0, Math.min(pickerWindow.wallpaperScrollOffset, maxOffset));
            }

            sourceComponent: Row {
                property alias grid: wallpaperGrid
                spacing: 15

                GridView {
                    id: wallpaperGrid
                    width: (parent.width * 0.6) - 7.5
                    height: parent.height
                    clip: true

                    // 💡 THE FIX: Bind directly to the JS array
                    model: pickerWindow.currentWallpapers
                    currentIndex: pickerWindow.selectedIndex

                    cellWidth: width / 3
                    cellHeight: 120
                    flickableDirection: Flickable.VerticalFlick

                    cacheBuffer: 100
                    displayMarginBeginning: 0
                    displayMarginEnd: 0

                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.NoButton
                        onWheel: (wheel) => {
                            let maxScroll = Math.max(0, wallpaperGrid.contentHeight - wallpaperGrid.height);
                            let newY = wallpaperGrid.contentY - (wheel.angleDelta.y * 1.7);
                            wallpaperGrid.contentY = Math.max(0, Math.min(newY, maxScroll));
                            wheel.accepted = true;
                        }
                    }

                    ScrollBar.vertical: ScrollBar {
                        active: true
                        width: 8
                        policy: ScrollBar.AsNeeded
                    }

                    delegate: Item {
                        width: wallpaperGrid.cellWidth
                        height: wallpaperGrid.cellHeight

                        Rectangle {
                            anchors.fill: parent
                            anchors.margins: 5

                            color: (wpMouseArea.containsMouse || wallpaperGrid.currentIndex === index) ? Qt.rgba(Colors.workspaceactive.r, Colors.workspaceactive.g, Colors.workspaceactive.b, 0.2) : "transparent"
                            radius: 8

                            ClippingRectangle {
                                anchors.fill: parent
                                radius: 8
                                color: "transparent"
                                opacity: (wpMouseArea.containsMouse || wallpaperGrid.currentIndex === index || modelData.rawPath === pickerWindow.activeWallpaperPath) ? 1.0 : 0.6
                                Behavior on opacity { enabled: !GameModeService.active; NumberAnimation { duration: 150 } }

                                Image {
                                    id: thumbImg
                                    anchors.fill: parent
                                    source: modelData.rawPath === "random_trigger"
                                        ? (pickerWindow.stagedRandomEntry ? pickerWindow.stagedRandomEntry.path : "")
                                        : modelData.path
                                    fillMode: Image.PreserveAspectCrop
                                    asynchronous: true
                                    cache: true
                                    sourceSize.width: 128
                                    sourceSize.height: 128
                                }
                            }

                            Rectangle {
                                anchors.fill: parent
                                color: Colors.background
                                opacity: 0.65
                                visible: modelData.rawPath === "random_trigger"
                            }

                            Text {
                                anchors.centerIn: parent
                                text: "🎲"
                                font.pixelSize: 42
                                visible: modelData.rawPath === "random_trigger"
                                opacity: (wpMouseArea.containsMouse || wallpaperGrid.currentIndex === index) ? 1.0 : 0.7
                                Behavior on opacity { enabled: !GameModeService.active; NumberAnimation { duration: 150 } }
                            }

                            Rectangle {
                                anchors.fill: parent
                                color: "transparent"
                                border.color: (modelData.rawPath === pickerWindow.activeWallpaperPath || wpMouseArea.containsMouse || wallpaperGrid.currentIndex === index) ? Colors.workspaceactive : "transparent"
                                border.width: 2
                                radius: 8
                            }

                            Rectangle {
                                anchors.top: parent.top
                                anchors.right: parent.right
                                anchors.margins: 6
                                width: 50
                                height: 20
                                radius: 4
                                color: Colors.workspaceactive
                                visible: modelData.rawPath === pickerWindow.activeWallpaperPath

                                Text {
                                    anchors.centerIn: parent
                                    text: "ACTIVE"
                                    color: Colors.background
                                    font.pixelSize: 10
                                    font.bold: true
                                }
                            }

                            MouseArea {
                                id: wpMouseArea
                                anchors.fill: parent
                                hoverEnabled: true
                                onClicked: {
                                    if (index >= 0 && index < pickerWindow.currentWallpapers.length) {
                                        pickerWindow.setWallpaper(pickerWindow.currentWallpapers[index]);
                                    }
                                }
                            }
                        }
                    }
                }

                Rectangle {
                    width: (parent.width * 0.4) - 7.5
                    height: parent.height
                    color: "transparent"
                    radius: 8
                    border.color: Colors.border
                    border.width: 2
                    visible: pickerWindow.currentWallpapers.length > 0

                    Column {
                        anchors.fill: parent
                        anchors.margins: 15
                        spacing: 10

                        Rectangle {
                            width: parent.width
                            height: parent.height - 70
                            color: "transparent"

                            ClippingRectangle {
                                anchors.fill: parent
                                radius: 6
                                color: "transparent"

                                Image {
                                    id: largeImg
                                    anchors.fill: parent
                                    source: {
                                        if (pickerWindow.currentWallpapers.length === 0 || pickerWindow.selectedIndex < 0) return "";

                                        let item = pickerWindow.currentWallpapers[pickerWindow.selectedIndex];
                                        if (!item) return "";

                                        if (item.rawPath === "random_trigger")
                                            return pickerWindow.stagedRandomEntry ? pickerWindow.stagedRandomEntry.path : "";
                                        return item.path;
                                    }
                                    fillMode: Image.PreserveAspectFit
                                    asynchronous: true
                                    cache: true
                                    sourceSize.width: 256
                                    sourceSize.height: 256
                                }
                                visible: largeImg.source !== ""
                            }
                        }

                        Column {
                            width: parent.width
                            spacing: 4

                            Text {
                                width: parent.width
                                text: {
                                    if (pickerWindow.currentWallpapers.length === 0 || pickerWindow.selectedIndex < 0) return "";
                                    let item = pickerWindow.currentWallpapers[pickerWindow.selectedIndex];
                                    if (!item) return "";

                                    if (item.rawPath === "random_trigger") {
                                        return pickerWindow.stagedRandomEntry ? "🎲 " + pickerWindow.stagedRandomEntry.name : "Random Wallpaper";
                                    }
                                    return item.name;
                                }
                                color: Colors.workspaceactive
                                font.pixelSize: 20
                                font.bold: true
                                elide: Text.ElideRight
                            }

                            Text {
                                width: parent.width
                                text: {
                                    if (pickerWindow.currentWallpapers.length === 0 || pickerWindow.selectedIndex < 0) return "";
                                    let item = pickerWindow.currentWallpapers[pickerWindow.selectedIndex];
                                    if (!item) return "";

                                    if (item.rawPath === "random_trigger") {
                                        return pickerWindow.stagedRandomEntry ? pickerWindow.stagedRandomEntry.subfolder : "Surprise Me";
                                    }
                                    return item.subfolder;
                                }
                                color: Colors.workspace
                                opacity: 0.6
                                font.pixelSize: 14
                                font.bold: true
                                elide: Text.ElideRight
                            }
                        }
                    }
                }
            }
        }

        Rectangle {
            width: parent.width
            height: 55
            color: Qt.rgba(Colors.workspaceempty.r, Colors.workspaceempty.g, Colors.workspaceempty.b, 0.1) 
            border.color: Colors.border
            border.width: 2 
            radius: 8
            
            Row {
                anchors.fill: parent
                anchors.margins: 8
                spacing: 12
                
                Rectangle {
                    width: 65
                    height: 39
                    color: "transparent"

                    ClippingRectangle {
                        anchors.fill: parent
                        radius: 4
                        color: "transparent"

                        Image {
                            id: bottomImg
                            anchors.fill: parent
                            source: pickerWindow.activeWallpaperPath ? WallpaperCatalog.fileUrl(pickerWindow.activeWallpaperPath) : ""
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            cache: true
                            sourceSize.width: 64
                            sourceSize.height: 64
                        }
                    }
                }
                
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2
                    
                    Text {
                        text: pickerWindow.activeWallpaperPath ? pickerWindow.activeWallpaperPath.split('/').pop().split('.')[0] : "No wallpaper active"
                        color: Colors.workspaceactive
                        font.pixelSize: 14
                        font.bold: true
                    }
                    
                    Text {
                        text: pickerWindow.activeWallpaperPath ? (pickerWindow.activeWallpaperPath.split('Wallpapers/')[1] || pickerWindow.activeWallpaperPath) : ""
                        color: Colors.workspace
                        opacity: 0.5
                        font.pixelSize: 12
                        width: parent.parent.width - 150
                        elide: Text.ElideLeft
                    }
                }
            }
        }
    }
}

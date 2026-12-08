import Quickshell
import QtQuick
import QtCore 

Item {
    id: launcherWindow
    
    property bool isOpen: false
    // 💡 Add the injectedText property to receive the keystroke
    property string injectedText: ""
    signal closeRequested()

    Timer {
        id: focusTimer
        interval: 50
        onTriggered: {
            // 💡 Only set text if injectedText has a value, but DO NOT modify injectedText here
            if (launcherWindow.injectedText !== "") {
                searchInput.text = launcherWindow.injectedText
            } else {
                searchInput.text = ""
            }
            searchInput.forceActiveFocus()
            searchInput.cursorPosition = searchInput.text.length
        }
    }

    // --- REFRESH APPS ON OPEN ---
    onIsOpenChanged: {
        if (isOpen) {
            // 💡 Filter using the injected text immediately
            filterApps(launcherWindow.injectedText)
            focusTimer.start()
        }
    }


    Shortcut {
        sequence: "Ctrl+R"
        enabled: launcherWindow.isOpen
        onActivated: AppCatalog.refresh()
    }

    readonly property var allAppsData: AppCatalog.entries.slice().sort((a, b) => {
        const countA = launcherWindow.usageCounts[a.name] || 0;
        const countB = launcherWindow.usageCounts[b.name] || 0;
        return countB - countA || a.name.localeCompare(b.name);
    })
    onAllAppsDataChanged: {
        if (!isOpen) return;
        const selected = currentApps[selectedIndex]?.name;
        filterApps(searchInput?.text ?? injectedText);
        const newIndex = currentApps.findIndex(app => app.name === selected);
        if (newIndex !== -1) selectedIndex = newIndex;
    }
    property var currentApps: [] 
    property int selectedIndex: 0
    
    Settings {
        id: appSettings
        category: "CaelestiaLauncher"
        property string usageData: "{}" 
    }
    
    readonly property var usageCounts: JSON.parse(appSettings.usageData || "{}")
    property string actionPrefix: ">"

    // --- SAFE MATH EVALUATOR ---
    function tryEvaluateMath(query) {
        let q = query.trim();
        let isExplicit = q.startsWith("=");
        if (isExplicit) {
            q = q.substring(1).trim();
        }

        if (!q) return null;

        // Require at least one number AND (an operator OR a math function) when not prefixed with '='
        let hasOperatorOrFunc = /[+\-*/^%]|\b(sqrt|sin|cos|tan|log|abs|round|floor|ceil|pow|min|max|PI|E)\b/i.test(q);
        if (!isExplicit && (!/\d/.test(q) || !hasOperatorOrFunc)) {
            return null;
        }

        // Convert friendly syntax ('^' -> '**', 'pi' -> 'PI')
        let expr = q.replace(/\^/g, "**").replace(/\bpi\b/gi, "PI");

        // Safety check: strip all allowed math tokens. If any text remains, it's not a pure math expression.
        let sanitized = expr
            .replace(/\b(sqrt|sin|cos|tan|log|abs|round|floor|ceil|pow|min|max|PI|E)\b/g, "")
            .replace(/[0-9+\-*/%.() \t\n\r]/g, "");

        if (sanitized.length > 0) {
            return null;
        }

        try {
            let fn = new Function(
                "sqrt", "sin", "cos", "tan", "log", "abs", "round", "floor", "ceil", "pow", "min", "max", "PI", "E",
                "return (" + expr + ");"
            );
            
            let result = fn(
                Math.sqrt, Math.sin, Math.cos, Math.tan, Math.log, Math.abs, Math.round, Math.floor, Math.ceil, Math.pow, Math.min, Math.max, Math.PI, Math.E
            );

            if (typeof result === "number" && !isNaN(result) && isFinite(result)) {
                // Clean up floating-point precision errors (e.g. 0.1 + 0.2 -> 0.3)
                let cleanResult = Number(Math.round(result + 'e10') + 'e-10');
                return {
                    name: "=  " + cleanResult,
                    expression: q + " = " + cleanResult,
                    command: String(cleanResult),
                    icon: "accessories-calculator",
                    isMath: true,
                    resultValue: String(cleanResult)
                };
            }
        } catch (e) {
            // Silently ignore incomplete expressions while typing (e.g., "sqrt(")
            return null;
        }
        return null;
    }

    function launchApp(entry) {
        if (!entry) return;
        
        // --- HANDLE MATH RESULT (COPY TO CLIPBOARD) ---
        if (entry.isMath) {
            console.debug("Copying math result to clipboard: " + entry.resultValue);
            launcherWindow.closeRequested();
            
            // Works across Wayland (wl-copy) and X11 (xclip)
            Quickshell.execDetached({
                command: ["sh", "-c", "printf '%s' '" + entry.resultValue + "' | (wl-copy 2>/dev/null || xclip -selection clipboard 2>/dev/null)"]
            });
            return;
        }

        const counts = Object.assign({}, launcherWindow.usageCounts);
        counts[entry.name] = (counts[entry.name] || 0) + 1;
        appSettings.usageData = JSON.stringify(counts); 
        
        launcherWindow.closeRequested();
        console.debug("Executing -> Name: " + entry.name + " | Dir: " + entry.workingDirectory + " | Uses: " + counts[entry.name]);
        
        let cmdArgs = entry.commandArgs ? entry.commandArgs.slice() : (entry.command || entry.name).split(" ").filter(Boolean);
         
        if (entry.terminal) {
            cmdArgs.unshift("foot");
        }

        Quickshell.execDetached({ 
            command: cmdArgs, 
            workingDirectory: entry.workingDirectory || "/"
        });
    }

    function filterApps(query) {
        launcherWindow.selectedIndex = 0; 
        
        if (query.startsWith(launcherWindow.actionPrefix)) {
            launcherWindow.currentApps = [];
            return; 
        }

        let lowerQuery = query.toLowerCase();
        
        // 1. Check if the input is a valid math expression
        let mathResult = tryEvaluateMath(query);
        let results = [];
        
        if (mathResult) {
            results.push(mathResult);
        }

        let nameStartsWith = [];
        let cmdStartsWith = [];
        let nameContains = [];
        let cmdContains = [];

        for (let i = 0; i < allAppsData.length; i++) {
            let app = allAppsData[i];
            let nameLower = app.name.toLowerCase();
            let cmdLower = (app.command || "").toLowerCase();
            
            if (nameLower.startsWith(lowerQuery)) {
                nameStartsWith.push(app);
            } else if (cmdLower.startsWith(lowerQuery)) {
                cmdStartsWith.push(app);
            } else if (nameLower.includes(lowerQuery)) {
                nameContains.push(app);
            } else if (cmdLower.includes(lowerQuery)) {
                cmdContains.push(app);
            }
        }
        
        // 2. Prepend math result at the very top of the list
        launcherWindow.currentApps = results.concat(nameStartsWith, cmdStartsWith, nameContains, cmdContains); 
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
                anchors.fill: parent
                anchors.margins: 12
                verticalAlignment: TextInput.AlignVCenter
                color: Colors.workspaceactive 
                font.pixelSize: 16
                focus: true 
                
                Text {
                    text: "Search Apps or Math (e.g. 5+10*2, sqrt(64))..."
                    color: Colors.workspaceactive
                    opacity: 0.4
                    font.pixelSize: 16
                    anchors.verticalCenter: parent.verticalCenter
                    visible: !parent.text
                }
                
                onTextChanged: launcherWindow.filterApps(text)
                
                Keys.onEscapePressed: (event) => {
                    event.accepted = true;
                    launcherWindow.closeRequested();
                }
                
                Keys.onDownPressed: (event) => {
                    if (launcherWindow.currentApps.length > 0) {
                        launcherWindow.selectedIndex = Math.min(launcherWindow.selectedIndex + 1, launcherWindow.currentApps.length - 1);
                        appsList.positionViewAtIndex(launcherWindow.selectedIndex, ListView.Contain);
                    }
                    event.accepted = true;
                }
                
                Keys.onUpPressed: (event) => {
                    if (launcherWindow.currentApps.length > 0) {
                        launcherWindow.selectedIndex = Math.max(launcherWindow.selectedIndex - 1, 0);
                        appsList.positionViewAtIndex(launcherWindow.selectedIndex, ListView.Contain);
                    }
                    event.accepted = true;
                }
                
                Keys.onReturnPressed: (event) => {
                    event.accepted = true;
                    let query = text.trim();

                    if (query.startsWith(launcherWindow.actionPrefix)) {
                        let rawAction = query.substring(launcherWindow.actionPrefix.length).trim();
                        let cmdArgs = rawAction ? rawAction.split(" ") : []; 
                        if (cmdArgs.length > 0) {
                            launcherWindow.closeRequested();
                            Quickshell.execDetached({ command: cmdArgs });
                        }
                        return;
                    }

                    if (launcherWindow.selectedIndex >= 0 && launcherWindow.selectedIndex < launcherWindow.currentApps.length) {
                        let entry = launcherWindow.currentApps[launcherWindow.selectedIndex];
                        launcherWindow.launchApp(entry);
                    }
                }
            }
        }

        ListView {
            id: appsList
            width: parent.width
            height: parent.height - 60 
            clip: true
            model: launcherWindow.currentApps 
            currentIndex: launcherWindow.selectedIndex
            spacing: 5

            opacity: searchInput.text.startsWith(launcherWindow.actionPrefix) ? 0.3 : 1.0

            delegate: Item {
                width: appsList.width
                height: 54

                Rectangle {
                    anchors.fill: parent
                    anchors.leftMargin: 5
                    anchors.rightMargin: 5
                    
                    color: (appMouseArea.containsMouse || appsList.currentIndex === index) ? Colors.workspaceactive : "transparent"
                    radius: 8
                    
                    Item {
                        id: iconContainer
                        width: 36
                        height: 36
                        anchors.left: parent.left
                        anchors.leftMargin: 12
                        anchors.verticalCenter: parent.verticalCenter

                        Image {
                            id: appIconImg
                            anchors.fill: parent
                            readonly property string fileIcon: modelData.iconFile
                                ? "file://" + modelData.iconFile.split("/").map(encodeURIComponent).join("/")
                                    + "?v=" + modelData.iconVersion
                                : ""
                            readonly property string themedIcon: modelData.icon && !modelData.icon.startsWith("/")
                                ? Quickshell.iconPath(modelData.icon, true) : ""
                            property bool themeLoadFailed: false
                            onThemedIconChanged: themeLoadFailed = false
                            source: themedIcon && !themeLoadFailed ? themedIcon : fileIcon
                            fillMode: Image.PreserveAspectFit
                            sourceSize.width: 36
                            sourceSize.height: 36
                            asynchronous: true
                            visible: status === Image.Ready
                            onStatusChanged: {
                                if (status === Image.Error && themedIcon && source.toString() === themedIcon)
                                    themeLoadFailed = true;
                            }
                        }

                        Rectangle {
                            anchors.fill: parent
                            color: Colors.border 
                            radius: 8 
                            visible: !appIconImg.visible
                            
                            Text {
                                anchors.centerIn: parent
                                text: modelData.isMath ? "=" : (modelData.name ? modelData.name[0] : "?")
                                color: (appMouseArea.containsMouse || appsList.currentIndex === index) ? Colors.background : Colors.text
                                font.pixelSize: 18
                                font.bold: true
                            }
                        }
                    }

                    // Main Label (App Name or Math Result)
                    Text {
                        id: mainTextLabel
                        text: modelData.name
                        color: (appMouseArea.containsMouse || appsList.currentIndex === index) ? Colors.background : Colors.text
                        font.pixelSize: modelData.isMath ? 18 : 15
                        font.bold: true
                        anchors.left: iconContainer.right
                        anchors.leftMargin: 15
                        anchors.right: subtitleText.visible ? subtitleText.left : parent.right
                        anchors.rightMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        elide: Text.ElideRight
                    }

                    // Helper Text for Math Results ("Press Enter to copy")
                    Text {
                        id: subtitleText
                        text: "Copy to clipboard"
                        visible: Boolean(modelData.isMath)
                        color: (appMouseArea.containsMouse || appsList.currentIndex === index) ? Colors.background : Colors.text
                        opacity: 0.6
                        font.pixelSize: 12
                        anchors.right: parent.right
                        anchors.rightMargin: 15
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    MouseArea {
                        id: appMouseArea
                        anchors.fill: parent
                        hoverEnabled: true
                        
                        onClicked: {
                            launcherWindow.launchApp(modelData);
                        }
                    }
                }
            }
        }
    }
}

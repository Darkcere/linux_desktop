pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import QtCore 
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications

Singleton {
    id: root

    component Notif: QtObject {
        required property int id
        property Notification notification
        property list<var> actions: notification?.actions.map(action => ({
                    "identifier": action.identifier,
                    "text": action.text
                })) ?? []
        property bool popup: false
        property string appIcon: ""
        property string appName: ""
        property string body: ""
        property string image: ""
        property string summary: ""
        property double time
        property string urgency: "normal"
        property int historyPriority: 0
        property string replaceKey: ""
        property var localActionHandlers: ({})
        property int popupDuration: -1
        property Timer timer

        property string cachedAppIcon: ""
        property string cachedImage: ""
        property bool isCached: false

        onNotificationChanged: {
            if (notification) {
                appIcon = notification.appIcon ?? "";
                appName = notification.appName ?? "";
                body = notification.body ?? "";
                image = notification.image ?? "";
                summary = notification.summary ?? "";
                urgency = notification.urgency.toString() ?? "normal";

                if (appIcon && !appIcon.startsWith("data:")) {
                    root.cacheImageAsBase64(appIcon, function (cachedData) {
                        cachedAppIcon = cachedData;
                    });
                }
                if (image && !image.startsWith("data:")) {
                    root.cacheImageAsBase64(image, function (cachedData) {
                        cachedImage = cachedData;
                    });
                }

                notification.closed.connect(function (reason) {
                    if (reason === 3) {
                        root.discardNotification(id);
                    }
                });
            }
        }

        Component.onDestruction: {
            if (timer) {
                timer.stop();
                timer.destroy();
                timer = null;
            }
        }
    }

    function notifToJSON(notif) {
        return {
            "id": notif.id,
            "actions": notif.actions,
            "appIcon": notif.appIcon,
            "appName": notif.appName,
            "body": notif.body,
            "image": notif.image,
            "summary": notif.summary,
            "time": notif.time,
            "urgency": notif.urgency,
            "historyPriority": notif.historyPriority,
            "replaceKey": notif.replaceKey,
            "cachedAppIcon": notif.cachedAppIcon,
            "cachedImage": notif.cachedImage,
            "isCached": notif.isCached
        };
    }

    component NotifTimer: Timer {
        required property int id
        property bool isPaused: false
        property real startTime: Date.now()

        property var suspendConnections: Connections {
            target: SuspendManager
            function onWakingUp() {
                if (!isPaused) {
                    wakeStartTimer.restart();
                }
            }
        }

        property var wakeStartTimer: Timer {
            id: wakeStartTimer
            interval: 1000
            repeat: false
            onTriggered: if (!isPaused) parent.start()
        }

        running: !isPaused && !SuspendManager.isSuspending && interval > 0
        onTriggered: root.timeoutNotification(id)

        function pause() {
            isPaused = true;
            stop();
        }

        function resume() {
            isPaused = false;
            if (!SuspendManager.isSuspending && interval > 0) {
                start();
            }
        }
    }

    readonly property bool silent: SettingsService.doNotDisturb
    property bool gameMode: false
    property list<Notif> list: []
    property int maxLiveNotifications: 200
    property int maxPopupNotifications: SettingsService.notificationPopupLimit
    property var popupList: list.filter(notif => notif.popup)
    property bool popupInhibited: silent || gameMode || !SettingsService.enableNotificationPopups
    onPopupInhibitedChanged: if (popupInhibited) hideAllPopups()

    property var totalCounts: ({}) 

    Component { id: notifComponent; Notif {} }
    Component { id: notifTimerComponent; NotifTimer {} }

    // 💡 THE FIX 1: Native async settings cache instead of FileView!
    Settings {
        id: notifSettings
        location: "file://" + (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/quickshell/notification-history.ini"
        category: "CaelestiaNotifications"
        property string cachedJSON: "[]"
    }

    // 💡 THE FIX 2: Debouncer Timer for File Saving (Prevents I/O freezing during spam)
    Timer {
        id: saveDebounce
        interval: 1000 // Waits 1 second after the LAST notification to stringify/save
        onTriggered: root.persistNotifications()
    }

    Connections {
        target: SettingsService
        function onCacheNotificationsChanged() {
            saveDebounce.stop();
            root.persistNotifications();
        }
        function onEnableNotificationPopupsChanged() {
            if (!SettingsService.enableNotificationPopups) root.hideAllPopups();
        }
    }

    function persistNotifications() {
        notifSettings.cachedJSON = SettingsService.cacheNotifications
            ? stringifyList(limitNotificationsPerSummary(root.list)) : "[]";
        notifSettings.sync();
    }

    function saveNotifications() {
        if (SettingsService.cacheNotifications) saveDebounce.restart();
    }

    function stringifyList(list) {
        return JSON.stringify(list.map(notif => notifToJSON(notif)), null, 2);
    }

    function jsonToNotif(json) {
        return notifComponent.createObject(root, {
            "id": json.id,
            "actions": json.actions,
            "appIcon": json.cachedAppIcon || json.appIcon,
            "appName": json.appName,
            "body": json.body,
            "image": json.cachedImage || json.image,
            "summary": json.summary,
            "time": json.time,
            "urgency": json.urgency,
            "historyPriority": json.historyPriority || 0,
            "replaceKey": json.replaceKey || "",
            "cachedAppIcon": json.cachedAppIcon || "",
            "cachedImage": json.cachedImage || "",
            "isCached": json.isCached ?? false,
            "popup": false 
        });
    } 

    function trimLiveNotifications() {
        while (root.list.length > root.maxLiveNotifications) {
            var oldestIndex = 0;
            for (var i = 1; i < root.list.length; i++) {
                if (root.list[i].time < root.list[oldestIndex].time) {
                    oldestIndex = i;
                }
            }

            const oldest = root.list[oldestIndex];
            root.list.splice(oldestIndex, 1);
            destroyNotification(oldest);
        }
        triggerListChange();
    }

    function appendNotification(notif) {
        if (!notif) return;
        root.list = [...root.list, notif];
        trimLiveNotifications();
    }

    function popupTimeout(notif) {
        if (notif.notification) {
            if (notif.notification.urgency === NotificationUrgency.Critical) return 0;
            if (notif.notification.expireTimeout >= 0) return notif.notification.expireTimeout;
        }
        return notif.popupDuration >= 0 ? notif.popupDuration : SettingsService.notificationDuration;
    }

    function showPopup(notif, interval) {
        if (!notif || root.popupInhibited) return;

        notif.popupDuration = interval;
        notif.popup = true;
        notif.timer = notifTimerComponent.createObject(root, {
            "id": notif.id,
            "interval": root.popupTimeout(notif)
        });

        const activePopups = root.list.filter(item => item && item.popup);
        activePopups.sort((a, b) => b.time - a.time);
        for (let i = root.maxPopupNotifications; i < activePopups.length; i++) {
            activePopups[i].popup = false;
            if (activePopups[i].timer) {
                activePopups[i].timer.stop();
                activePopups[i].timer.destroy();
                activePopups[i].timer = null;
            }
        }
        triggerListChange();
    }

    function limitNotificationsPerSummary(notifications) {
        var groups = {};
        notifications.forEach(notif => {
            const key = notif.appName + '|' + (notif.summary || '');
            if (!groups[key]) groups[key] = [];
            groups[key].push(notif);
        });

        const limitedNotifications = [];
        for (const key in groups) {
            const group = groups[key];
            group.sort((a, b) => b.time - a.time);
            limitedNotifications.push(...group.slice(0, 5));
        }
        return limitedNotifications;
    }

    function loadNotifications() {
        if (!SettingsService.cacheNotifications) {
            persistNotifications();
            return;
        }
        try {
            const data = JSON.parse(notifSettings.cachedJSON === "" ? "[]" : notifSettings.cachedJSON);
            root.list = data.map(jsonToNotif);
            trimLiveNotifications();
            
            let maxId = 0;
            root.list.forEach(notif => {
                if (notif.id > maxId) maxId = notif.id;
                if (notif.id <= -1000000) root.internalIdCounter = Math.max(root.internalIdCounter, Math.abs(notif.id) - 999999);
            });
            root.idOffset = maxId + 1;
        } catch (e) {
            console.log("No saved notifications or error loading:", e);
            root.list = [];
            root.idOffset = 0;
        }
    }

    // 💡 THE FIX 3: Merged latestTimeForApp tracking directly into groupsForList!
    function groupsForList(sourceList) {
        const groups = {};
        sourceList.forEach((notif) => {
            if (!notif || !notif.appName || (!notif.summary && !notif.body)) return;

            if (!groups[notif.appName]) {
                groups[notif.appName] = {
                    appName: notif.appName,
                    appIcon: notif.appIcon,
                    notifications: [],
                    time: 0,
                    historyPriority: 0,
                    totalCount: 0 
                };
            }
            
            let grp = groups[notif.appName];
            grp.notifications.push(notif);
            grp.totalCount++;
            
            // Automatically find the highest time for this group natively
            if (notif.time > grp.time) {
                grp.time = notif.time;
            }
            if ((notif.historyPriority || 0) > grp.historyPriority) {
                grp.historyPriority = notif.historyPriority;
            }
        });
        return groups;
    }

    function appNameListForGroups(groups) {
        return Object.keys(groups).sort((a, b) => {
            if (groups[b].historyPriority !== groups[a].historyPriority) {
                return groups[b].historyPriority - groups[a].historyPriority;
            }
            return groups[b].time - groups[a].time;
        });
    }

    property var groupsByAppName: groupsForList(root.list)
    property var popupGroupsByAppName: groupsForList(root.popupList)
    property var appNameList: appNameListForGroups(root.groupsByAppName)
    property var popupAppNameList: appNameListForGroups(root.popupGroupsByAppName)

    property int idOffset
    property int internalIdCounter: 1
    signal initDone
    signal notify(notification: var)
    signal discard(id: var)
    signal discardAll
    signal timeout(id: var)

    NotificationServer {
        id: notifServer
        actionsSupported: true
        bodyHyperlinksSupported: true
        bodyImagesSupported: true
        bodyMarkupSupported: true
        bodySupported: true
        imageSupported: true
        keepOnReload: false
        persistenceSupported: true
        actionIconsSupported: true
        inlineReplySupported: true
        
        onNotification: notification => {
            if (!SettingsService.enableNotifications) return;
            if (!notification || (!notification.summary && !notification.body)) return;

            notification.tracked = true;
            const newNotifObject = notifComponent.createObject(root, {
                "id": notification.id + root.idOffset,
                "notification": notification,
                "time": Date.now()
            });

            Qt.callLater(() => {
                appendNotification(newNotifObject);
                showPopup(newNotifObject, notification.expireTimeout < 0 ? SettingsService.notificationDuration : notification.expireTimeout);
                saveNotifications();
            });

            root.notify(newNotifObject);
        }
    }

    function notifyInternal(options) {
        if (!SettingsService.enableNotifications) return null;
        if (!options || (!options.summary && !options.body)) return null;

        if (options.replaceKey) {
            const existingIds = root.list.filter(notif => notif && notif.replaceKey === options.replaceKey).map(notif => notif.id);
            if (existingIds.length > 0) root.discardNotifications(existingIds);
        }

        const notificationId = -1000000 - root.internalIdCounter++;
        const newNotifObject = notifComponent.createObject(root, {
            "id": notificationId,
            "actions": options.actions || [],
            "appIcon": options.appIcon || "",
            "appName": options.appName || "Quickshell",
            "body": options.body || "",
            "image": options.image || "",
            "summary": options.summary || "",
            "time": options.time || Date.now(),
            "urgency": options.urgency || NotificationUrgency.Normal,
            "historyPriority": options.historyPriority || 0,
            "replaceKey": options.replaceKey || "",
            "localActionHandlers": options.actionHandlers || {},
            "popup": !root.popupInhibited && options.popup !== false,
            "isCached": false
        });

        appendNotification(newNotifObject);
        if (!root.popupInhibited && options.popup !== false) {
            showPopup(newNotifObject, options.expireTimeout ?? SettingsService.notificationDuration);
        }
        saveNotifications();
        root.notify(newNotifObject);
        return newNotifObject;
    }

    function focusNotificationApp(appName) {
        if (!appName) return;

        const safeName = appName.replace(/[.*+?^${}()|[\]\\]/g, "\\$&").replace(/\s+/g, ".*");
        const focusCommand = "hl.dsp.focus({ window = 'class:(?i).*" + safeName + ".*' })";
        Quickshell.execDetached({ command: ["hyprctl", "dispatch", focusCommand] });
    }

    function sendInlineReply(id, text) {
        if (!text || !text.trim()) return;

        Quickshell.execDetached({
            command: [
                "dbus-send", "--session", "--type=signal", "/",
                "org.freedesktop.Notifications.NotificationReplied",
                "uint32:" + id,
                "string:" + text
            ]
        });
    }

    function destroyNotification(notif) {
        if (!notif) return;
        if (notif.timer) {
            notif.timer.stop();
            notif.timer.destroy();
            notif.timer = null;
        }
        notif.destroy();
    }

    function discardNotification(id) {
        const index = root.list.findIndex(notif => notif.id === id);
        const notifServerIndex = notifServer.trackedNotifications.values.findIndex(notif => notif.id + root.idOffset === id);
        if (index !== -1) {
            const removedNotif = root.list[index];
            root.list.splice(index, 1);
            triggerListChange();
            destroyNotification(removedNotif);
            saveNotifications();
        }
        if (notifServerIndex !== -1) {
            notifServer.trackedNotifications.values[notifServerIndex].dismiss();
        }
        root.discard(id);
    }

    function discardNotifications(ids) {
        if (!ids || ids.length === 0) return;

        var idsMap = {};
        ids.forEach(id => { idsMap[id] = true; });

        const newList = root.list.filter(notif => !idsMap[notif.id]);
        const removedCount = root.list.length - newList.length;

        if (removedCount > 0) {
            const removedNotifications = root.list.filter(notif => idsMap[notif.id]);
            root.list = newList;
            triggerListChange();
            removedNotifications.forEach(destroyNotification);
            saveNotifications();
        }

        ids.forEach(id => {
            const notifServerIndex = notifServer.trackedNotifications.values.findIndex(notif => notif.id + root.idOffset === id);
            if (notifServerIndex !== -1) {
                notifServer.trackedNotifications.values[notifServerIndex].dismiss();
            }
            root.discard(id);
        });
    }

    function discardAllNotifications() {
        const removedNotifications = root.list.slice();
        root.list = [];
        triggerListChange();
        removedNotifications.forEach(destroyNotification);
        saveNotifications();
        notifServer.trackedNotifications.values.forEach(notif => { notif.dismiss(); });
        root.discardAll();
    }

    signal timeoutWithAnimation(id: var)

    Timer {
        id: timeoutAnimationTimer
        interval: 350
        running: false
        repeat: false
        property int notificationId: -1
        onTriggered: {
            const index = root.list.findIndex(notif => notif.id === notificationId);
            if (index !== -1 && root.list[index] != null) root.list[index].popup = false;
            root.timeout(notificationId);
        }
    }

    function timeoutNotification(id) {
        root.timeoutWithAnimation(id);
        timeoutAnimationTimer.notificationId = id;
        timeoutAnimationTimer.restart();
    }

    function timeoutAll() {
        root.popupList.forEach(notif => { root.timeout(notif.id); });
        root.popupList.forEach(notif => { notif.popup = false; });
    }

    function attemptInvokeAction(id, notifIdentifier, autoDiscard = true) {
        const notifIndex = root.list.findIndex(notif => notif.id === id);
        if (notifIndex !== -1) {
            const localHandlers = root.list[notifIndex].localActionHandlers || {};
            const localHandler = localHandlers[notifIdentifier];
            if (typeof localHandler === "function") localHandler(id);
        }

        const notifServerIndex = notifServer.trackedNotifications.values.findIndex(notif => notif.id + root.idOffset === id);
        if (notifServerIndex !== -1) {
            const notifServerNotif = notifServer.trackedNotifications.values[notifServerIndex];
            const action = notifServerNotif.actions.find(action => action.identifier === notifIdentifier);
            if (action) action.invoke();
        }
        if (autoDiscard) root.discardNotification(id);
    }

    function pauseGroupTimers(appName) {
        root.popupList.forEach(notif => { if (notif.appName === appName && notif.timer) notif.timer.pause(); });
    }

    function resumeGroupTimers(appName) {
        root.popupList.forEach(notif => { if (notif.appName === appName && notif.timer) notif.timer.resume(); });
    }

    function pauseAllTimers() {
        root.popupList.forEach(notif => { if (notif.timer) notif.timer.pause(); });
    }

    function resumeAllTimers() {
        root.popupList.forEach(notif => { if (notif.timer) notif.timer.resume(); });
    }

    function hideAllPopups() {
        root.popupList.forEach(notif => {
            notif.popup = false;
            if (notif.timer) {
                notif.timer.stop();
                notif.timer.destroy();
                notif.timer = null;
            }
        });
    }

    function triggerListChange() {
        root.list = root.list.slice(0);
    }

    property int activeXhrCount: 0
    property int maxConcurrentXhr: 3

    function cacheImageAsBase64(imageUrl, callback) {
        if (!imageUrl || imageUrl.startsWith("data:")) { callback(imageUrl); return; }
        if (!imageUrl.startsWith("http://") && !imageUrl.startsWith("https://")) { callback(imageUrl); return; }
        if (imageUrl.length > 2048) { callback(imageUrl); return; }
        if (activeXhrCount >= maxConcurrentXhr) { callback(imageUrl); return; }

        activeXhrCount++;
        var xhr = new XMLHttpRequest();
        xhr.open("GET", imageUrl, true);
        xhr.responseType = "arraybuffer";
        xhr.timeout = 5000;

        var cleanupXhr = function () { activeXhrCount--; xhr = null; };

        xhr.onload = function () {
            if (xhr.status === 200 && xhr.response) {
                try {
                    var arrayBuffer = xhr.response;
                    var bytes = new Uint8Array(arrayBuffer);
                    var binary = '';
                    var len = Math.min(bytes.byteLength, 1024 * 1024);
                    for (var i = 0; i < len; i++) binary += String.fromCharCode(bytes[i]);
                    var base64 = btoa(binary);

                    var mimeType = "image/png";
                    var lowerUrl = imageUrl.toLowerCase();
                    if (lowerUrl.includes(".jpg") || lowerUrl.includes(".jpeg")) mimeType = "image/jpeg";
                    else if (lowerUrl.includes(".gif")) mimeType = "image/gif";
                    else if (lowerUrl.includes(".webp")) mimeType = "image/webp";

                    callback("data:" + mimeType + ";base64," + base64);
                } catch (e) { callback(imageUrl); }
            } else { callback(imageUrl); }
            cleanupXhr();
        };

        xhr.onerror = function () { callback(imageUrl); cleanupXhr(); };
        xhr.ontimeout = function () { callback(imageUrl); cleanupXhr(); };
        xhr.send();
    }

    Component.onCompleted: {
        // 💡 THE FIX 4: Call loadNotifications manually instead of relying on the old FileView
        loadNotifications();
        root.initDone();
    }
}
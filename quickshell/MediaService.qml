pragma Singleton
pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Services.Mpris

Singleton {
    id: root

    readonly property var players: (Mpris.players.values ?? []).filter(player =>
        player.dbusName !== "org.mpris.MediaPlayer2.playerctld")
    property string lastPlayerName: ""
    readonly property MprisPlayer player: players.find(player => player.isPlaying)
        ?? players.find(player => player.dbusName === lastPlayerName)
        ?? players[0] ?? null

    onPlayerChanged: Qt.callLater(rememberPlayer)

    function rememberPlayer(): void {
        if (root.player) root.lastPlayerName = root.player.dbusName;
    }
}

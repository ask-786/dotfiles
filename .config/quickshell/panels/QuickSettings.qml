import QtQuick
import Quickshell
import Quickshell.Services.UPower
import Quickshell.Services.Pipewire
import Quickshell.Networking
import Quickshell.Bluetooth
import Quickshell.Io
import qs
import qs.components
import qs.services

// GNOME-style quick settings: battery + power, sliders, toggle tiles and
// system stats. Wi-Fi, Bluetooth and Sound open detail pages that slide in,
// and so does Settings from the gear in the header.
Drawer {
    id: root

    name: "quick"
    align: Qt.AlignRight
    contentWidth: 400

    property string page: "" // "" = main, or "wifi" | "bluetooth" | "audio" | "settings"
    property string detail: "" // last detail page, kept while sliding back
    property bool powerMenu: false

    function go(target) {
        page = target;
    }

    function run(cmd) {
        Panels.close();
        Quickshell.execDetached(cmd);
    }

    onOpenChanged: {
        if (open) {
            page = Panels.page;
            if (Panels.powerMenu) {
                powerMenu = true;
                Panels.powerMenu = false;
            }
        } else {
            page = "";
            powerMenu = false;
            Panels.powerMenu = false;
        }
    }

    Connections {
        target: Panels

        function onPageChanged() {
            if (root.open)
                root.page = Panels.page;
        }
    }

    onPageChanged: {
        if (page)
            detail = page;
        Net.setScanning(page === "wifi");
        if (page !== "bluetooth" && Bt.adapter?.discovering)
            Bt.adapter.discovering = false;
        // Pairing questions show on this page while it's up, else as popups.
        if (page === "bluetooth")
            Bt.pageScreen = root.bar.screenName;
        else if (Bt.pageScreen === root.bar.screenName)
            Bt.pageScreen = "";
    }

    Item {
        id: pages

        width: parent.width
        implicitHeight: root.page ? detailLoader.implicitHeight : mainPage.implicitHeight
        clip: true

        Item {
            x: root.page ? -pages.width - Theme.padding : 0
            width: pages.width

            Behavior on x {
                NumberAnimation {
                    duration: Theme.slow
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.emphasized
                }
            }

            MainPage {
                id: mainPage
                width: pages.width
            }

            Loader {
                id: detailLoader

                x: pages.width + Theme.padding
                width: pages.width
                sourceComponent: root.detail === "wifi" ? wifiPage
                               : root.detail === "bluetooth" ? bluetoothPage
                               : root.detail === "audio" ? audioPage
                               : root.detail === "settings" ? settingsPage : null
            }
        }
    }

    // ---------------------------------------------------------------- main

    component MainPage: Column {
        spacing: 14

        // Battery summary + lock/power buttons
        Item {
            width: parent.width
            height: 44

            // Stops short of the clock; a long status elides.
            Row {
                id: batteryRow

                anchors.left: parent.left
                anchors.right: clockColumn.left
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                spacing: 10
                visible: Battery.available

                Icon {
                    id: batteryIcon

                    anchors.verticalCenter: parent.verticalCenter
                    text: Battery.icon
                    size: 28
                    color: Battery.low ? Theme.red : Battery.charging ? Theme.green : Theme.fg
                }

                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    width: batteryRow.width - batteryIcon.width - batteryRow.spacing

                    StyledText {
                        text: `${Battery.percent}%`
                        font.pixelSize: Theme.fontSize + 4
                        font.bold: true
                    }
                    StyledText {
                        width: parent.width
                        text: Battery.status
                        color: Theme.fgDim
                        font.pixelSize: Theme.fontSize - 2
                    }
                }
            }

            // Small clock, handy while the bar is hidden over fullscreen windows.
            SystemClock {
                id: clock
                enabled: !Sleep.sleeping // re-read the time on wake
                precision: SystemClock.Minutes
            }

            Column {
                id: clockColumn

                anchors.right: headerButtons.left
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter

                StyledText {
                    anchors.right: parent.right
                    text: Qt.formatTime(clock.date, "hh:mm AP")
                    font.bold: true
                }
                StyledText {
                    anchors.right: parent.right
                    text: Qt.formatDate(clock.date, "ddd, MMM d")
                    color: Theme.fgDim
                    font.pixelSize: Theme.fontSize - 2
                }
            }

            Row {
                id: headerButtons

                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8

                // Devices panel (per-bud battery and the like), also SUPER+B
                IconButton {
                    icon: Icons.devices
                    active: Panels.isOpen("devices", root.bar.screenName)
                    onClicked: Panels.toggle("devices", root.bar.screenName)
                }
                IconButton {
                    icon: Icons.cog
                    onClicked: root.go("settings")
                }
                IconButton {
                    icon: Icons.lock
                    onClicked: root.run(["loginctl", "lock-session"])
                }
                IconButton {
                    icon: Icons.power
                    active: root.powerMenu
                    onClicked: root.powerMenu = !root.powerMenu
                }
            }
        }

        // Power actions, revealed by the power button
        Item {
            width: parent.width
            height: root.powerMenu ? powerRow.implicitHeight : 0
            visible: height > 0
            clip: true
            opacity: root.powerMenu ? 1 : 0

            Behavior on height {
                NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic }
            }
            Behavior on opacity {
                NumberAnimation { duration: Theme.normal }
            }

            Row {
                id: powerRow

                readonly property real itemWidth: (width - 3 * spacing) / 4

                width: parent.width
                spacing: 8

                PowerButton {
                    width: powerRow.itemWidth
                    icon: Icons.sleep
                    label: "Suspend"
                    confirm: false
                    onActivated: root.run(["systemctl", "suspend"])
                }
                PowerButton {
                    width: powerRow.itemWidth
                    icon: Icons.logout
                    label: "Log out"
                    onActivated: root.run(["hyprshutdown"])
                }
                PowerButton {
                    width: powerRow.itemWidth
                    icon: Icons.restart
                    label: "Restart"
                    onActivated: root.run(["systemctl", "reboot"])
                }
                PowerButton {
                    width: powerRow.itemWidth
                    icon: Icons.power
                    label: "Shut down"
                    onActivated: root.run(["systemctl", "poweroff"])
                }
            }
        }

        // Sliders
        Column {
            width: parent.width
            spacing: 8

            Row {
                width: parent.width
                spacing: 8

                StyledSlider {
                    width: parent.width - 42
                    icon: Audio.icon
                    value: Audio.volume
                    dimmed: Audio.muted
                    onMoved: v => Audio.setVolume(v)
                    onIconClicked: Audio.toggleMute()
                }
                IconButton {
                    anchors.verticalCenter: parent.verticalCenter
                    icon: Icons.chevronRight
                    onClicked: root.go("audio")
                }
            }

            StyledSlider {
                width: parent.width - 42
                visible: Audio.source !== null
                icon: Audio.micMuted ? Icons.micOff : Icons.mic
                value: Audio.micVolume
                dimmed: Audio.micMuted
                onMoved: v => Audio.setMicVolume(v)
                onIconClicked: Audio.toggleMic()
            }

            StyledSlider {
                width: parent.width - 42
                visible: Stats._backlightDir !== ""
                icon: Icons.brightness
                value: Stats.brightness / 100
                onMoved: v => Stats.setBrightness(v * 100)
            }
        }

        // Toggle tiles
        Grid {
            id: tiles

            readonly property real tileWidth: (width - columnSpacing) / 2

            width: parent.width
            columns: 2
            columnSpacing: 8
            rowSpacing: 8

            Tile {
                width: tiles.tileWidth
                icon: Net.icon
                title: "Wi-Fi"
                subtitle: Net.label
                active: Net.wifiEnabled
                hasDetails: true
                onToggled: Net.toggleWifi()
                onDetailsRequested: root.go("wifi")
            }
            Tile {
                width: tiles.tileWidth
                icon: Bt.icon
                title: "Bluetooth"
                subtitle: Bt.label
                active: Bt.enabled
                hasDetails: true
                onToggled: Bt.toggle()
                onDetailsRequested: root.go("bluetooth")
            }
            Tile {
                width: tiles.tileWidth
                icon: [Icons.leaf, Icons.balance, Icons.rocket][PowerProfiles.profile] ?? Icons.balance
                title: "Power mode"
                subtitle: System.profileName
                active: PowerProfiles.profile !== PowerProfile.Balanced
                onToggled: System.cycleProfile()
            }
            Tile {
                width: tiles.tileWidth
                icon: Icons.night
                title: "Night light"
                subtitle: System.nightLight ? `${System.nightTemperature} K` : "Off"
                active: System.nightLight
                onToggled: System.toggleNightLight()
            }
            Tile {
                width: tiles.tileWidth
                icon: System.dnd ? Icons.bellOff : Icons.bell
                title: "Do not disturb"
                subtitle: System.dnd ? "Notifications paused" : "Off"
                active: System.dnd
                onToggled: System.toggleDnd()
            }
            Tile {
                width: tiles.tileWidth
                icon: Icons.coffee
                title: "Caffeine"
                subtitle: System.caffeine ? "Staying awake" : "Off"
                active: System.caffeine
                onToggled: System.caffeine = !System.caffeine
            }
        }

        // System stats
        Rectangle {
            width: parent.width
            height: stats.implicitHeight + 24
            radius: Theme.radius
            color: Theme.surface

            Column {
                id: stats

                x: 14
                y: 12
                width: parent.width - 28
                spacing: 12

                Grid {
                    id: statGrid

                    readonly property real cellWidth: (width - columnSpacing) / 2

                    width: parent.width
                    columns: 2
                    columnSpacing: 16
                    rowSpacing: 12

                    StatBar {
                        width: statGrid.cellWidth
                        icon: Icons.cpu
                        label: "CPU"
                        value: `${Stats.cpu}%`
                        fraction: Stats.cpu / 100
                    }
                    StatBar {
                        width: statGrid.cellWidth
                        icon: Icons.memory
                        label: "Memory"
                        value: `${Stats.memUsed.toFixed(1)}G`
                        fraction: Stats.memPercent / 100
                    }
                    StatBar {
                        width: statGrid.cellWidth
                        icon: Icons.thermometer
                        label: "Temp"
                        value: `${Stats.temp}°C`
                        fraction: Stats.temp / 100
                        warn: Stats.temp >= 80
                    }
                    StatBar {
                        width: statGrid.cellWidth
                        icon: "\u{F04E1}"
                        label: "Swap"
                        value: `${Stats.swapUsed.toFixed(1)}G`
                        fraction: Stats.swapPercent / 100
                    }
                }

                // Network and GPU over the last minute, side by side; one
                // takes the whole row when the other has nothing to show.
                Row {
                    id: graphRow

                    readonly property int shown: (Stats.iface !== "" ? 1 : 0) + (Stats.gpuAvailable ? 1 : 0)
                    readonly property real tileWidth: shown > 1 ? statGrid.cellWidth : width

                    width: parent.width
                    spacing: statGrid.columnSpacing
                    visible: shown > 0

                    // Rates drop the "/s" to fit half a row.
                    GraphTile {
                        width: graphRow.tileWidth
                        visible: Stats.iface !== ""
                        leftIcon: Icons.down
                        leftIconColor: Theme.green
                        leftText: Stats.formatRate(Stats.rxRate).slice(0, -2)
                        leftIsValue: true
                        rightIcon: Icons.up
                        rightText: Stats.formatRate(Stats.txRate).slice(0, -2)
                        series: [
                            { values: Stats.txHistory, color: Theme.fgDim, fill: false },
                            { values: Stats.rxHistory, color: Theme.green, fill: true }
                        ]
                        minMax: 10000 // 10 kB/s
                        footer: Stats.ipAddr ? `${Stats.iface} · ${Stats.ipAddr}` : Stats.iface
                    }

                    GraphTile {
                        width: graphRow.tileWidth
                        visible: Stats.gpuAvailable
                        leftIcon: Icons.gpu
                        leftText: "GPU"
                        rightText: `${Stats.gpu}%`
                        series: [{ values: Stats.gpuHistory, color: Theme.fgDim, fill: true }]
                        max: 100
                        footer: Stats.gpuFreq > 0 ? `${Stats.gpuFreq} MHz` : "Idle"
                        footerRight: Stats.gpuTemp > 0 ? `${Stats.gpuTemp}°C` : ""
                    }
                }
            }
        }
    }

    component PowerButton: Rectangle {
        id: btn

        property string icon
        property string label
        property bool confirm: true
        property bool armed: false

        signal activated

        implicitHeight: 66
        radius: Theme.radius
        color: armed ? Theme.urgentBg : Theme.surface
        border.width: 1
        border.color: armed ? Theme.urgentBorder : Theme.border

        Behavior on color {
            ColorAnimation { duration: Theme.normal }
        }

        Column {
            anchors.centerIn: parent
            spacing: 4

            Icon {
                anchors.horizontalCenter: parent.horizontalCenter
                text: btn.icon
                size: 20
                color: btn.armed ? Theme.primaryFg : Theme.fg
            }
            StyledText {
                anchors.horizontalCenter: parent.horizontalCenter
                text: btn.armed ? "Confirm" : btn.label
                color: btn.armed ? Theme.primaryFg : Theme.fgDim
                font.pixelSize: Theme.fontSize - 2
            }
        }

        StateLayer {
            radius: Theme.radius
            onClicked: {
                if (!btn.confirm || btn.armed) {
                    btn.armed = false;
                    btn.activated();
                } else {
                    btn.armed = true;
                    disarm.restart();
                }
            }
        }

        // Second click must come within 3 s.
        Timer {
            id: disarm
            interval: 3000
            onTriggered: btn.armed = false
        }
    }

    // ---------------------------------------------------------------- pages

    Component {
        id: wifiPage
        WifiPage {}
    }

    Component {
        id: bluetoothPage
        BluetoothPage {}
    }

    Component {
        id: audioPage
        AudioPage {}
    }

    Component {
        id: settingsPage
        SettingsPage {}
    }

    component WifiPage: Column {
        spacing: 10

        PageHeader {
            width: parent.width
            title: "Wi-Fi"
            onBack: root.go("")

            IconButton {
                visible: Net.wifiEnabled
                icon: Icons.refresh
                active: Net.scanning
                spinning: active
                onClicked: Net.rescan()
            }

            StyledSwitch {
                anchors.verticalCenter: parent.verticalCenter
                checked: Net.wifiEnabled
                onToggled: Net.toggleWifi()
            }
        }

        StyledText {
            width: parent.width
            visible: !Net.wifiEnabled || Net.networks.length === 0
            height: 60
            horizontalAlignment: Text.AlignHCenter
            text: Net.wifiEnabled ? "Searching for networks…" : "Wi-Fi is off"
            color: Theme.fgDim
        }

        ListView {
            width: parent.width
            height: Math.min(contentHeight, 6 * 52)
            visible: Net.wifiEnabled && count > 0
            clip: true
            spacing: 4
            boundsBehavior: Flickable.StopAtBounds
            model: ScriptModel {
                values: Net.networks
            }
            delegate: WifiRow {}
        }

        TextButton {
            anchors.horizontalCenter: parent.horizontalCenter
            icon: Icons.cog
            text: "Network settings"
            onClicked: root.run(["nm-connection-editor"])
        }
    }

    component WifiRow: Column {
        id: row

        required property var modelData
        readonly property var net: modelData
        readonly property bool secured: net.security !== WifiSecurityType.Open
        property bool askPassword: false
        property bool failed: false

        function submit() {
            if (password.text === "")
                return;
            failed = false;
            net.connectWithPsk(password.text);
            password.text = "";
            askPassword = false;
        }

        width: ListView.view.width
        spacing: 4

        ListItem {
            width: parent.width
            icon: Icons.level(Icons.wifiLevels, Net.strength(row.net))
            title: row.net.name
            subtitle: row.net.stateChanging ? (row.net.connected ? "Disconnecting…" : "Connecting…")
                    : row.net.connected ? "Connected"
                    : row.failed ? "Couldn't connect"
                    : row.net.known ? "Saved"
                    : row.secured ? "Secured" : "Open"
            highlighted: row.net.connected

            Icon {
                visible: row.secured
                text: Icons.lock
                size: 14
                color: Theme.fgMuted
            }

            onClicked: {
                row.failed = false;
                if (row.net.connected)
                    row.net.disconnect();
                else if (row.net.known || !row.secured)
                    row.net.connect();
                else
                    row.askPassword = !row.askPassword;
            }
        }

        Connections {
            target: row.net

            function onConnectionFailed(reason) {
                row.failed = true;
                if (row.secured)
                    row.askPassword = true;
            }
        }

        Rectangle {
            width: parent.width
            height: 42
            visible: row.askPassword
            radius: Theme.radius
            color: Theme.surfaceHigh

            onVisibleChanged: if (visible) password.forceActiveFocus()

            TextInput {
                id: password

                anchors.left: parent.left
                anchors.right: connectButton.left
                anchors.margins: 14
                anchors.verticalCenter: parent.verticalCenter
                echoMode: TextInput.Password
                color: Theme.fg
                selectionColor: Theme.primary
                font.family: Theme.font
                font.pixelSize: Theme.fontSize
                clip: true
                onAccepted: row.submit()

                StyledText {
                    visible: password.text === ""
                    text: "Password"
                    color: Theme.fgMuted
                }
            }

            IconButton {
                id: connectButton

                anchors.right: parent.right
                anchors.rightMargin: 4
                anchors.verticalCenter: parent.verticalCenter
                size: 34
                icon: Icons.check
                active: true
                onClicked: row.submit()
            }
        }
    }

    component BluetoothPage: Column {
        id: btPage

        property bool hasBlueberry: false
        property string forgetting: "" // device asking "Forget?" (right-click)

        spacing: 10

        PageHeader {
            width: parent.width
            title: "Bluetooth"
            onBack: root.go("")

            IconButton {
                visible: Bt.enabled
                icon: Icons.refresh
                active: Bt.adapter?.discovering ?? false
                spinning: active
                onClicked: Bt.adapter.discovering = !Bt.adapter.discovering
            }

            StyledSwitch {
                anchors.verticalCenter: parent.verticalCenter
                checked: Bt.enabled
                onToggled: Bt.toggle()
            }
        }

        StyledText {
            width: parent.width
            visible: !Bt.enabled || Bt.devices.length === 0
            height: 60
            horizontalAlignment: Text.AlignHCenter
            text: !Bt.enabled ? "Bluetooth is off" : "No devices. Tap ⟳ to search."
            color: Theme.fgDim
        }

        PairingPrompt {
            width: parent.width
            visible: Bt.request !== null
        }

        ListView {
            width: parent.width
            height: Math.min(contentHeight, 6 * 52)
            visible: Bt.enabled && count > 0
            clip: true
            spacing: 4
            boundsBehavior: Flickable.StopAtBounds
            model: ScriptModel {
                values: Bt.devices
            }

            delegate: Column {
                id: item

                required property var modelData
                readonly property var dev: modelData
                readonly property int battery: Bt.battery(dev)
                readonly property bool connecting: dev.state === BluetoothDeviceState.Connecting
                                                || Bt.connectingPath === dev.dbusPath
                readonly property bool busy: connecting || dev.pairing
                                          || dev.state === BluetoothDeviceState.Disconnecting
                // Known to this machine: paired, or trusted from a pairing that failed.
                readonly property bool known: dev.paired || dev.trusted
                readonly property bool confirming: btPage.forgetting === dev.dbusPath && known

                width: ListView.view.width
                spacing: 4

                ListItem {
                    width: parent.width
                    icon: Icons.forDevice(item.dev.icon ?? "")
                    title: item.dev.name
                    subtitle: item.dev.pairing ? "Pairing…"
                            : item.connecting ? "Connecting…"
                            : item.dev.state === BluetoothDeviceState.Disconnecting ? "Disconnecting…"
                            : item.dev.connected ? "Connected" + (item.battery >= 0 ? ` · ${item.battery}%` : "")
                            : item.dev.paired ? "Paired" : "Not paired"
                    highlighted: item.dev.connected && !item.busy

                    // Unpaired devices get a Pair button (the row does the same).
                    TextButton {
                        visible: !item.dev.paired && !item.busy
                        text: "Pair"
                        fg: Theme.accent
                        onClicked: Bt.pair(item.dev)
                    }

                    onClicked: {
                        if (item.busy)
                            return;
                        if (item.dev.connected)
                            item.dev.disconnect();
                        else if (item.dev.paired)
                            item.dev.connect();
                        else
                            Bt.pair(item.dev);
                    }

                    // Right-click: offer to forget it, behind a confirmation.
                    onRightClicked: {
                        if (item.known && !item.busy)
                            btPage.forgetting = item.confirming ? "" : item.dev.dbusPath;
                    }
                }

                Rectangle {
                    width: parent.width
                    height: forgetContent.implicitHeight + 2 * Theme.padding
                    visible: item.confirming
                    radius: Theme.radius
                    color: Theme.surface
                    border.width: 1
                    border.color: Theme.border

                    Column {
                        id: forgetContent

                        x: Theme.padding
                        y: Theme.padding
                        width: parent.width - 2 * Theme.padding
                        spacing: 4

                        StyledText {
                            width: parent.width
                            text: `Forget ${item.dev.name}?`
                            font.bold: true
                            wrapMode: Text.Wrap
                        }
                        StyledText {
                            width: parent.width
                            text: "You'll need to pair it again to use it."
                            color: Theme.fgDim
                            font.pixelSize: Theme.fontSize - 1
                            wrapMode: Text.Wrap
                        }

                        Row {
                            anchors.right: parent.right
                            topPadding: 6
                            spacing: 6

                            TextButton {
                                text: "Cancel"
                                onClicked: btPage.forgetting = ""
                            }
                            TextButton {
                                text: "Forget"
                                fg: Theme.red
                                onClicked: {
                                    btPage.forgetting = "";
                                    item.dev.forget();
                                }
                            }
                        }
                    }
                }
            }
        }

        // Only when blueberry is installed; checked each time the page loads.
        TextButton {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: btPage.hasBlueberry
            icon: Icons.cog
            text: "Bluetooth settings"
            onClicked: root.run(["blueberry"])
        }

        Process {
            running: true
            command: ["sh", "-c", "command -v blueberry"]
            onExited: code => btPage.hasBlueberry = code === 0
        }
    }

    component AudioPage: Column {
        spacing: 8

        PageHeader {
            width: parent.width
            title: "Sound"
            onBack: root.go("")
        }

        StyledText {
            text: "Output"
            color: Theme.fgDim
            font.pixelSize: Theme.fontSize - 2
            leftPadding: 4
        }

        Repeater {
            model: ScriptModel {
                values: Audio.sinks
            }

            ListItem {
                required property var modelData

                width: parent.width
                icon: modelData.properties?.["device.api"] === "bluez5" ? Icons.headset : Icons.speaker
                title: Audio.nodeName(modelData)
                highlighted: modelData.id === Audio.sink?.id
                onClicked: Pipewire.preferredDefaultAudioSink = modelData

                Icon {
                    visible: parent.parent.highlighted
                    text: Icons.check
                    color: Theme.accent
                }
            }
        }

        StyledText {
            text: "Input"
            color: Theme.fgDim
            font.pixelSize: Theme.fontSize - 2
            leftPadding: 4
            topPadding: 6
        }

        Repeater {
            model: ScriptModel {
                values: Audio.sources
            }

            ListItem {
                required property var modelData

                width: parent.width
                icon: Icons.mic
                title: Audio.nodeName(modelData)
                highlighted: modelData.id === Audio.source?.id
                onClicked: Pipewire.preferredDefaultAudioSource = modelData

                Icon {
                    visible: parent.parent.highlighted
                    text: Icons.check
                    color: Theme.accent
                }
            }
        }

        StyledText {
            text: "Alerts"
            color: Theme.fgDim
            font.pixelSize: Theme.fontSize - 2
            leftPadding: 4
            topPadding: 6
        }

        // Click the bell to hear the current level.
        StyledSlider {
            width: parent.width
            icon: AlertVolume.muted || AlertVolume.volume <= 0 ? Icons.bellOff : Icons.bellRing
            value: AlertVolume.muted ? 0 : AlertVolume.volume
            dimmed: AlertVolume.muted || AlertVolume.volume <= 0
            onMoved: v => AlertVolume.setVolume(v)
            onIconClicked: AlertVolume.test()
        }

        TextButton {
            anchors.horizontalCenter: parent.horizontalCenter
            icon: Icons.cog
            text: "Sound settings"
            onClicked: root.run(["pavucontrol"])
        }
    }

    // Options that have no page of their own; the gear in the header.
    component SettingsPage: Column {
        spacing: 8

        PageHeader {
            width: parent.width
            title: "Settings"
            onBack: root.go("")
        }

        StyledText {
            text: "Power"
            color: Theme.fgDim
            font.pixelSize: Theme.fontSize - 2
            leftPadding: 4
        }

        ListItem {
            width: parent.width
            icon: Icons.sleep
            title: "Stay awake while media plays"
            subtitle: "Don't suspend after 30 min idle"
            onClicked: Idle.setMediaAwake(!Idle.mediaAwake)

            StyledSwitch {
                checked: Idle.mediaAwake
                onToggled: Idle.setMediaAwake(!checked)
            }
        }

        StyledText {
            text: "Sound"
            color: Theme.fgDim
            font.pixelSize: Theme.fontSize - 2
            leftPadding: 4
            topPadding: 6
        }

        ListItem {
            width: parent.width
            icon: Icons.music
            title: "Lower media for alerts"
            subtitle: `To ${Math.round(Ducking.level * 100)}% while one plays`
            onClicked: Ducking.setEnabled(!Ducking.enabled)

            StyledSwitch {
                checked: Ducking.enabled
                onToggled: Ducking.setEnabled(!checked)
            }
        }

        StyledText {
            text: "Prayer"
            color: Theme.fgDim
            font.pixelSize: Theme.fontSize - 2
            leftPadding: 4
            topPadding: 6
        }

        ListItem {
            width: parent.width
            icon: Icons.mosque
            title: "Prayer times"
            subtitle: "Calendar card and alerts"
            onClicked: Prayer.setEnabled(!Prayer.enabled)

            StyledSwitch {
                checked: Prayer.enabled
                onToggled: Prayer.setEnabled(!checked)
            }
        }

        // The adhan, or just the popup.
        ListItem {
            width: parent.width
            visible: Prayer.enabled
            icon: Prayer.playAdhan ? Icons.volumeLevels[2] : Icons.volumeOff
            title: "Play the adhan"
            subtitle: Prayer.playAdhan ? "With the prayer popup" : "Popup only"
            onClicked: Prayer.setPlayAdhan(!Prayer.playAdhan)

            StyledSwitch {
                checked: Prayer.playAdhan
                onToggled: Prayer.setPlayAdhan(!checked)
            }
        }
    }
}

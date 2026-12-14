import QtQuick
import Quickshell
import Quickshell.Io
import qs.Common
import qs.Services
import qs.Widgets
import qs.Modules.Plugins
import qs.DCommon.Widgets

// Cloudflare WARP widget.
// State comes from `warp-cli -l status` (a stream that prints on every change), so the
// bar reacts at once without polling; JSON queries fill in the details on demand.
PluginComponent {
    id: root

    // ── Settings ──
    readonly property string cli: pluginData.cliPath || "warp-cli"
    readonly property bool showLabel: pluginData.showLabel ?? false
    readonly property bool hideWhenDisconnected: pluginData.hideWhenDisconnected ?? false

    // ── State ──
    property bool available: true
    property string status: "Unknown"          // Connected | Connecting | Disconnected | Unknown
    property string reason: ""
    property string mode: ""                   // warp | doh | warp+doh | dot | warp+dot | proxy | tunnel_only
    property string families: "off"            // off | malware | full
    property string accountType: ""
    property bool busy: false
    property string lastError: ""
    property var tunnel: ({})

    readonly property bool connected: status === "Connected"
    readonly property bool connecting: status === "Connecting" || busy
    readonly property color stateColor: !available ? Theme.error : connected ? Theme.primary : connecting ? Theme.warning : Theme.surfaceVariantText
    readonly property string stateIcon: !available ? "cloud_off" : connected ? "vpn_lock" : connecting ? "sync" : "vpn_key_off"

    readonly property var modes: [
        { id: "warp", label: "WARP", hint: "Tunnel all traffic, DNS over UDP" },
        { id: "warp+doh", label: "WARP+DoH", hint: "Tunnel all traffic, DNS over HTTPS" },
        { id: "doh", label: "DoH only", hint: "No tunnel, private DNS only" },
        { id: "proxy", label: "Proxy", hint: "SOCKS5 proxy on localhost" }
    ]
    readonly property var familyOptions: [
        { id: "off", label: "Off" },
        { id: "malware", label: "Malware" },
        { id: "full", label: "Malware + adult" }
    ]

    function run(args, done) {
        const p = cmdComponent.createObject(root, { command: [cli].concat(args) });
        p.finished.connect((code, out) => {
            if (done) done(code, out);
            p.destroy();
        });
        p.running = true;
    }

    function parseJson(text) {
        try { return JSON.parse(text); } catch (e) { return null; }
    }

    function refresh() {
        run(["-j", "status"], (code, out) => {
            const j = parseJson(out);
            if (code !== 0 || !j) {
                if (code === 127) available = false;
                return;
            }
            available = true;
            status = j.status || "Unknown";
            reason = typeof j.reason === "string" ? j.reason : "";
            if (connected && root.popoutOpen) refreshTunnel();
        });
        run(["-j", "settings"], (code, out) => {
            const j = parseJson(out);
            const s = j?.settings;
            if (!s) return;
            mode = String(s.operation_mode || "").toLowerCase();
            const fam = s.families ?? s.dns_families ?? null;
            families = !fam ? "off" : (String(fam).toLowerCase().indexOf("full") >= 0 ? "full" : "malware");
        });
        if (!accountType) {
            run(["-j", "registration", "show"], (code, out) => {
                const j = parseJson(out);
                accountType = j?.account?.type ?? "";
            });
        }
    }

    function refreshTunnel() {
        run(["-j", "tunnel", "stats"], (code, out) => {
            const j = parseJson(out);
            tunnel = (code === 0 && j && !j.error) ? j : {};
        });
    }

    function toggle() {
        if (!available || busy) return;
        busy = true;
        lastError = "";
        const target = connected || status === "Connecting" ? "disconnect" : "connect";
        run([target], (code, out) => {
            busy = false;
            if (code !== 0) lastError = out.trim().split("\n").pop();
            refresh();
        });
    }

    function setMode(id) {
        if (id === mode || busy) return;
        busy = true;
        const wasConnected = connected;
        run(["mode", id], (code, out) => {
            if (code !== 0) {
                busy = false;
                lastError = out.trim().split("\n").pop();
                return;
            }
            mode = id;
            // A mode change drops the tunnel; bring it back if it was up.
            if (wasConnected) run(["connect"], () => { busy = false; refresh(); });
            else { busy = false; refresh(); }
        });
    }

    function setFamilies(id) {
        if (id === families || busy) return;
        busy = true;
        run(["dns", "families", id], (code, out) => {
            busy = false;
            if (code === 0) families = id;
            else lastError = out.trim().split("\n").pop();
        });
    }

    property bool popoutOpen: false
    onPopoutOpenChanged: if (popoutOpen) refresh()
    // An error from the last action says nothing once the connection has moved on.
    onStatusChanged: lastError = ""

    // ── Live status stream ──
    property Process listener: Process {
        command: [root.cli, "-l", "status"]
        running: root.available
        stdout: SplitParser {
            onRead: line => {
                const m = line.match(/Status update:\s*(\w+)/);
                if (m) root.status = m[1];
                debounce.restart();
            }
        }
        onExited: code => {
            if (code === 127) root.available = false;
            else restartListener.restart();
        }
    }
    property Timer restartListener: Timer {
        interval: 5000
        onTriggered: root.listener.running = root.available
    }
    property Timer debounce: Timer {
        interval: 400
        onTriggered: root.refresh()
    }
    property Timer tunnelTimer: Timer {
        interval: 3000
        repeat: true
        running: root.popoutOpen && root.connected
        onTriggered: root.refreshTunnel()
    }

    // One-shot command: emits finished(code, output) once both the process has exited
    // and its output has been read (the two can arrive in either order).
    property Component cmdComponent: Component {
        Process {
            id: proc
            signal finished(int code, string out)
            property string out: ""
            property string err: ""
            property int code: -1
            property int pending: 3
            function step() {
                if (--pending === 0) finished(code, out || err);
            }
            stdout: StdioCollector { onStreamFinished: { proc.out = text; proc.step(); } }
            stderr: StdioCollector { onStreamFinished: { proc.err = text; proc.step(); } }
            onExited: exitCode => { proc.code = exitCode; proc.step(); }

            // A program that cannot be started reports no exit, only that it stopped running.
            property bool launched: false
            onStarted: launched = true
            onRunningChanged: if (!running && !launched) finished(127, "warp-cli not found")
        }
    }

    Component.onCompleted: refresh()

    // ── Bar ──
    pillClickAction: () => root.toggle()
    pillRightClickAction: () => root.openOwnPopout()

    // Opens this plugin's own popout even when a click action is set
    // (PluginComponent.triggerPopout() runs pillClickAction if there is one).
    function openOwnPopout() {
        const action = pillClickAction;
        pillClickAction = null;
        triggerPopout();
        pillClickAction = action;
    }
    popoutWidth: 380
    conditionVisible: !(hideWhenDisconnected && !connected && !connecting)

    // Control Center tile
    ccWidgetIcon: stateIcon
    ccWidgetPrimaryText: "WARP"
    ccWidgetSecondaryText: !available ? "Not installed" : connecting ? "Connecting…" : connected ? (modes.find(m => m.id === mode)?.label ?? "Connected") : "Off"
    ccWidgetIsActive: connected
    onCcWidgetToggled: toggle()

    component PillContent: Row {
        spacing: Theme.spacingXS
        DIcon {
            name: root.stateIcon
            size: Theme.barIconSize(root.barThickness, -4)
            color: root.stateColor
            anchors.verticalCenter: parent.verticalCenter
            RotationAnimation on rotation {
                running: root.connecting
                from: 0; to: 360; duration: 1200; loops: Animation.Infinite
                onStopped: parent.rotation = 0
            }
        }
        StyledText {
            visible: root.showLabel && !root.isVertical
            text: "WARP"
            font.pixelSize: Theme.barTextSize(root.barThickness, root.barConfig?.fontScale)
            font.weight: Font.Medium
            color: root.connected ? Theme.primary : Theme.surfaceText
            anchors.verticalCenter: parent.verticalCenter
        }
    }

    horizontalBarPill: Component { PillContent {} }
    verticalBarPill: Component { PillContent {} }

    // ── Popout ──
    popoutContent: Component {
        PopoutComponent {
            id: pop
            headerText: "Cloudflare WARP"
            detailsText: root.accountType ? (root.accountType === "free" ? "Free account" : root.accountType.charAt(0).toUpperCase() + root.accountType.slice(1) + " account") : ""
            showCloseButton: false
            onVisibleChanged: root.popoutOpen = visible

            Column {
                width: parent.width
                spacing: Theme.spacingM

                // Status + switch
                StyledRect {
                    width: parent.width
                    height: 72
                    radius: Theme.cornerRadius
                    color: root.connected ? Theme.withAlpha(Theme.primary, 0.14) : Theme.surfaceContainerHigh

                    Row {
                        anchors.left: parent.left
                        anchors.leftMargin: Theme.spacingL
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: Theme.spacingM

                        DIcon {
                            name: root.stateIcon
                            size: 30
                            color: root.stateColor
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 2
                            StyledText {
                                text: !root.available ? "warp-cli not found" : root.connecting ? "Connecting…" : root.connected ? "Protected" : "Not connected"
                                font.pixelSize: Theme.fontSizeLarge
                                font.weight: Font.DemiBold
                                color: Theme.surfaceText
                            }
                            StyledText {
                                text: root.lastError || (root.connected ? "Traffic goes through Cloudflare" : (root.reason && root.reason !== "Manual" ? root.reason : "Your traffic is not tunnelled"))
                                font.pixelSize: Theme.fontSizeSmall
                                color: root.lastError ? Theme.error : Theme.surfaceVariantText
                                width: 210
                                elide: Text.ElideRight
                            }
                        }
                    }
                    DToggle {
                        anchors.right: parent.right
                        anchors.rightMargin: Theme.spacingL
                        anchors.verticalCenter: parent.verticalCenter
                        hideText: true
                        enabled: root.available && !root.busy
                        checked: root.connected || root.status === "Connecting"
                        onClicked: root.toggle()
                    }
                }

                // Mode
                Column {
                    width: parent.width
                    spacing: Theme.spacingS
                    StyledText {
                        text: "Mode"
                        font.pixelSize: Theme.fontSizeSmall
                        font.weight: Font.Medium
                        color: Theme.surfaceVariantText
                    }
                    DButtonGroup {
                        width: parent.width
                        checkEnabled: false
                        arrowKeysSelect: false
                        model: root.modes.map(m => m.label)
                        currentIndex: Math.max(0, root.modes.findIndex(m => m.id === root.mode))
                        enabled: root.available && !root.busy
                        onSelectionChanged: (index, selected) => { if (selected) root.setMode(root.modes[index].id); }
                    }
                    StyledText {
                        text: root.modes.find(m => m.id === root.mode)?.hint ?? ""
                        font.pixelSize: Theme.fontSizeSmall
                        color: Theme.surfaceVariantText
                    }
                }

                // Families filter
                Column {
                    width: parent.width
                    spacing: Theme.spacingS
                    StyledText {
                        text: "Block (1.1.1.1 for Families)"
                        font.pixelSize: Theme.fontSizeSmall
                        font.weight: Font.Medium
                        color: Theme.surfaceVariantText
                    }
                    DButtonGroup {
                        width: parent.width
                        checkEnabled: false
                        arrowKeysSelect: false
                        model: root.familyOptions.map(f => f.label)
                        currentIndex: Math.max(0, root.familyOptions.findIndex(f => f.id === root.families))
                        enabled: root.available && !root.busy
                        onSelectionChanged: (index, selected) => { if (selected) root.setFamilies(root.familyOptions[index].id); }
                    }
                }

                // Tunnel details (shown while connected)
                Column {
                    visible: root.connected && Object.keys(root.tunnel).length > 0
                    width: parent.width
                    spacing: Theme.spacingXS
                    StyledText {
                        text: "Tunnel"
                        font.pixelSize: Theme.fontSizeSmall
                        font.weight: Font.Medium
                        color: Theme.surfaceVariantText
                    }
                    Repeater {
                        model: Object.keys(root.tunnel).filter(k => typeof root.tunnel[k] !== "object").slice(0, 8)
                        delegate: Row {
                            required property string modelData
                            width: parent.width
                            StyledText {
                                width: parent.width * 0.5
                                text: modelData.replace(/_/g, " ").replace(/^./, c => c.toUpperCase())
                                font.pixelSize: Theme.fontSizeSmall
                                color: Theme.surfaceVariantText
                            }
                            StyledText {
                                width: parent.width * 0.5
                                horizontalAlignment: Text.AlignRight
                                text: String(root.tunnel[modelData])
                                font.pixelSize: Theme.fontSizeSmall
                                font.features: { "tnum": 1 }
                                color: Theme.surfaceText
                                elide: Text.ElideLeft
                            }
                        }
                    }
                }
            }
        }
    }
}

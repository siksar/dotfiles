// Adanın sistem durumu: eski waybar adasının modüllerinin (bar.nix) karşılığı,
// tek yerde. Pahalı okumalar (nmcli, fan betiği, /proc) yalnız `live` iken döner
// — panel kapalıyken ada çatallanmaz. DND ve gece ışığı betikleri durum değişince
// $XDG_RUNTIME_DIR/hypr-island.refresh'e dokunur (scripts.nix): olay güdümlü.

pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Bluetooth
import Quickshell.Services.Pipewire
import Quickshell.Services.UPower
import "Paths.js" as P

Scope {
    id: sys

    // Açık ada sayısı (her çıkışın adası sayar); yoklama yalnız biri açıkken.
    property int engaged: 0
    readonly property bool live: sys.engaged > 0
    onLiveChanged: if (sys.live) sys.refresh()

    function refresh() {
        dndProc.running = true;
        nightProc.running = true;
        if (!sys.live)
            return;
        netProc.running = true;
        fanProc.running = true;
        sys.readStats();
    }

    function sh(argv) { Quickshell.execDetached(argv); }
    // Durum betiği yan etkisini bitirince yeniden oku.
    function after(ms) { settle.interval = ms; settle.restart(); }
    Timer { id: settle; onTriggered: sys.refresh() }

    FileView {
        path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/hypr-island.refresh"
        watchChanges: true
        printErrors: false
        onFileChanged: sys.refresh()
    }

    Timer {
        interval: 3000
        repeat: true
        running: sys.live
        onTriggered: sys.refresh()
    }
    // Barda CPU/RAM bölümü açıksa (Kor Merkezi → Bar) panel kapalıyken de seyrek oku.
    property bool statsWanted: false
    Timer {
        interval: 3000
        repeat: true
        running: sys.statsWanted && !sys.live
        triggeredOnStart: true
        onTriggered: sys.readStats()
    }

    // Kor Merkezi (home/apps/kor-center): tek örnek, sayfa adıyla açılır.
    function openCenter(page) { sys.sh(page ? [P.korCenter, page] : [P.korCenter]); }
    // Kor barı ağ simgesini kapalıyken de gösterir: 30 sn'de bir tek nmcli çatalı.
    Timer {
        interval: 30000
        repeat: true
        running: !sys.live
        triggeredOnStart: true
        onTriggered: netProc.running = true
    }
    // Gece ışığının takvim sınırı (21:00/07:00) sinyal yollamaz.
    Timer {
        interval: 60000
        repeat: true
        running: true
        onTriggered: nightProc.running = true
    }
    Component.onCompleted: sys.refresh()

    // ── rahatsız etme (mako kipi) ───────────────────────────────────────────
    property bool dnd: false
    Process {
        id: dndProc
        command: [P.dnd, "status"]
        stdout: StdioCollector { onStreamFinished: sys.dnd = this.text.indexOf('"class":"on"') >= 0 }
    }
    function toggleDnd() { sys.sh([P.dnd, "toggle"]); sys.dnd = !sys.dnd; }
    function clearNotifications() { sys.sh([P.makoctl, "dismiss", "--all"]); }

    // ── gece ışığı (hyprsunset) ─────────────────────────────────────────────
    property bool night: false
    Process {
        id: nightProc
        command: [P.nightLight, "status"]
        stdout: StdioCollector { onStreamFinished: sys.night = this.text.indexOf('"class":"on"') >= 0 }
    }
    function toggleNight() { sys.sh([P.nightLight, "toggle"]); sys.night = !sys.night; }

    // ── ağ ──────────────────────────────────────────────────────────────────
    property bool wifiOn: true
    property string netKind: "none"   // wifi | ethernet | none
    property string netName: ""
    property int netSignal: 0
    Process {
        id: netProc
        // Tarama tetiklemez (--rescan no); tek çatal, üç bilgi.
        command: ["sh", "-c", P.nmcli + " radio wifi; " + P.nmcli + " -t -f TYPE,STATE,CONNECTION dev; echo --; "
            + P.nmcli + " -t -f ACTIVE,SIGNAL dev wifi list --rescan no"]
        stdout: StdioCollector {
            onStreamFinished: {
                var lines = this.text.trim().split("\n");
                sys.wifiOn = lines[0] === "enabled";
                var kind = "none", name = "", signal = 0, inList = false;
                for (var i = 1; i < lines.length; i++) {
                    var l = lines[i];
                    if (l === "--") { inList = true; continue; }
                    var f = l.split(":");
                    if (!inList) {
                        if (f[1] !== "connected" || kind !== "none") continue;
                        if (f[0] === "wifi" || f[0] === "ethernet") { kind = f[0]; name = f.slice(2).join(":"); }
                    } else if (f[0] === "yes") {
                        signal = parseInt(f[1]) || 0;
                    }
                }
                sys.netKind = kind;
                sys.netName = name;
                sys.netSignal = signal;
            }
        }
    }
    function toggleWifi() { sys.sh([P.nmcli, "radio", "wifi", sys.wifiOn ? "off" : "on"]); sys.wifiOn = !sys.wifiOn; sys.after(1500); }
    // Wi-Fi ağ listesi (Kor barı ağ paneli): yalnız panel açılınca. rescan=true tarama ister.
    property var networks: []
    property bool scanning: false
    function scanWifi(rescan) {
        wifiList.command = [P.nmcli, "-t", "-f", "IN-USE,SSID,SIGNAL,SECURITY", "dev", "wifi", "list",
            "--rescan", rescan ? "yes" : "no"];
        sys.scanning = true;
        wifiList.running = true;
    }
    Process {
        id: wifiList
        stdout: StdioCollector {
            onStreamFinished: {
                var best = {};
                this.text.trim().split("\n").forEach(function (l) {
                    if (!l) return;
                    // nmcli -t alan içindeki ':' karakterini '\:' diye kaçırır.
                    var f = l.replace(/\\:/g, "\u0001").split(":").map(function (x) { return x.replace(/\u0001/g, ":"); });
                    var ssid = f[1] || "";
                    if (!ssid) return;
                    var n = { ssid: ssid, active: f[0] === "*", signal: parseInt(f[2]) || 0, secure: !!f[3] && f[3] !== "--" };
                    var o = best[ssid];
                    if (!o || n.active || (!o.active && n.signal > o.signal)) best[ssid] = n;
                });
                sys.networks = Object.keys(best).map(function (k) { return best[k]; })
                    .sort(function (a, b) { return (b.active - a.active) || (b.signal - a.signal); });
                sys.scanning = false;
            }
        }
    }
    // Bilinen/açık ağ doğrudan bağlanır; parola isteyen yeni ağda GNOME Wi-Fi paneli açılır.
    function connectWifi(ssid) {
        wifiConnect.command = [P.nmcli, "dev", "wifi", "connect", ssid];
        wifiConnect.running = true;
    }
    Process {
        id: wifiConnect
        onExited: function (code) { if (code !== 0) sys.wifiSettings(); sys.after(800); sys.scanWifi(false); }
    }

    // GNOME Ayarlar Wi-Fi paneli: GNOME dışında XDG_CURRENT_DESKTOP=GNOME şart.
    function wifiSettings() { sys.sh(["env", "XDG_CURRENT_DESKTOP=GNOME", P.uwsmApp, "--", P.gnomeControlCenter, "wifi"]); }

    // ── bluetooth ───────────────────────────────────────────────────────────
    readonly property var btAdapter: Bluetooth.defaultAdapter
    readonly property bool btOn: sys.btAdapter !== null && sys.btAdapter.enabled
    readonly property var btConnected: {
        if (!sys.btOn || !Bluetooth.devices)
            return [];
        return Bluetooth.devices.values.filter(function (d) { return d && d.connected; });
    }
    function toggleBt() { if (sys.btAdapter) sys.btAdapter.enabled = !sys.btAdapter.enabled; }
    function btSettings() { sys.sh([P.uwsmApp, "--", P.overskride]); }

    // ── uyanık tut (her çıkışın bar penceresi bir IdleInhibitor taşır) ──────
    property bool awake: false

    // ── güç profili ─────────────────────────────────────────────────────────
    readonly property int profile: PowerProfiles.profile
    readonly property bool hasPerformance: PowerProfiles.hasPerformanceProfile
    function setProfile(p) { PowerProfiles.profile = p; }
    function cycleProfile() {
        var order = [PowerProfile.PowerSaver, PowerProfile.Balanced];
        if (PowerProfiles.hasPerformanceProfile)
            order.push(PowerProfile.Performance);
        var i = order.indexOf(PowerProfiles.profile);
        PowerProfiles.profile = order[(i + 1) % order.length];
    }

    // ── ses ─────────────────────────────────────────────────────────────────
    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var source: Pipewire.defaultAudioSource
    // Çıkış aygıtları (akış değil, ses taşıyan sink'ler): ses panelinin seçim listesi.
    readonly property var sinks: Pipewire.nodes ? Pipewire.nodes.values.filter(function (n) {
        return n && n.isSink && !n.isStream && n.audio;
    }) : []
    PwObjectTracker { objects: [sys.sink, sys.source].filter(function (n) { return n; }) }
    function setSink(n) { Pipewire.preferredDefaultAudioSink = n; }
    readonly property real micVolume: sys.source && sys.source.audio ? sys.source.audio.volume : 0
    readonly property bool micMuted: sys.source && sys.source.audio ? sys.source.audio.muted : false
    function setMic(v) {
        if (sys.source && sys.source.audio) {
            sys.source.audio.muted = false;
            sys.source.audio.volume = Math.max(0, Math.min(1, v));
        }
    }
    function toggleMicMute() { if (sys.source && sys.source.audio) sys.source.audio.muted = !sys.source.audio.muted; }
    readonly property real volume: sys.sink && sys.sink.audio ? sys.sink.audio.volume : 0
    readonly property bool muted: sys.sink && sys.sink.audio ? sys.sink.audio.muted : false
    function setVolume(v) {
        if (sys.sink && sys.sink.audio) {
            sys.sink.audio.muted = false;
            sys.sink.audio.volume = Math.max(0, Math.min(1, v));
        }
    }
    function toggleMute() { if (sys.sink && sys.sink.audio) sys.sink.audio.muted = !sys.sink.audio.muted; }
    function mixer() { sys.sh([P.uwsmApp, "--", P.pwvucontrol]); }

    // ── parlaklık (amdgpu_bl1; sysfs inotify vermez → panel açıkken yoklanır) ─
    property real brightness: 0
    FileView { id: blNow; blockLoading: true; path: "/sys/class/backlight/amdgpu_bl1/brightness"; printErrors: false }
    FileView { id: blMax; blockLoading: true; path: "/sys/class/backlight/amdgpu_bl1/max_brightness"; printErrors: false }
    function setBrightness(v) {
        var pct = Math.round(Math.max(0.05, Math.min(1, v)) * 100);
        sys.brightness = pct / 100;
        sys.sh([P.brightnessctl, "-q", "-d", "amdgpu_bl1", "set", pct + "%"]);
    }

    // ── istatistikler ───────────────────────────────────────────────────────
    property int cpu: 0
    property int mem: 0
    property real memUsedGiB: 0
    property real memTotalGiB: 0
    property int temp: 0
    property bool dgpuAwake: false
    property string fanMode: ""
    property string fanLabel: ""
    property var _cpuPrev: null

    FileView { id: procStat; blockLoading: true; path: "/proc/stat"; printErrors: false }
    FileView { id: procMem; blockLoading: true; path: "/proc/meminfo"; printErrors: false }
    FileView { id: dgpuFile; blockLoading: true; path: "/sys/bus/pci/devices/0000:64:00.0/power/runtime_status"; printErrors: false }
    // hwmon numarası boot'a göre kayar → PCI yolundan bir kez çözülür.
    property string tempPath: ""
    FileView { id: tempFile; blockLoading: true; path: sys.tempPath; printErrors: false }
    Process {
        running: true
        command: ["sh", "-c", "echo /sys/devices/pci0000:00/0000:00:18.3/hwmon/hwmon*/temp1_input"]
        stdout: StdioCollector { onStreamFinished: sys.tempPath = this.text.trim().split(" ")[0] }
    }

    function readStats() {
        procStat.reload(); procMem.reload(); dgpuFile.reload(); blNow.reload(); blMax.reload();
        if (sys.tempPath) tempFile.reload();

        var f = (procStat.text() || "").split("\n")[0].trim().split(/\s+/).slice(1).map(Number);
        if (f.length >= 5) {
            var idle = f[3] + (f[4] || 0), total = f.reduce(function (a, b) { return a + b; }, 0);
            if (sys._cpuPrev) {
                var dt = total - sys._cpuPrev.total;
                if (dt > 0) sys.cpu = Math.round(100 * (1 - (idle - sys._cpuPrev.idle) / dt));
            }
            sys._cpuPrev = { idle: idle, total: total };
        }
        var m = {};
        (procMem.text() || "").split("\n").forEach(function (l) {
            var p = l.split(/:\s+/);
            if (p.length === 2) m[p[0]] = parseInt(p[1]);
        });
        if (m.MemTotal) {
            sys.memTotalGiB = m.MemTotal / 1048576;
            sys.memUsedGiB = (m.MemTotal - m.MemAvailable) / 1048576;
            sys.mem = Math.round(100 * (m.MemTotal - m.MemAvailable) / m.MemTotal);
        }
        sys.dgpuAwake = (dgpuFile.text() || "").trim() === "active";
        var t = parseInt(tempFile.text());
        if (t) sys.temp = Math.round(t / 1000);
        var bn = parseInt(blNow.text()), bm = parseInt(blMax.text());
        if (bm > 0) sys.brightness = bn / bm;
    }

    Process {
        id: fanProc
        command: [P.fanStatus]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    var j = JSON.parse(this.text);
                    sys.fanMode = j["class"] || "";
                    sys.fanLabel = String(j.text || "").replace(/^\S+\s+/, "");
                } catch (e) {}
            }
        }
    }
    function cycleFan() { sys.sh([P.systemctl, "start", "--no-block", "aero-fan-cycle.service"]); sys.after(700); }

    // ── pil (UPower) ────────────────────────────────────────────────────────
    readonly property var bat: UPower.displayDevice
    readonly property bool hasBattery: sys.bat !== null && sys.bat.isLaptopBattery
    readonly property int batPct: sys.hasBattery ? Math.round(sys.bat.percentage * 100) : 0
    readonly property real batWatts: sys.hasBattery ? Math.abs(sys.bat.changeRate) : 0
    readonly property bool charging: sys.hasBattery
        && (sys.bat.state === UPowerDeviceState.Charging || sys.bat.state === UPowerDeviceState.FullyCharged
            || sys.bat.state === UPowerDeviceState.PendingCharge)

    // Kalan süre (sn): şarjda dolmaya, pilde bitmeye.
    readonly property real batSeconds: !sys.hasBattery ? 0 : (sys.charging ? sys.bat.timeToFull : sys.bat.timeToEmpty)

    function btop() { sys.sh([P.uwsmApp, "--", "kitty", "btop"]); }
}

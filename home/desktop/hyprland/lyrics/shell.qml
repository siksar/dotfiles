// Şarkı sözleri yüzeyi (Super+M), UWSM Hyprland oturumu. Ryoku'daki `lyrics` bar
// eklentisinin (~/ryoku-plugins/lyrics) servisi ve paneli burada ryoku-shell'siz
// koşar: Main.qml (MPRIS + LRCLIB) ve Panel.qml (kayan sözler) eklentiyle aynı
// dosyalar; bu giriş onlara sahte bir pluginApi verip paneli odaktaki ekranın
// üstünde, adanın altında cam bir kartta açar. Tema Ryoku.PluginKit'ten
// (~/.cache/ryoku/colors.json, theme-sync'in yazdığı palet).
//@ pragma DefaultEnv QSG_RENDER_LOOP=threaded
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Ryoku.PluginKit.Singletons

ShellRoot {
    id: root

    // Açık olduğu çıkışın adı; "" kapalı.
    property string openOn: ""

    function toggle() {
        if (root.openOn !== "") {
            root.openOn = "";
            return;
        }
        const mon = Hyprland.focusedMonitor;
        root.openOn = mon ? mon.name : (Quickshell.screens.length ? Quickshell.screens[0].name : "");
    }

    // Eklenti sözleşmesinin bu oturumda gereken kısmı. Ayarlar varsayılanda
    // (turuncu, bar satırı yok); panel açık/kapalıyı buradan okur.
    QtObject {
        id: api
        readonly property var mainInstance: svc
        readonly property var pluginSettings: ({})
        readonly property bool panelOpen: root.openOn !== ""
        function togglePanel() { root.toggle(); }
        function openPanel() { if (root.openOn === "") root.toggle(); }
        function closePanel() { root.openOn = ""; }
        function saveSetting(key, value) {}
    }

    // Kartın yeri: serbest alanın kesri (0..1), her ekranda aynı oranda. Sürükleme
    // bitince ~/.local/state/hypr-lyrics.json'a yazılır (sabit yol: statePath
    // yapılandırma yoluna bağlı, store yolu her derlemede değişir).
    FileView {
        id: posFile
        path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/hypr-lyrics.json"
        blockLoading: true
        printErrors: false
        JsonAdapter {
            id: pos
            property real px: 0.5   // varsayılan: üst orta
            property real py: 0
            function save() { posFile.writeAdapter(); }
        }
    }

    Main {
        id: svc
        pluginApi: api
    }

    // Hyprland: hl.dsp.global("hypr-lyrics:toggle") — süreç doğmaz.
    GlobalShortcut {
        appid: "hypr-lyrics"
        name: "toggle"
        description: "Şarkı sözleri paneli"
        onPressed: root.toggle()
    }

    // Elle: qs -p … ipc call lyrics toggle
    IpcHandler {
        target: "lyrics"
        function toggle(): void { root.toggle(); }
    }

    Variants {
        model: Quickshell.screens

        Scope {
            id: perScreen
            required property ShellScreen modelData
            readonly property bool open: root.openOn === perScreen.modelData.name

            // Kapanış hareketi bitene dek yüzey yerinde kalır.
            Timer {
                id: hold
                interval: 360
            }
            onOpenChanged: if (!perScreen.open) hold.restart()

            LazyLoader {
                active: perScreen.open || hold.running

                // Yüzey tam ekran ve saydam; girdi yalnız kartta (mask), kart içinde
                // serbestçe sürüklenir. Yüzeyi taşımak her adımda layer'ı yeniden
                // yapılandırıp imleci kaydırırdı. Bar'ın ayırdığı şerit dışarıda kalır.
                PanelWindow {
                    id: win
                    screen: perScreen.modelData
                    WlrLayershell.namespace: "hypr-lyrics"
                    WlrLayershell.layer: WlrLayer.Top
                    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
                    exclusionMode: ExclusionMode.Normal
                    anchors { top: true; bottom: true; left: true; right: true }
                    color: "transparent"
                    mask: Region { item: card }

                    readonly property int edge: 10
                    // Kartın gidebildiği alan (px); konum bunun içinde kesir olarak saklanır.
                    readonly property real roomX: Math.max(0, win.width - card.width - 2 * edge)
                    readonly property real roomY: Math.max(0, win.height - card.height - 2 * edge)

                    // Sabit: dışarı tıklamak kapatmaz; yalnız Super+M (ya da kart
                    // odaktayken Esc).

                    Rectangle {
                        id: card
                        width: 420
                        height: panel.implicitHeight
                        x: win.edge + Math.round(pos.px * win.roomX)
                        y: win.edge + Math.round(pos.py * win.roomY)
                        radius: 18
                        color: Qt.rgba(Theme.cardTop.r, Theme.cardTop.g, Theme.cardTop.b, 0.72)
                        border.width: 1
                        border.color: Qt.rgba(svc.ink.r, svc.ink.g, svc.ink.b, grip.active ? 0.6 : 0.28)
                        Behavior on border.color { ColorAnimation { duration: 220 } }
                        clip: true
                        focus: true
                        Keys.onEscapePressed: root.openOn = ""

                        // Açılış: yukarıdan süzülüp belirir; yavaş ve yumuşak. Kayma
                        // x/y'de değil Translate'te: sürüklerken konum animasyonsuz kalsın.
                        property bool shown: false
                        Component.onCompleted: Qt.callLater(() => card.shown = Qt.binding(() => perScreen.open))
                        opacity: card.shown ? 1 : 0
                        scale: card.shown ? 1 : 0.97
                        transformOrigin: Item.Top
                        transform: Translate {
                            y: card.shown ? 0 : -14
                            Behavior on y { NumberAnimation { duration: 420; easing.type: Easing.OutCubic } }
                        }
                        Behavior on opacity { NumberAnimation { duration: 340; easing.type: Easing.OutCubic } }
                        Behavior on scale   { NumberAnimation { duration: 420; easing.type: Easing.OutCubic } }

                        Panel {
                            id: panel
                            width: parent.width
                            pluginApi: api
                            widthBudget: 420
                            active: perScreen.open
                        }

                        // Tutamak: üstte ince hap; başlık bölgesinin tamamı sürükler.
                        Rectangle {
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: 5
                            width: grip.active ? 52 : 36
                            height: 4
                            radius: 2
                            color: svc.ink
                            opacity: grip.active ? 0.85 : (gripHover.hovered ? 0.6 : 0.3)
                            Behavior on width   { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                            Behavior on opacity { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                        }

                        // Başlık (kapak + ad) sürükleme bölgesi; sözler listesi kendi
                        // kaydırmasını korusun diye onun dışında. Çift tık: varsayılan yer.
                        Item {
                            width: parent.width
                            height: 80
                            HoverHandler {
                                id: gripHover
                                cursorShape: grip.active ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                            }
                            DragHandler {
                                id: grip
                                target: null
                                property real sx: 0
                                property real sy: 0
                                onActiveChanged: {
                                    if (active) {
                                        sx = card.x - win.edge;
                                        sy = card.y - win.edge;
                                    } else {
                                        pos.save();
                                    }
                                }
                                onTranslationChanged: {
                                    if (!active)
                                        return;
                                    pos.px = win.roomX > 0 ? Math.max(0, Math.min(1, (sx + translation.x) / win.roomX)) : 0.5;
                                    pos.py = win.roomY > 0 ? Math.max(0, Math.min(1, (sy + translation.y) / win.roomY)) : 0;
                                }
                            }
                            TapHandler {
                                onDoubleTapped: {
                                    pos.px = 0.5;
                                    pos.py = 0;
                                    pos.save();
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

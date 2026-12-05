// Kor Merkezi — Hyprland, oturum, uygulama ve Nix ayarları tek pencerede (18 Eki 2026).
// Veri: korctl (Backend.qml); görünüm: Kor tasarım sistemi (Theme.qml).
// Tek örnek: kor-center betiği açık örneğe `ipc call center show <sayfa>` gönderir.
//@ pragma UseQApplication
//@ pragma DefaultEnv QSG_RENDER_LOOP=threaded
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

ShellRoot {
    id: root

    property string page: Quickshell.env("KOR_PAGE") || "overview"
    property string focusKey: ""
    property int focusNonce: 0   // aynı alana yeniden gidince de kaydır/parlat
    function go(p, key) {
        if (!p) return;
        root.focusKey = key || "";
        if (key) root.focusNonce += 1;
        root.page = p;
        win.visible = true;
    }

    IpcHandler {
        target: "center"
        // "show" Quickshell'in `ipc show` alt komutuyla çakışıyor → open.
        function open(page: string): void { root.go(page || root.page, ""); }
        function quit(): void { Qt.quit(); }
    }

    FloatingWindow {
        id: win
        title: "Kor Merkezi"
        visible: true
        implicitWidth: Theme.macos ? 980 : 1360
        implicitHeight: Theme.macos ? 680 : 880
        color: Theme.macos ? Theme.bg : "transparent"

        Rectangle {
            id: frame
            anchors.fill: parent
            color: Theme.macos ? Theme.bg : Theme.alpha(Theme.bg, 0.94)
            focus: true
            // Açılış: içerik büyüyerek ve solarak gelir (macOS kipinde hızlı ve sade).
            opacity: 0
            scale: Theme.macos ? 0.995 : 0.985
            Component.onCompleted: intro.start()
            ParallelAnimation {
                id: intro
                NumberAnimation { target: frame; property: "opacity"; to: 1; duration: Theme.macos ? 180 : 650; easing.type: Easing.OutCubic }
                NumberAnimation { target: frame; property: "scale"; to: 1; duration: Theme.macos ? 180 : 750; easing.type: Easing.OutCubic }
            }
            Keys.onPressed: e => {
                if ((e.modifiers & Qt.ControlModifier) && e.key === Qt.Key_F) { sidebar.focusSearch(); e.accepted = true; }
                else if (!Theme.plasma && (e.modifiers & Qt.ControlModifier) && e.key === Qt.Key_B) { root.go("build", ""); e.accepted = true; }
                else if ((e.modifiers & Qt.ControlModifier) && e.key === Qt.Key_Q) { Qt.quit(); e.accepted = true; }
                else if (!Theme.plasma && e.key === Qt.Key_Escape && diff.open) { diff.open = false; e.accepted = true; }
            }

            Sidebar {
                id: sidebar
                anchors.top: parent.top; anchors.bottom: parent.bottom; anchors.left: parent.left
                current: root.page
                onNavigate: (p, key) => root.go(p, key)
            }
            Rectangle { anchors.left: sidebar.right; width: 1; height: parent.height; color: Theme.hairline }

            // ── sayfa alanı: eski sayfa solar, yenisi hafifçe yukarı süzülerek gelir ──
            Item {
                id: stage
                anchors.left: sidebar.right; anchors.leftMargin: 1
                anchors.right: parent.right
                anchors.top: parent.top; anchors.bottom: parent.bottom

                property string shown: root.page
                property real reveal: 1
                Connections {
                    target: root
                    function onPageChanged() { swap.restart(); }
                }
                SequentialAnimation {
                    id: swap
                    NumberAnimation { target: stage; property: "reveal"; to: 0; duration: 180; easing.type: Theme.easeOut }
                    ScriptAction { script: stage.shown = root.page }
                    NumberAnimation { target: stage; property: "reveal"; to: 1; duration: Theme.slow; easing.type: Theme.easeIn }
                }

                Loader {
                    id: pageLoader
                    anchors.fill: parent
                    opacity: stage.reveal
                    transform: Translate { y: 18 * (1 - stage.reveal) }
                    readonly property var pageObj: Backend.pages.filter(function (p) { return p.id === stage.shown; })[0] || null
                    sourceComponent: !Backend.loaded ? loadingC
                        : stage.shown === "overview" ? overviewC
                        : stage.shown === "build" ? buildC
                        : stage.shown === "keybinds" ? keybindsC
                        : stage.shown === "rules" ? rulesC
                        : stage.shown === "packages" ? packagesC
                        : schemaC
                }
                Component { id: loadingC; Item { Column { anchors.centerIn: parent; spacing: 14; Spinner { anchors.horizontalCenter: parent.horizontalCenter; size: 28 } Txt { text: Backend.loadError || "Ayarlar yükleniyor…"; color: Theme.dim } } } }
                Component { id: schemaC; SchemaPage { page: pageLoader.pageObj; focusKey: root.focusKey; focusNonce: root.focusNonce } }
                Component { id: overviewC; OverviewPage { onGo: (p, k) => root.go(p, k); onOpenDiff: if (!Theme.plasma) diff.open = true } }
                Component { id: buildC; BuildPage { page: pageLoader.pageObj } }
                Component { id: keybindsC; KeybindsPage { page: pageLoader.pageObj } }
                Component { id: rulesC; RulesPage { page: pageLoader.pageObj } }
                Component { id: packagesC; PackagesPage { page: pageLoader.pageObj } }

                ActionBar {
                    anchors.bottom: parent.bottom
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: Math.min(parent.width - 48, 1040)
                    visible: !Theme.plasma && (stage.shown !== "build" || Backend.running === null)
                    onOpenBuild: root.go("build", "")
                    onOpenDiff: diff.open = true
                }
            }

            Toasts {
                anchors.top: parent.top; anchors.topMargin: 18
                anchors.right: parent.right; anchors.rightMargin: 18
                z: 60
            }

            DiffDrawer { id: diff; enabled: !Theme.plasma; opacity: Theme.plasma ? 0 : 1; onGoBuild: root.go("build", "") }
        }
    }
}

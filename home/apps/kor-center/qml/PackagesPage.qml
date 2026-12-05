// Paketler: nixpkgs'ten ara (sistemin kendi nixpkgs'i), sisteme ya da kullanıcıya ekle/çıkar.
// Değişiklik inşa ile gelir; nix search ilk aramada değerlendirme yapar (~30 sn), sonra önbellekten.
import QtQuick

Item {
    id: pp
    property var page: null
    property var results: []
    property bool searching: false
    property string lastQuery: ""
    property string err: ""
    property int reqId: 0
    readonly property var sysPkgs: Backend.value("packages.system") || []
    readonly property var homePkgs: Backend.value("packages.home") || []
    function search(q) {
        q = q.trim();
        if (q.length < 2) return;
        pp.searching = true; pp.err = ""; pp.lastQuery = q;
        var id = ++pp.reqId;
        Backend.call(["pkgsearch", q], function (r) {
            if (id !== pp.reqId) return;
            pp.searching = false;
            if (r.ok) pp.results = r.items; else { pp.results = []; pp.err = r.error || "arama başarısız"; }
        });
    }
    function addTo(key, attr) { var l = (Backend.value(key) || []).slice(); if (l.indexOf(attr) < 0) l.push(attr); Backend.set(key, l, true); }
    function removeFrom(key, attr) { Backend.set(key, (Backend.value(key) || []).filter(function (a) { return a !== attr; }), true); }

    component PkgList: Card {
        id: pl
        property string key: ""
        readonly property var items: Backend.value(pl.key) || []
        Flow {
            x: 18
            width: parent.width - 36
            spacing: 8
            bottomPadding: 16
            Txt { visible: pl.items.length === 0; text: "Boş — aşağıdan ara ve ekle."; color: Theme.dim; size: 12 }
            Repeater {
                model: pl.items
                Rectangle {
                    id: pc
                    required property string modelData
                    height: 34; radius: 17
                    width: pcRow.implicitWidth + 18
                    color: Theme.surface2
                    Row {
                        id: pcRow
                        anchors.centerIn: parent
                        spacing: 6
                        Icon { text: "package_2"; size: 15; color: Theme.accent; anchors.verticalCenter: parent.verticalCenter }
                        Txt { text: pc.modelData; font.family: Theme.mono; size: 12; anchors.verticalCenter: parent.verticalCenter }
                        IconBtn { size: 22; icon: "close"; tip: "Çıkar"; onClicked: pp.removeFrom(pl.key, pc.modelData) }
                    }
                }
            }
        }
    }

    Flickable {
        anchors.fill: parent
        contentHeight: col.implicitHeight + 120
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        Column {
            id: col
            x: 36
            width: pp.width - 72
            topPadding: 28
            spacing: 18

            PageHeader { page: pp.page }

            Row {
                width: parent.width
                spacing: 18
                PkgList { width: (parent.width - 18) / 2; key: "packages.system"; title: "Sistem paketleri"; icon: "dns"; subtitle: "environment.systemPackages — tüm kullanıcılar" }
                PkgList { width: (parent.width - 18) / 2; key: "packages.home"; title: "Kullanıcı paketleri"; icon: "person"; subtitle: "home.packages — yalnız zixar" }
            }

            Card {
                title: "nixpkgs'te ara"
                icon: "search"
                subtitle: "Sistemin kilitli nixpkgs'i; ilk arama birkaç saniye sürebilir"
                Column {
                    x: 18
                    width: parent.width - 36
                    spacing: 12
                    bottomPadding: 16
                    Row {
                        spacing: 8
                        width: parent.width
                        TextBox { id: q; width: parent.width - goBtn.width - 8; placeholder: "ör. btop, obs-studio, gimp…"; onCommitted: t => pp.search(t) }
                        Btn { id: goBtn; kind: "primary"; icon: "search"; text: "Ara"; busy: pp.searching; onClicked: pp.search(q.input.text) }
                    }
                    Txt { visible: pp.err !== ""; text: pp.err; color: Theme.error; size: 12 }
                    Txt { visible: !pp.searching && pp.lastQuery !== "" && pp.results.length === 0 && pp.err === ""; text: "“" + pp.lastQuery + "” için sonuç yok"; color: Theme.dim; size: 12 }
                    Column {
                        width: parent.width
                        spacing: 2
                        Repeater {
                            model: pp.results
                            Rectangle {
                                id: res
                                required property var modelData
                                readonly property bool inSys: pp.sysPkgs.indexOf(res.modelData.attr) >= 0
                                readonly property bool inHome: pp.homePkgs.indexOf(res.modelData.attr) >= 0
                                width: parent.width; height: 54; radius: 10
                                color: rh.hovered ? Theme.hover : "transparent"
                                HoverHandler { id: rh }
                                Column {
                                    x: 12
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: parent.width - 300
                                    Row {
                                        spacing: 8
                                        Txt { text: res.modelData.attr; strong: true; font.family: Theme.mono; size: 13 }
                                        Txt { text: res.modelData.version; size: 11; color: Theme.faint; anchors.verticalCenter: parent.verticalCenter }
                                    }
                                    Txt { text: res.modelData.description; size: 12; color: Theme.dim; elide: Text.ElideRight; width: parent.width }
                                }
                                Row {
                                    anchors.right: parent.right; anchors.rightMargin: 10
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 6
                                    Btn { small: true; kind: res.inSys ? "soft" : "ghost"; icon: res.inSys ? "check" : "add"; text: "Sistem"; enabled: !res.inHome
                                          onClicked: res.inSys ? pp.removeFrom("packages.system", res.modelData.attr) : pp.addTo("packages.system", res.modelData.attr) }
                                    Btn { small: true; kind: res.inHome ? "soft" : "ghost"; icon: res.inHome ? "check" : "add"; text: "Kullanıcı"; enabled: !res.inSys
                                          onClicked: res.inHome ? pp.removeFrom("packages.home", res.modelData.attr) : pp.addTo("packages.home", res.modelData.attr) }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

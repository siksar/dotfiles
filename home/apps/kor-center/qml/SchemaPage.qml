// Şemadan çizilen ayar sayfası: gruplar kart, alanlar FieldRow. focusKey: aramadan gelen
// alana kaydır ve parlat.
import QtQuick

Flickable {
    id: sp
    property var page: null
    property string focusKey: ""
    property int focusNonce: 0
    contentHeight: col.implicitHeight + 120
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    flickDeceleration: 2600
    maximumFlickVelocity: 4200

    readonly property int changedCount: {
        var n = 0;
        if (!sp.page) return 0;
        (sp.page.groups || []).forEach(function (g) { g.fields.forEach(function (f) { if (!Backend.isDefault(f.key)) n++; }); });
        return n;
    }

    function reveal(key) {
        for (var i = 0; i < rows.length; i++) {
            if (rows[i] && rows[i].key === key) {
                // Kartlar açılışta 16 px süzülür (Translate): mapToItem dönüşümü de sayar, hedef
                // kayardı. Yerleşim konumunu (y zinciri) topla.
                var y = 0;
                for (var it = rows[i]; it && it !== col; it = it.parent) y += it.y;
                scrollAnim.to = Math.max(0, Math.min(sp.contentHeight - sp.height, y - 140));
                scrollAnim.restart();
                rows[i].pulse();
                return;
            }
        }
    }
    property var rows: []
    // Sayfalar arası aramada Loader örneği korunur: focusNonce sayfa değişmeden önce gelir,
    // satırlar yeni sayfadan oluşunca (onPageChanged) yeniden denenir. doneNonce aynı
    // aramanın iki kez kaydırmasını önler.
    property int doneNonce: 0
    function tryReveal() {
        if (!sp.focusKey || sp.focusNonce === sp.doneNonce || !sp.page) return;
        if (Backend.pageOf(sp.focusKey) !== sp.page.id) return;
        sp.doneNonce = sp.focusNonce;
        col.forceLayout();
        sp.reveal(sp.focusKey);
    }
    onFocusNonceChanged: Qt.callLater(sp.tryReveal)
    // Örnek korunduğundan eski sayfanın kaydırması yeni sayfaya taşınır (kısa sayfada içerik
    // görünümün dışında kalır): sayfa değişince başa dön, sonra gerekirse alana kaydır.
    onPageChanged: {
        scrollAnim.stop();
        sp.contentY = 0;
        Qt.callLater(sp.tryReveal);
    }
    Component.onCompleted: Qt.callLater(sp.tryReveal)
    NumberAnimation { id: scrollAnim; target: sp; property: "contentY"; duration: Theme.slow; easing.type: Theme.easeMove }

    Column {
        id: col
        x: 36
        width: sp.width - 72
        topPadding: 28
        spacing: 18

        PageHeader {
            page: sp.page
            Btn {
                visible: sp.changedCount > 0
                kind: "ghost"; small: true; icon: "restart_alt"
                text: sp.changedCount + " değişikliği varsayılana döndür"
                onClicked: Backend.resetPage(sp.page.id)
            }
        }

        Repeater {
            model: sp.page ? (sp.page.groups || []) : []
            Card {
                id: grp
                required property var modelData
                required property int index
                stagger: grp.index
                title: grp.modelData.title
                Repeater {
                    model: grp.modelData.fields
                    FieldRow {
                        id: fr
                        required property var modelData
                        required property int index
                        key: modelData.key
                        width: grp.width - 12
                        Component.onCompleted: { var r = sp.rows; r.push(fr); sp.rows = r; }
                        // Yok edilen satır dizide kalmasın (sayfa değişimlerinde birikir).
                        Component.onDestruction: sp.rows = sp.rows.filter(function (x) { return x !== fr; })
                    }
                }
            }
        }
    }
}

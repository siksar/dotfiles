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
                var p = rows[i].mapToItem(col, 0, 0);
                scrollAnim.to = Math.max(0, Math.min(sp.contentHeight - sp.height, p.y - 140));
                scrollAnim.restart();
                rows[i].pulse();
                return;
            }
        }
    }
    property var rows: []
    onFocusNonceChanged: if (focusKey) Qt.callLater(function () { sp.reveal(sp.focusKey); })
    Component.onCompleted: if (focusKey) Qt.callLater(function () { sp.reveal(sp.focusKey); })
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
                        required property var modelData
                        required property int index
                        key: modelData.key
                        width: grp.width - 12
                        Component.onCompleted: { var r = sp.rows; r.push(this); sp.rows = r; }
                    }
                }
            }
        }
    }
}

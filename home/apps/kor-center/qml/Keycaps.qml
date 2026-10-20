// Tuş kombinasyonu: "SUPER + SHIFT + Q" → klavye tuşları.
import QtQuick

Row {
    id: kc
    property string combo: ""
    property bool dim: false
    spacing: 4
    function pretty(k) {
        var m = { SUPER: "Super", CTRL: "Ctrl", ALT: "Alt", SHIFT: "Shift", Return: "Enter", space: "Boşluk", grave: "`", Escape: "Esc",
                  left: "←", right: "→", up: "↑", down: "↓", Print: "PrtSc", comma: ",", period: ".", slash: "/", minus: "-", equal: "=",
                  "mouse:272": "Sol tık", "mouse:273": "Sağ tık", mouse_down: "Tekerlek ↓", mouse_up: "Tekerlek ↑", Tab: "Tab",
                  XF86AudioRaiseVolume: "Ses +", XF86AudioLowerVolume: "Ses −", XF86AudioMute: "Sessiz", XF86MonBrightnessUp: "Parlak +",
                  XF86MonBrightnessDown: "Parlak −", XF86AudioMicMute: "Mikrofon", XF86AudioPlay: "⏯", XF86AudioPause: "⏸", XF86AudioNext: "⏭", XF86AudioPrev: "⏮" };
        return m[k] !== undefined ? m[k] : k;
    }
    Repeater {
        model: kc.combo ? kc.combo.split(" + ") : []
        Rectangle {
            required property string modelData
            height: 24
            width: Math.max(24, cap.implicitWidth + 14)
            radius: 6
            color: kc.dim ? Theme.alpha(Theme.ink, 0.04) : Theme.surface3
            border.width: 1
            border.color: Theme.alpha(Theme.ink, kc.dim ? 0.05 : 0.1)
            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 2; radius: 6; color: Theme.alpha("#000000", 0.25) }
            Txt { id: cap; anchors.centerIn: parent; text: kc.pretty(parent.modelData); size: 11; strong: true; color: kc.dim ? Theme.faint : Theme.ink }
        }
    }
}

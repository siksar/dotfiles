// Dahili panelin desteklediği modlar (hyprctl monitors all → korctl monitors).
import QtQuick

Dropdown {
    id: mm
    property var modes: []
    options: {
        var o = mm.modes.map(function (m) {
            var p = m.split("@");
            return { value: m, label: p[0].replace("x", " × ") + (p[1] ? " · " + p[1] + " Hz" : "") };
        });
        if (mm.current && mm.modes.indexOf(mm.current) < 0) o.unshift({ value: mm.current, label: mm.current });
        return o;
    }
    Component.onCompleted: Backend.call(["monitors"], function (r) {
        if (!r.ok) return;
        var e = r.monitors.filter(function (x) { return x.name === "eDP-1"; })[0] || r.monitors[0];
        if (e) mm.modes = e.modes;
    })
}

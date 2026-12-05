pragma Singleton
// Omarchy qs.Commons.Util yerine: eklentinin kullandığı tek yardımcı alpha().
import QtQuick
import Quickshell
Singleton {
    function alpha(c, a) { var q = Qt.color(c); return Qt.rgba(q.r, q.g, q.b, a); }
}

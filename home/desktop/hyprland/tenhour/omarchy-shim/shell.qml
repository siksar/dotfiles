// omarchy-dynamic-island'ı omarchy-shell olmadan koşturan kök (tenhour.nix). Eklenti
// kendi PanelWindow'unu çizer; shell=null → ayar yazmaz, Omarchy servislerine dokunmaz.
import Quickshell
import "plugin"
ShellRoot {
    Island { manifest: ({ id: "omarchy-dynamic-island" }) }
}

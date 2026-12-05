"""hypr-theme-sync — rice/Kor paletini ve duvar kağıdını UWSM Hyprland oturumuna uygular.

Palet ve resim her zaman --fallback'ten gelir (Stylix base16 ya da rice paleti/resmi,
theme-sync.nix); Material rolleri --roles'tan. HM'in yerinde bıraktığı include/import
hedeflerini ~/.cache/hypr-theme'e yazar:

  gtk.css        GTK 3/4 (Stylix'in gtk şablonu, canlı renklerle)
  mako           mako include'u (renkler + aciliyet bölümleri)
  roles.json     Material rolleri (Kor Merkezi Theme.qml'i okur)

--render-only: yalnız dosyalar (HM etkinleştirmesi); yoksa değişen parçalar canlı
yenilenir: awww geçişi, makoctl reload, kitty SIGUSR1, ghostty SIGUSR2, GTK tema çevirmesi.
"""

import argparse
import hashlib
import json
import os
import re
import subprocess
import sys
import time

HOME = os.path.expanduser("~")
CACHE = os.environ.get("XDG_CACHE_HOME", os.path.join(HOME, ".cache"))
OUT = os.path.join(CACHE, "hypr-theme")
RUNTIME = os.environ.get("XDG_RUNTIME_DIR", "/tmp")
STATE = os.path.join(RUNTIME, "hypr-theme.json")


def load(path):
    try:
        with open(path) as f:
            return json.load(f)
    except (OSError, ValueError):
        return None


def write(path, text):
    tmp = path + ".tmp"
    with open(tmp, "w") as f:
        f.write(text)
    os.replace(tmp, path)


def rgb(h):
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def light(pal):
    r, g, b = rgb(pal["base00"])
    return (0.2126 * r + 0.7152 * g + 0.0722 * b) / 255 > 0.5


def render(pal, gtk_template, roles):
    os.makedirs(OUT, exist_ok=True)
    b = pal

    # Material rolleri olduğu gibi kopyalanır (Kor Merkezi Theme.qml'i okur).
    try:
        with open(roles) as f:
            write(os.path.join(OUT, "roles.json"), f.read())
    except OSError:
        pass

    with open(gtk_template) as f:
        tpl = f.read()

    def mustache(m):
        slot, kind = m.group(1), m.group(2)
        if kind == "hex":
            return pal[slot]
        return str(rgb(pal[slot])["rgb".index(kind[-1])])
    write(os.path.join(OUT, "gtk.css"),
          re.sub(r"\{\{(base0[0-9A-F])-(hex|dec-r|dec-g|dec-b)\}\}", mustache, tpl))

    write(os.path.join(OUT, "mako"), f"""\
background-color=#{b['base01']}C7
border-color=#{b['base03']}8C
text-color=#{b['base05']}
progress-color=over #{b['base0D']}66

[urgency=low]
background-color=#{b['base00']}D9
border-color=#{b['base02']}8C
text-color=#{b['base04']}

[urgency=critical]
background-color=#{b['base00']}EB
border-color=#{b['base08']}
text-color=#{b['base05']}

[category=osd]
progress-color=over #{b['base0D']}59
""")


def run(*cmd):
    try:
        subprocess.run(cmd, check=False, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    except FileNotFoundError:
        pass  # araç kurulu değil (ör. tmux): yenilenecek bir şey de yok


def set_walls(walls, first):
    # awww-daemon soketi hazır olana dek bekle (oturum açılışında yarış).
    for _ in range(50):
        if subprocess.run(["awww", "query"], capture_output=True).returncode == 0:
            break
        time.sleep(0.1)
    # Yavaş, yumuşak geçiş; oturum açılışında anında.
    tr = ["--transition-type", "none"] if first else [
        "--transition-type", "fade", "--transition-duration", "1.6",
        "--transition-fps", "120", "--transition-bezier", ".4,0,.2,1"]
    for output, path in walls.items():
        run("awww", "img", *([] if output == "*" else ["-o", output]),
            "--resize", "crop", *tr, path)


def gtk_retheme(is_light):
    # GTK kullanıcı CSS'ini yalnız tema değişince yeniden okur: ad çevirerek tetikle.
    schema = "org.gnome.desktop.interface"
    cur = subprocess.run(["gsettings", "get", schema, "gtk-theme"],
                         capture_output=True, text=True).stdout.strip().strip("'")
    run("gsettings", "set", schema, "color-scheme",
        "prefer-light" if is_light else "prefer-dark")
    if cur:
        run("gsettings", "set", schema, "gtk-theme", "Adwaita" if cur != "Adwaita" else "HighContrast")
        time.sleep(0.15)
        run("gsettings", "set", schema, "gtk-theme", cur)


def digest(obj):
    return hashlib.sha1(json.dumps(obj, sort_keys=True).encode()).hexdigest()


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--fallback", required=True, help="base16 palet + resim (JSON)")
    ap.add_argument("--gtk-template", required=True)
    ap.add_argument("--roles", required=True, help="Material rolleri (JSON)")
    ap.add_argument("--render-only", action="store_true")
    a = ap.parse_args()

    with open(a.fallback) as f:
        fallback = json.load(f)
    pal = {k: v.lower().lstrip("#") for k, v in fallback["colors"].items()}
    walls = {"*": fallback["wallpaper"]}
    render(pal, a.gtk_template, a.roles)
    if a.render_only:
        return

    prev = load(STATE) or {}
    first = not prev
    now = {"palette": digest(pal), "walls": digest(walls)}

    if first or prev.get("walls") != now["walls"]:
        set_walls(walls, first)
    if not first and prev.get("palette") != now["palette"]:
        run("makoctl", "reload")
        # kitty SIGUSR1'de config'i (current-theme.conf dahil) yeniden okur.
        run("pkill", "-USR1", "-x", "kitty")
        # Nix sarmalayıcısı exec eder: süreç adı .ghostty-wrapped.
        run("pkill", "-USR2", "-f", r"/\.ghostty-wrapped( |$)")
        gtk_retheme(light(pal))
    write(STATE, json.dumps(now))


if __name__ == "__main__":
    sys.exit(main())

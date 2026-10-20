"""hypr-theme-sync — Ryoku'nun duvar kağıdı + paletini UWSM Hyprland oturumuna taşır.

Kaynak Ryoku: duvar kağıdı ~/.cache/ryogami/outputs.json (ryogami), palet
~/.cache/ryoku/colors.json (ryoku-shell, Material You rolleri). İkisi de Ryoku
oturumunda değişir; bu betik Material rollerini base16'ya eşleyip HM'in yerinde
bıraktığı include/import hedeflerini ~/.cache/hypr-theme'e yazar:

  colors.css     waybar + hypr-launcher (@define-color base00…base0F)
  gtk.css        GTK 3/4 (Stylix'in gtk şablonu, canlı renklerle)
  mako           mako include'u (renkler + aciliyet bölümleri)
  hyprlock.conf  hyprlock source'u ($rk_* değişkenleri + duvar kağıdı)
  ryoku-colors.json  Kairos adasının Scheme.qml'i (Ryoku'nunkinin kopyası ya da Kor)

Duvar kağıdı UWSM'de de seçilebilir (Super+W → ryogami, ryoku-bridge.nix); orada
paleti üretecek ryoku-shell yok. outputs.json colors.json'dan yeniyse palet Ryoku'nun
kendi üreticisiyle (`ryoku-shell matugen-preview`, daemon'suz) çıkarılıp colors.json'a
yazılır, terminal şablonları (kitty/ghostty/tmux/fish) Ryoku'nun matugen şablonlarından
aynı ayarlarla basılır — ikisi de Ryoku'nun kendi çıktısıyla bayt bayt aynı.

Ryoku hiç çalışmadıysa (dosya yok) Stylix paleti ve resmi geçer (--fallback).
--fixed (Kor, kor.nix): Ryoku izlenmez; palet ve resim her zaman --fallback'ten,
Kairos adasının rolleri --roles'tan (ryoku-colors.json). Ryoku'nun ortak dosyalarına
(colors.json, terminal şablonları) yazılmaz.
--render-only: yalnız dosyalar (HM etkinleştirmesi); yoksa değişen parçalar canlı
yenilenir: awww geçişi, waybar SIGUSR2, makoctl reload, başlatıcı SIGUSR1,
kitty SIGUSR1, ghostty SIGUSR2, GTK tema çevirmesi.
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

COLORS = os.path.join(CACHE, "ryoku", "colors.json")
TONES = os.path.join(CACHE, "ryoku", "tones.json")
OUTPUTS = os.path.join(CACHE, "ryogami", "outputs.json")
RYOKU_CFG = os.path.join(os.environ.get("XDG_CONFIG_HOME", os.path.join(HOME, ".config")), "ryoku")
MATUGEN_TEMPLATES = os.path.join(HOME, ".config", "matugen", "templates")

# Material rolü → base16 yuvası. Rol yoksa Stylix'in o yuvası kalır.
# 00-07 zemin→ön plan merdiveni; 08-0F vurgular (bar: 0D vurgu, 0B iyi,
# 0A uyarı, 08 kritik — bar.nix'teki anlamlarıyla).
ROLES = {
    "base00": "surface",
    "base01": "surfaceContainerLow",
    "base02": "surfaceContainerHigh",
    "base03": "outlineVariant",
    "base04": "outline",
    "base05": "onSurface",
    "base06": "onSurfaceVariant",
    "base07": "inverseSurface",
    "base08": "error",
    "base09": "onTertiaryContainer",
    "base0A": "tertiary",
    "base0B": "secondary",
    "base0C": "onSecondaryContainer",
    "base0D": "primary",
    "base0E": "onPrimaryContainer",
    "base0F": "primaryContainer",
}
HEX = re.compile(r"^#?([0-9a-fA-F]{6})")


def load(path):
    try:
        with open(path) as f:
            return json.load(f)
    except (OSError, ValueError):
        return None


def palette(fallback):
    c = load(COLORS) or {}
    pal = {}
    for slot, role in ROLES.items():
        m = HEX.match(str(c.get(role, "")))
        pal[slot] = (m.group(1) if m else fallback[slot]).lower()
    return pal


def frame(video):
    """Video duvar kağıdından ilk kare (hyprlock ve awww durağan resim ister)."""
    out = os.path.join(OUT, "video-frame.png")
    key = os.path.join(OUT, "video-frame.src")
    try:
        with open(key) as f:
            if f.read() == video and os.path.exists(out):
                return out
    except OSError:
        pass
    r = subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", video,
                        "-frames:v", "1", out], check=False)
    if r.returncode != 0:
        return None
    write(key, video)
    return out


def wallpapers(fallback):
    """{çıkış: resim}; "*" tüm çıkışlar. ryogami çıkış başına da yazabiliyor."""
    walls = {}
    for output, w in (load(OUTPUTS) or {}).items():
        path = w.get("path") if isinstance(w, dict) else None
        if not path or not os.path.exists(path):
            continue
        if w.get("type", "static") != "static":
            path = frame(path)
        if path:
            walls[output] = path
    return walls or {"*": fallback}


def mtime(path):
    try:
        return os.stat(path).st_mtime_ns
    except OSError:
        return 0


def follows_wallpaper():
    """Ryoku'nun matugenFollows'u: Match wallpaper açık ve sabit adlı tema yok."""
    if (load(os.path.join(RYOKU_CFG, "theme.json")) or {}).get("followWallpaper") is False:
        return False
    theme = (load(os.path.join(RYOKU_CFG, "shell.json")) or {}).get("theme") or {}
    return theme.get("theme", "") in ("", "Default", "Wallpaper")


def knobs():
    """~/.config/ryoku/matugen.json, eksikler Ryoku'nun varsayılanı (defaultMatugenKnobs)."""
    k = {"contrast": 0.0, "lightnessDark": 0.0, "lightnessLight": 0.0, "prefer": "saturation",
         "schemeType": "scheme-tonal-spot", "sourceColorIndex": 0, "themeRyokuApps": True,
         "templates": {}}
    for key, v in (load(os.path.join(RYOKU_CFG, "matugen.json")) or {}).items():
        if key in k and v not in (None, ""):
            k[key] = v
    return k


def terminal_templates(still, mode, k, fish_colors):
    """Ryoku'nun apps.toml'undan yalnız terminal üçlüsü; GTK/uygulama hedefleri HM'in."""
    if not k["themeRyokuApps"] or (load(os.path.join(RYOKU_CFG, "theme.json")) or {}).get("themeApps") is False:
        return
    targets = {
        # Ryoku'nun kendi kitty.conf'u current-theme.conf'u include ediyor (aynı dosya).
        "kitty": ("kitty-colors.conf", os.path.join(HOME, ".config", "kitty", "current-theme.conf")),
        "ghostty": ("ghostty.conf", os.path.join(HOME, ".config", "ghostty", "ryoku-colors")),
        "tmux": ("tmux.conf", os.path.join(HOME, ".config", "tmux", "ryoku-colors.conf")),
        "fish": ("colors.fish", fish_colors),
    }
    cfg = "[config]\n" + "".join(
        f'[templates.{name}]\ninput_path = "{os.path.join(MATUGEN_TEMPLATES, src)}"\n'
        f'output_path = "{dst}"\n'
        for name, (src, dst) in targets.items()
        if k["templates"].get(name, True) and os.path.exists(os.path.join(MATUGEN_TEMPLATES, src)))
    path = os.path.join(OUT, "matugen.toml")
    write(path, cfg)
    f = lambda v: f"{max(-1.0, min(1.0, float(v))):.2f}"  # noqa: E731
    r = subprocess.run(["matugen", "image", still, "-c", path, "-t", k["schemeType"], "-m", mode,
                        "--contrast", f(k["contrast"]),
                        "--lightness-dark", f"{float(k['lightnessDark']):.2f}",
                        "--lightness-light", f"{float(k['lightnessLight']):.2f}",
                        "--source-color-index", str(int(k["sourceColorIndex"])),
                        "--prefer", k["prefer"]], capture_output=True, text=True)
    if r.returncode:
        print(f"matugen: {r.stderr.strip()}", file=sys.stderr)


def regen_palette(fish_colors):
    """UWSM'de seçilen duvar kağıdının paleti: Ryoku oturumunda bunu ryoku-shell yapar.

    outputs.json colors.json'dan yeni değilse palet zaten bu duvar kağıdına ait (ya da
    Ryoku sabit tema seçtirmiş): dokunma. Yazılan colors.json path birimini yeniden
    tetikler; o turda süre koşulu düşer.
    """
    outs = load(OUTPUTS) or {}
    w = outs.get("*") or next(iter(outs.values()), None)
    src = w.get("path") if isinstance(w, dict) else None
    if not src or not os.path.exists(src) or mtime(OUTPUTS) <= mtime(COLORS) or not follows_wallpaper():
        return
    r = subprocess.run(["ryoku-shell", "matugen-preview", src], capture_output=True, text=True)
    if r.returncode:
        print(f"ryoku-shell matugen-preview: {r.stderr.strip()}", file=sys.stderr)
        return
    preview = json.loads(r.stdout)
    os.makedirs(os.path.dirname(COLORS), exist_ok=True)
    write(COLORS, json.dumps(preview["colors"], indent=2, sort_keys=True) + "\n")
    if preview.get("tones"):
        write(TONES, json.dumps(preview["tones"], indent=2, sort_keys=True) + "\n")
    still = src if w.get("type", "static") == "static" else frame(src)
    if still:
        r, g, b = rgb(HEX.match(preview["colors"]["surface"]).group(1))
        mode = "light" if (0.2126 * r + 0.7152 * g + 0.0722 * b) / 255 > 0.5 else "dark"
        terminal_templates(still, mode, knobs(), fish_colors)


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


def render(pal, walls, gtk_template, roles):
    os.makedirs(OUT, exist_ok=True)
    b = pal

    # Ada Ryoku'nun ortak colors.json'unu değil bunu okur (kairos.nix yaması).
    src = roles or COLORS
    try:
        with open(src) as f:
            write(os.path.join(OUT, "ryoku-colors.json"), f.read())
    except OSError:
        pass

    write(os.path.join(OUT, "colors.css"), "".join(
        f"@define-color {k} #{v};\n" for k, v in sorted(pal.items())))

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

    wall = walls.get("*") or next(iter(walls.values()))
    write(os.path.join(OUT, "hyprlock.conf"), f"""\
$rk_wall = {wall}
$rk_bg = rgb({b['base00']})
$rk_fg = rgb({b['base05']})
$rk_fg_dim = rgba({b['base05']}cc)
$rk_outer = rgb({b['base03']})
$rk_fail = rgb({b['base08']})
$rk_check = rgb({b['base0A']})
$rk_accent = rgb({b['base0D']})
$rk_surface = rgb({b['base02']})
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
    ap.add_argument("--fallback", required=True, help="Stylix base16 + resim (JSON)")
    ap.add_argument("--gtk-template", required=True)
    ap.add_argument("--fish-colors", required=True, help="Ryoku katmanındaki fish renk dosyası")
    ap.add_argument("--render-only", action="store_true")
    ap.add_argument("--fixed", action="store_true", help="sabit tema (Kor): Ryoku'yu izleme")
    ap.add_argument("--roles", help="--fixed: adanın Material rolleri (JSON)")
    a = ap.parse_args()

    with open(a.fallback) as f:
        fallback = json.load(f)
    if not a.render_only and not a.fixed:
        os.makedirs(OUT, exist_ok=True)
        regen_palette(a.fish_colors)
    if a.fixed:
        pal = {k: v.lower().lstrip("#") for k, v in fallback["colors"].items()}
        walls = {"*": fallback["wallpaper"]}
    else:
        pal = palette(fallback["colors"])
        walls = wallpapers(fallback["wallpaper"])
    render(pal, walls, a.gtk_template, a.roles if a.fixed else None)
    if a.render_only:
        return

    prev = load(STATE) or {}
    first = not prev
    now = {"palette": digest(pal), "walls": digest(walls)}

    if first or prev.get("walls") != now["walls"]:
        set_walls(walls, first)
    if not first and prev.get("palette") != now["palette"]:
        run("systemctl", "--user", "kill", "-s", "USR2", "waybar.service")
        run("systemctl", "--user", "kill", "-s", "USR1", "hypr-launcher.service")
        run("makoctl", "reload")
        # kitty SIGUSR1'de config'i (current-theme.conf dahil) yeniden okur.
        run("pkill", "-USR1", "-x", "kitty")
        # ghostty paleti ~/.config/ghostty/ryoku-colors'tan (Ryoku'nun matugen çıktısı).
        # Nix sarmalayıcısı exec eder: süreç adı .ghostty-wrapped.
        run("pkill", "-USR2", "-f", r"/\.ghostty-wrapped( |$)")
        run("tmux", "source-file", "-q", os.path.join(HOME, ".config", "tmux", "ryoku-colors.conf"))
        gtk_retheme(light(pal))
    write(STATE, json.dumps(now))


if __name__ == "__main__":
    sys.exit(main())

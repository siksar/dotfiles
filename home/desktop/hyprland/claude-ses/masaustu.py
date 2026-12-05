# masaustu — Claude'un bilgisayarı kullanması için MCP sunucusu (25 Eki 2026).
# claude-ses oturumuna --mcp-config ile bağlanır; stdio üzerinden JSON-RPC (MCP).
#
# Gezinme önce adresle: aç (Zen'de sekme), youtube_ara / youtube_oynat (yt-dlp
# araması, ~1,8 s). Sayfa içi iş (buton, form, oynatıcı) ekran + tıkla/yaz/tuş ile:
# Claude ekran görüntüsüne bakar, koordinatı o resmin pikseliyle verir; sunucu
# gerçek ekrana çevirir (son görüntünün ölçeği ve konumu saklanır).
#
# Neden tarayıcının hata ayıklama portu değil: Zen günlük tarayıcı, oturumları
# açık; port açmak aynı makinedeki her sürece o oturumları verirdi (claude-voice'un
# 9333 dersi, 06-ag-guvenlik.md). Görüntü + sanal girdi yalnız bu sürecin elinde.
#
# İmleç: hl.dsp.cursor.move (mutlak, Hyprland) + wlrctl (wlr sanal işaretçi: tık,
# tekerlek). Klavye: wtype (sanal klavye).
import base64
import json
import os
import subprocess
import sys
import time

BROWSER = os.environ.get("MASAUSTU_BROWSER", "zen-beta")
BROWSER_CLASS = os.environ.get("MASAUSTU_BROWSER_CLASS", "^(zen.*)$")
SHOT_SCALE = 0.5          # 2560×1600 → 1280×800: okunur, az token

# Son ekran görüntüsünün eşlemesi: resim pikseli → ekran pikseli.
# Ekran görüntüsü alınana dek None: koordinat eşlemesi için önce görüntü şart.
last = None


def run(*cmd, timeout=20, check=False):
    r = subprocess.run(cmd, capture_output=True, timeout=timeout)
    if check and r.returncode != 0:
        raise RuntimeError((r.stderr or r.stdout).decode(errors="replace").strip()[:300] or f"{cmd[0]} başarısız")
    return r.stdout


def hypr_json(what):
    return json.loads(run("hyprctl", "-j", what) or b"null")


def dispatch(lua):
    out = run("hyprctl", "dispatch", lua).decode(errors="replace").strip()
    # Hyprland bulunamayan pencere için "warning: ... window not found" yazıp başarılı döner.
    if out.startswith(("error", "warning")):
        raise RuntimeError(out[:300])
    return out


def focus_browser():
    try:
        dispatch(f'hl.dsp.focus({{ window = "class:{BROWSER_CLASS}" }})')
    except RuntimeError:
        pass


# ---- araçlar ----------------------------------------------------------------

def t_ac(a):
    global last
    last = None
    url = a["url"].strip()
    if not url.startswith(("http://", "https://", "file://", "about:")):
        url = "https://" + url
    # Zen açıksa yeni sekme olarak düşer; değilse açılır. uwsm-app: kendi scope'u.
    subprocess.Popen(["uwsm-app", "--", BROWSER, "--new-tab" if not a.get("yeni_pencere") else "--new-window", url],
                     stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
    time.sleep(0.6)
    focus_browser()
    return f"Açıldı: {url}"


def yt_search(q, n):
    out = run("yt-dlp", f"ytsearch{n}:{q}", "--flat-playlist", "--no-warnings", "--print",
              "%(id)s\t%(title)s\t%(channel)s\t%(duration_string)s\t%(view_count)s", timeout=40, check=True)
    rows = []
    for ln in out.decode(errors="replace").splitlines():
        p = ln.split("\t")
        if len(p) >= 4:
            rows.append({"id": p[0], "baslik": p[1], "kanal": p[2], "sure": p[3],
                         "izlenme": p[4] if len(p) > 4 and p[4] != "NA" else None,
                         "url": f"https://www.youtube.com/watch?v={p[0]}"})
    return rows


def t_youtube_ara(a):
    rows = yt_search(a["sorgu"], max(1, min(int(a.get("adet", 5)), 15)))
    return json.dumps(rows, ensure_ascii=False, indent=1) if rows else "Sonuç yok."


def t_youtube_oynat(a):
    vid = a.get("video_id")
    title = ""
    if not vid:
        rows = yt_search(a["sorgu"], 1)
        if not rows:
            return "Sonuç yok."
        vid, title = rows[0]["id"], f'{rows[0]["baslik"]} — {rows[0]["kanal"]}'
    url = f"https://www.youtube.com/watch?v={vid}"
    t_ac({"url": url})
    return f"Oynatılıyor: {title or url} ({url})"


def t_ekran(a):
    """JPEG (yarım ölçek). bolge: ekran | pencere | x,y,g,y (ekran pikseli)."""
    global last
    bolge = a.get("bolge", "ekran")
    scale = SHOT_SCALE
    if bolge == "pencere":
        w = hypr_json("activewindow") or {}
        (x, y), (wd, ht) = w.get("at", [0, 0]), w.get("size", [0, 0])
        if not wd:
            return t_ekran({"bolge": "ekran"})
        # Küçük pencere daha keskin gelsin.
        scale = 1.0 if wd * ht <= 1400 * 900 else SHOT_SCALE
        geo = f"{x},{y} {wd}x{ht}"
    elif bolge != "ekran":
        x, y, wd, ht = (int(float(v)) for v in bolge.replace(" ", ",").split(",")[:4])
        scale = 1.0
        geo = f"{x},{y} {wd}x{ht}"
    else:
        m = next((m for m in hypr_json("monitors") if m.get("focused")), None) or hypr_json("monitors")[0]
        x, y = m["x"], m["y"]
        # grim -g mantıksal koordinat ister; width/height fiziksel piksel.
        sc = m.get("scale") or 1
        geo = f"{x},{y} {round(m['width'] / sc)}x{round(m['height'] / sc)}"
    # JPEG: PNG'nin ~1/6'sı (1,4 MB → ~200 KB), metin hâlâ okunur.
    img = run("grim", "-g", geo, "-s", str(scale), "-t", "jpeg", "-q", "82", "-", timeout=10, check=True)
    last = {"x": x, "y": y, "scale": scale}
    win = hypr_json("activewindow") or {}
    note = (f"Koordinatlar bu resmin pikselleri (ölçek {scale}); tikla/kaydir bunları ekrana çevirir. "
            f"Odaktaki pencere: {win.get('class', '?')} — {win.get('title', '')[:120]}")
    return [{"type": "image", "data": base64.b64encode(img).decode(), "mimeType": "image/jpeg"},
            {"type": "text", "text": note}]


def to_screen(px, py):
    if last is None:
        raise RuntimeError("Önce ekran aracıyla görüntü al")
    s = last["scale"] or 1
    return round(last["x"] + px / s), round(last["y"] + py / s)


def t_tikla(a):
    x, y = to_screen(float(a["x"]), float(a["y"]))
    dispatch(f"hl.dsp.cursor.move({{ x = {x}, y = {y} }})")
    time.sleep(0.05)
    btn = a.get("dugme", "left")
    for _ in range(2 if a.get("cift") else 1):
        run("wlrctl", "pointer", "click", btn, check=True)
        time.sleep(0.06)
    return f"Tıklandı ({btn}) ekran {x},{y}"


def t_imlec(a):
    x, y = to_screen(float(a["x"]), float(a["y"]))
    dispatch(f"hl.dsp.cursor.move({{ x = {x}, y = {y} }})")
    return f"İmleç ekran {x},{y}"


def t_yaz(a):
    run("wtype", "-d", "4", "--", a["metin"], timeout=60, check=True)
    if a.get("enter"):
        run("wtype", "-k", "Return", check=True)
    return "Yazıldı."


MODS = {"ctrl": "ctrl", "control": "ctrl", "shift": "shift", "alt": "alt", "super": "logo", "win": "logo", "meta": "logo"}
KEYS = {"enter": "Return", "esc": "Escape", "tab": "Tab", "space": "space", "backspace": "BackSpace",
        "delete": "Delete", "up": "Up", "down": "Down", "left": "Left", "right": "Right",
        "pageup": "Prior", "pagedown": "Next", "home": "Home", "end": "End"}


def t_tus(a):
    for combo in a["tuslar"].split():
        parts = combo.split("+")
        mods = [MODS[p.lower()] for p in parts[:-1] if p.lower() in MODS]
        key = parts[-1]
        key = KEYS.get(key.lower(), key)
        cmd = ["wtype"]
        for m in mods:
            cmd += ["-M", m]
        cmd += ["-k", key]
        for m in reversed(mods):
            cmd += ["-m", m]
        run(*cmd, check=True)
        time.sleep(0.05)
    return f"Basıldı: {a['tuslar']}"


def t_kaydir(a):
    n = int(a.get("miktar", 5))
    if "x" in a and "y" in a:
        t_imlec(a)
    # wlrctl: pozitif dy aşağı. Bir "çentik" ≈ 10 birim.
    run("wlrctl", "pointer", "scroll", str(n * 10), "0", check=True)
    return f"Kaydırıldı: {n}"


def t_pencereler(a):
    rows = [{"adres": c["address"], "sinif": c["class"], "baslik": c["title"][:120],
             "alan": c["workspace"]["name"], "odakta": c.get("focusHistoryID") == 0}
            for c in hypr_json("clients") if c.get("mapped")]
    return json.dumps(rows, ensure_ascii=False, indent=1)


def t_odakla(a):
    global last
    hedef = a["pencere"]
    sel = hedef if ":" in hedef else f"class:(?i).*{hedef}.*"
    dispatch(f'hl.dsp.focus({{ window = "{sel}" }})')
    last = None
    return f"Odak: {hedef}"


TOOLS = {
    "ac": (t_ac, "Bir adresi Zen tarayıcıda yeni sekmede açar ve tarayıcıyı öne getirir. Ürün, haber, harita, arama sonuçları: önce WebSearch ile doğru adresi bul, sonra bununla aç. Arama sayfası için doğrudan adres de kurabilirsin (ör. https://www.amazon.com.tr/s?k=...).",
           {"url": {"type": "string"}, "yeni_pencere": {"type": "boolean"}}, ["url"]),
    "youtube_ara": (t_youtube_ara, "YouTube'da arar; id, başlık, kanal, süre döner. Kullanıcı seçim yapacaksa ya da doğru videodan emin değilsen kullan.",
                    {"sorgu": {"type": "string"}, "adet": {"type": "integer", "default": 5}}, ["sorgu"]),
    "youtube_oynat": (t_youtube_oynat, "YouTube videosunu Zen'de açıp oynatır: sorgu verilirse ilk sonucu, video_id verilirse onu.",
                      {"sorgu": {"type": "string"}, "video_id": {"type": "string"}}, []),
    "ekran": (t_ekran, "Ekran görüntüsü alır. bolge: 'ekran' (odaktaki monitör, varsayılan), 'pencere' (odaktaki pencere) ya da 'x,y,g,y'. tikla/kaydir koordinatları SON görüntünün pikselleridir.",
              {"bolge": {"type": "string", "default": "ekran"}}, []),
    "tikla": (t_tikla, "Son ekran görüntüsündeki (x,y) noktasına tıklar. Önce ekran ile bak.",
              {"x": {"type": "number"}, "y": {"type": "number"}, "dugme": {"type": "string", "enum": ["left", "right", "middle"]},
               "cift": {"type": "boolean"}}, ["x", "y"]),
    "imlec": (t_imlec, "İmleci son ekran görüntüsündeki (x,y) noktasına taşır (üzerine gelme menüleri için).",
              {"x": {"type": "number"}, "y": {"type": "number"}}, ["x", "y"]),
    "yaz": (t_yaz, "Odaktaki alana metin yazar (Türkçe karakterler dahil). enter: sonunda Enter'a bas.",
            {"metin": {"type": "string"}, "enter": {"type": "boolean"}}, ["metin"]),
    "tus": (t_tus, "Tuş ya da kısayol basar; boşlukla birden çok: 'ctrl+l', 'ctrl+t', 'Enter', 'space', 'f', 'ctrl+shift+t Tab'. YouTube: k oynat/duraklat, f tam ekran, shift+n sonraki.",
            {"tuslar": {"type": "string"}}, ["tuslar"]),
    "kaydir": (t_kaydir, "Sayfayı kaydırır: miktar pozitif aşağı, negatif yukarı (çentik). x,y verilirse önce imleci oraya götürür.",
               {"miktar": {"type": "integer"}, "x": {"type": "number"}, "y": {"type": "number"}}, ["miktar"]),
    "pencereler": (t_pencereler, "Açık pencereleri listeler (adres, sınıf, başlık, alan).", {}, []),
    "odakla": (t_odakla, "Bir pencereyi öne getirir: sınıf parçası ('zen', 'kitty') ya da 'address:0x…'.",
               {"pencere": {"type": "string"}}, ["pencere"]),
}


# ---- MCP (JSON-RPC 2.0, satır başına ileti) ------------------------------------

def reply(mid, result=None, error=None):
    msg = {"jsonrpc": "2.0", "id": mid}
    if error:
        msg["error"] = {"code": -32000, "message": error}
    else:
        msg["result"] = result
    sys.stdout.write(json.dumps(msg, ensure_ascii=False) + "\n")
    sys.stdout.flush()


def handle(msg):
    method, mid, params = msg.get("method"), msg.get("id"), msg.get("params") or {}
    if mid is None:
        return                                   # bildirim (initialized vb.)
    if method == "initialize":
        reply(mid, {"protocolVersion": params.get("protocolVersion", "2025-06-18"),
                    "capabilities": {"tools": {}},
                    "serverInfo": {"name": "masaustu", "version": "1"},
                    "instructions": "Bilgisayarı kullanma araçları: tarayıcıda aç, YouTube, ekran görüntüsü, tıkla, yaz, tuş."})
    elif method == "ping":
        reply(mid, {})
    elif method == "tools/list":
        reply(mid, {"tools": [{"name": n, "description": d,
                               "inputSchema": {"type": "object", "properties": props, "required": req}}
                              for n, (_, d, props, req) in TOOLS.items()]})
    elif method == "tools/call":
        name = params.get("name")
        if name not in TOOLS:
            reply(mid, error=f"bilinmeyen araç: {name}")
            return
        try:
            out = TOOLS[name][0](params.get("arguments") or {})
            content = out if isinstance(out, list) else [{"type": "text", "text": str(out)}]
            reply(mid, {"content": content})
        except Exception as e:  # noqa: BLE001 — araç hatası modele metin olarak dönsün
            reply(mid, {"content": [{"type": "text", "text": f"Hata: {e}"}], "isError": True})
    else:
        reply(mid, error=f"desteklenmiyor: {method}")


def main():
    for line in sys.stdin:
        line = line.strip()
        if not line:
            continue
        try:
            handle(json.loads(line))
        except ValueError:
            continue


if __name__ == "__main__":
    main()

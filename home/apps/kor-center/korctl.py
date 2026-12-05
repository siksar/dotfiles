#!/usr/bin/env python3
"""korctl — Kor Merkezi'nin arka ucu (18 Eki 2026).

GUI (Kor Merkezi, QML) her şeyi bu komutla yapar; elle de kullanılır. Çıktı JSON'dur
(ops günlükleri hariç). Tek kaynak: lib/kor/schema.json (alanlar) + lib/kor/settings.json
(yalnız varsayılandan farklı değerler). Nix bu ikisini lib/kor/default.nix ile okur.

Canlı katman: her `set` sonrası ~/.local/state/kor/live.{json,lua} tam değer kümesiyle
yazılır, damgası ~/.config/kor/built.json'un (etkin nesil) damgasıdır. Okuyanlar (Hyprland
korsettings.lua) damga tutarsa canlı katmanı, tutmazsa inşa edileni
kullanır — yeni nesle geçince eski katman kendiliğinden düşer.

Ortam: KOR_REPO, KOR_SETTINGS, KOR_STATE, KOR_CONFIG, KOR_KITTY_LIVE (testte ayrı dizin),
KOR_DRY=1 (yan etkili komutları çalıştırma, yalnız raporla).
"""

import argparse
import contextlib
import datetime as dt
import fcntl
import json
import os
import re
import shlex
import shutil
import subprocess
import sys
import time
from pathlib import Path

HOME = Path.home()
XDG_STATE = Path(os.environ.get("XDG_STATE_HOME") or HOME / ".local/state")
XDG_CONFIG = Path(os.environ.get("XDG_CONFIG_HOME") or HOME / ".config")

MODE = os.environ.get("KOR_MODE", "hypr")
REPO = Path(os.environ.get("KOR_REPO", str(HOME / "nixos-zixar")))
SCHEMA = Path(os.environ.get("KOR_SCHEMA") or REPO / "lib/kor/schema.json")
SETTINGS = Path(os.environ.get("KOR_SETTINGS") or REPO / "lib/kor/settings.json")
STATE = Path(os.environ.get("KOR_STATE") or XDG_STATE / "kor")
CONFIG = Path(os.environ.get("KOR_CONFIG") or XDG_CONFIG / "kor")
BUILT = CONFIG / "built.json"
KITTY_LIVE = Path(os.environ.get("KOR_KITTY_LIVE") or XDG_CONFIG / "kitty/kor-live.conf")
OPS = STATE / "ops"
DRY = os.environ.get("KOR_DRY") == "1"
DEFAULT_CHARGE_LIMIT = int(os.environ.get("KOR_CHARGE_LIMIT", "80") or 80)
FLAKE_ATTR = "nixosConfigurations.nixos"
MOUSE = "Glorious Model I"
FAN_MODES = ("quiet", "balanced", "responsive", "gaming", "turbo")

dry_log = []


def require_hypr():
    if MODE == "plasma":
        die("Plasma oturumunda kullanılamaz")


# ── yardımcılar ──────────────────────────────────────────────────────────────

def out(obj):
    sys.stdout.write(json.dumps(obj, ensure_ascii=False) + "\n")
    sys.stdout.flush()


def die(msg, code=1, **extra):
    out({"ok": False, "error": msg, **extra})
    sys.exit(code)


def atomic_write(path: Path, text: str):
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_name(f".{path.name}.{os.getpid()}.tmp")
    tmp.write_text(text, encoding="utf-8")
    os.replace(tmp, path)


def read_json(path: Path, fallback=None):
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return fallback


def run(argv, side_effect=True, timeout=60, check=False, **kw):
    """Komut çalıştır; KOR_DRY'de yan etkili olanları yalnız kaydet."""
    if side_effect and DRY:
        dry_log.append(argv if isinstance(argv, str) else shlex.join(argv))
        return subprocess.CompletedProcess(argv, 0, "", "")
    try:
        return subprocess.run(argv, capture_output=True, text=True, timeout=timeout, check=check, **kw)
    except FileNotFoundError as e:
        return subprocess.CompletedProcess(argv, 127, "", str(e))
    except subprocess.TimeoutExpired:
        return subprocess.CompletedProcess(argv, 124, "", "zaman aşımı")


def spawn(argv):
    """Bekleme: yavaş donanım komutları (openrgb ~3 sn) GUI'yi tutmasın."""
    if DRY:
        dry_log.append(shlex.join(argv))
        return
    try:
        subprocess.Popen(argv, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                         stderr=subprocess.DEVNULL, start_new_session=True)
    except FileNotFoundError:
        pass


def spawn_locked(lock, argv):
    """spawn, ama aynı donanıma giden komutlar sırayla çalışır (kbd-rgb durumu oku-yaz, openrgb tek HID)."""
    if DRY:
        spawn(argv)
        return
    STATE.mkdir(parents=True, exist_ok=True)
    spawn(["flock", "-x", str(STATE / f"{lock}.lock")] + argv)


def same(a, b):
    if isinstance(a, bool) or isinstance(b, bool):
        return a is b or a == b and type(a) is type(b)
    if isinstance(a, (int, float)) and isinstance(b, (int, float)):
        return abs(a - b) < 1e-9
    return a == b


# ── şema ve değerler ─────────────────────────────────────────────────────────

_RULES = None


def load_schema():
    global _RULES
    s = read_json(SCHEMA)
    if not s:
        die(f"şema okunamadı: {SCHEMA}")
    _RULES = s.get("validation", {}).get("types", {})
    fields = {}
    for page in s["pages"]:
        for group in page.get("groups", []):
            for f in group["fields"]:
                f = dict(f, page=page["id"], group=group["title"])
                fields[f["key"]] = f
    return s, fields


def rules():
    if _RULES is None:
        load_schema()
    return _RULES


def is_num(x):
    return isinstance(x, (int, float)) and not isinstance(x, bool)


def full(pattern, x):
    """Tam eşleşme — Nix builtins.match ile aynı anlam (desen şemada, ERE ortak alt kümesi)."""
    return isinstance(x, str) and re.fullmatch(pattern, x) is not None


def wallpaper_file(name):
    # Nix tarafı: pathExists + readFileType == "regular" (bağ izlenmez).
    p = REPO / rules()["wallpaper"]["dir"] / name
    return p.is_file() and not p.is_symlink()


def _record_ok(spec, x):
    if not isinstance(x, dict):
        return False
    if any(k not in x for k in spec["required"]):
        return False
    for k, v in x.items():
        fs = spec["fields"].get(k)
        if fs is None:
            return False
        if fs["type"] == "bool":
            if not isinstance(v, bool):
                return False
        elif fs["type"] == "enum":
            if v not in fs["values"] or isinstance(v, bool):
                return False
        elif not full(fs["pattern"], v):
            return False
    return True


def check(f, x):
    """Katı denetim: (geçerli mi, değer | hata). lib/kor/default.nix `check` ile birebir.

    settings.json bununla okunur; Nix inşada aynı kuralı aynı şemadan uygular, böylece
    GUI'nin gösterdiği değerle inşa edilen değer ayrışmaz (bkz. tests/test_kor.py).
    Yalnız iki dönüşüm var, ikisi de iki tarafta: sayı sınıra kırpılır, tam değerli
    float tam sayıya iner; enum seçeneğin kendi değerini döndürür.
    """
    t = f["type"]
    R = rules().get(t, {})
    err = f.get("patternError") or R.get("error") or f"{t} bekleniyor"
    if t == "bool":
        return (True, x) if isinstance(x, bool) else (False, "doğru/yanlış bekleniyor")
    if t in ("int", "float"):
        if not is_num(x):
            return (False, "sayı bekleniyor")
        if t == "int":
            if isinstance(x, float):
                if not x.is_integer():
                    return (False, "tam sayı bekleniyor")
                x = int(x)
        if "min" in f and "max" in f:
            x = max(f["min"], min(f["max"], x))
            if t == "int":
                x = int(x)
        return (True, x)
    if t in ("string", "monitorMode", "color", "time"):
        ok = full(f.get("pattern") or R["pattern"], x)
        return (True, x) if ok else (False, err)
    if t == "wallpaper":
        ok = full(R["pattern"], x) and (x == "" or wallpaper_file(x))
        return (True, x) if ok else (False, err)
    if t == "enum":
        # Tam eşitlik (Nix `==` gibi; 1 == 1.0 eşit, true ≠ 1) — toleranslı `same` değil.
        for o in f.get("options", []):
            if isinstance(o["value"], bool) == isinstance(x, bool) and o["value"] == x:
                return (True, o["value"])
        return (False, f"seçeneklerden biri olmalı: {[o['value'] for o in f.get('options', [])]}")
    if t in ("list", "packages"):
        pat = f.get("itemPattern") or R["item"]
        ok = isinstance(x, list) and all(full(pat, i) for i in x)
        return (True, x) if ok else (False, err)
    if t in ("binds", "rules"):
        ok = isinstance(x, list) and all(_record_ok(R, i) for i in x)
        return (True, x) if ok else (False, err)
    return (False, f"bilinmeyen tip {t}")


def normalize(f, x):
    """GUI/elle girişin kolaylığı (yalnız Python): biçimi düzelt, sonra check'e ver.

    Örn. renk küçük harfe, liste öğeleri kırpılır ve boşlar atılır, kısayol eksik
    alanları doldurulur. settings.json'a hep normalize edilmiş değer yazılır; Nix
    bunu yapmaz, yalnız check eder."""
    t = f["type"]
    if t == "color" and isinstance(x, str):
        return x.strip().lower()
    if t in ("string", "monitorMode", "time", "wallpaper") and isinstance(x, str):
        return x.strip()
    if t in ("list", "packages") and isinstance(x, list) and all(isinstance(i, str) for i in x):
        x = [i.strip() for i in x if i.strip()]
        if f.get("key") == "binds.disabled":
            # "super+q" → "SUPER + Q": hyprctl çıktısı ve hl.unbind aynı biçimi görsün.
            x = sorted({norm_combo(c) for c in x})
        return x
    if t == "binds" and isinstance(x, list) and all(isinstance(i, dict) for i in x):
        clean = []
        for b in x:
            key = str(b.get("key") or "").strip()
            if not key:
                continue
            clean.append({
                "mods": norm_mods(str(b.get("mods") or "")),
                "key": key,
                "action": b.get("action") if b.get("action") in ("exec", "app", "global", "lua") else "exec",
                "arg": str(b.get("arg") or ""),
                "desc": str(b.get("desc") or ""),
                "repeat": bool(b.get("repeat", False)),
                "locked": bool(b.get("locked", False)),
            })
        return clean
    if t == "rules" and isinstance(x, list) and all(isinstance(i, dict) for i in x):
        spec = rules()["rules"]["fields"]
        clean = []
        for i, r in enumerate(x):
            c = {}
            for k, fs in spec.items():
                if k in r and r[k] not in (None, ""):
                    v = r[k]
                    c[k] = bool(v) if fs["type"] == "bool" else str(v).strip()
                    if c[k] == "":
                        del c[k]
            # Eşleşmesiz kural da saklanır (GUI'de yeni kural önce boş gelir); Lua onu atlar.
            c.setdefault("name", f"kor-{i + 1}")
            c.setdefault("enabled", True)
            clean.append(c)
        return clean
    return x


def validate(f, x):
    """Giriş yolu: normalize + check. (geçerli mi, normalize değer | hata)."""
    return check(f, normalize(f, x))


MOD_ORDER = ["SUPER", "CTRL", "ALT", "SHIFT"]
MOD_ALIAS = {"WIN": "SUPER", "META": "SUPER", "MOD4": "SUPER", "CONTROL": "CTRL", "MOD1": "ALT", "$MOD": "SUPER"}


def norm_mods(s):
    parts = [p.strip().upper() for p in re.split(r"[+\s]+", s) if p.strip()]
    parts = [MOD_ALIAS.get(p, p) for p in parts]
    known = [m for m in MOD_ORDER if m in parts]
    other = [p for p in parts if p not in MOD_ORDER]
    return " + ".join(known + other)


def norm_combo(c):
    parts = [p.strip() for p in re.split(r"\s*\+\s*", c.strip()) if p.strip()]
    if not parts:
        return c.strip()
    key = parts[-1]
    if len(key) == 1 and key.isalpha():
        key = key.upper()  # Hyprland harfleri büyük raporlar: "SUPER + E"
    return combo(" + ".join(parts[:-1]), key)


def combo(mods, key):
    mods = norm_mods(mods)
    return f"{mods} + {key}" if mods else key


def read_overrides():
    ov = read_json(SETTINGS, {})
    return ov if isinstance(ov, dict) else {}


def read_overrides_strict():
    """Yazım yolu için: bozuk settings.json'u {} sayıp ezmek tüm geçersiz kılmaları siler."""
    if not SETTINGS.exists():
        return {}
    try:
        ov = json.loads(SETTINGS.read_text(encoding="utf-8"))
        if not isinstance(ov, dict):
            raise ValueError("kök nesne değil")
    except (OSError, ValueError) as e:
        die("settings.json okunamıyor/bozuk; düzeltmeden yazılmaz: " + str(e))
    return ov


def merged(fields, ov):
    flat, problems = {}, []
    for k, f in fields.items():
        if k in ov:
            # Katı: Nix de aynı kuralla okur; normalize yalnız yazım yolunda (set).
            ok, v = check(f, ov[k])
            if ok:
                flat[k] = v
                continue
            problems.append({"key": k, "error": v})
        flat[k] = f["default"]
    unknown = [k for k in ov if k not in fields]
    return flat, problems, unknown


def nest(flat):
    root = {}
    for k in sorted(flat):
        cur = root
        parts = k.split(".")
        for p in parts[:-1]:
            cur = cur.setdefault(p, {})
        cur[parts[-1]] = flat[k]
    return root


def dig(tree, key, default):
    cur = tree
    for p in key.split("."):
        if not isinstance(cur, dict) or p not in cur:
            return default
        cur = cur[p]
    return cur


def read_built(fields):
    b = read_json(BUILT)
    if not isinstance(b, dict) or "values" not in b:
        # Henüz Kor Merkezi'li bir nesle geçilmedi: çalışan sistem şemadaki varsayılanlarla aynı.
        return None, {k: f["default"] for k, f in fields.items()}
    return b.get("stamp", ""), {k: dig(b["values"], k, f["default"]) for k, f in fields.items()}


def write_settings(fields, ov):
    clean = {}
    for k in sorted(ov):
        if k in fields and same(ov[k], fields[k]["default"]):
            continue
        clean[k] = ov[k]
    atomic_write(SETTINGS, json.dumps(clean, indent=2, ensure_ascii=False) + "\n")
    return clean


# ── Lua ──────────────────────────────────────────────────────────────────────

def lua_str(s):
    s = s.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n").replace("\r", "\\r")
    return '"' + "".join(c if ord(c) >= 32 else f"\\{ord(c):03d}" for c in s) + '"'


def to_lua(v, ind=""):
    if v is None:
        return "nil"
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, int):
        return str(v)
    if isinstance(v, float):
        return repr(v) if v == v and abs(v) != float("inf") else "0"
    if isinstance(v, str):
        return lua_str(v)
    nxt = ind + "  "
    if isinstance(v, list):
        if not v:
            return "{}"
        return "{\n" + "".join(f"{nxt}{to_lua(x, nxt)},\n" for x in v) + ind + "}"
    if isinstance(v, dict):
        if not v:
            return "{}"
        return "{\n" + "".join(f"{nxt}[{lua_str(str(k))}] = {to_lua(x, nxt)},\n" for k, x in v.items()) + ind + "}"
    return lua_str(str(v))


def write_live(stamp, flat):
    values = nest(flat)
    # written: µs — aynı saniyede iki yazım da okuyucuda (KorSettings.qml) ayrı görünsün.
    body = {"stamp": stamp or "", "written": int(time.time() * 1e6), "values": values}
    atomic_write(STATE / "live.json", json.dumps(body, ensure_ascii=False, indent=1) + "\n")
    atomic_write(STATE / "live.lua",
                 "-- korctl yazdı: Kor Merkezi canlı katmanı. Damga etkin nesille tutmazsa yok sayılır.\n"
                 "return " + to_lua(body) + "\n")


# ── canlı uygulama ───────────────────────────────────────────────────────────

def hypr_eval(code):
    r = run(["hyprctl", "eval", code], timeout=5)
    # Tam karşılaştırma: "ok" alt dizgisi "token"/"lookup" gibi hata metinlerinde de geçer.
    return r.returncode == 0 and (r.stdout or "").strip().lower() in ("", "ok")


def lua_config_for(path, value):
    tree = value
    for p in reversed(path.split(".")):
        tree = {p: tree}
    return "hl.config(" + to_lua(tree) + ")"


def kitty_conf(flat):
    trail = "1" if flat["term.cursorTrail"] else "0"  # varsayılan cursor_trail 1
    return (
        "# korctl yazdı — Kor Merkezi canlı katmanı (kitty user.conf'tan sonra yüklenir).\n"
        f"font_family          {flat['term.font']}\n"
        f"font_size            {flat['term.fontSize']}\n"
        f"window_margin_width  {flat['term.padding']}\n"
        f"cursor_trail         {trail}\n"
        f"cursor_shape         {flat['term.cursorShape']}\n"
        f"background_opacity   {flat['term.opacity']}\n"
    )


def wallpaper_path(name):
    if not name:
        return None
    p = REPO / "lib/wallpapers" / name
    if not p.exists():
        return None
    if p.suffix.lower() == ".svg":
        png = STATE / "cache" / (p.stem + ".png")
        if not png.exists() or png.stat().st_mtime < p.stat().st_mtime:
            png.parent.mkdir(parents=True, exist_ok=True)
            r = run(["resvg", str(p), str(png)], side_effect=False, timeout=60)
            if r.returncode != 0:
                return None
        return png
    return p


def apply_cmd(key, value, flat):
    hexv = lambda c: c.lstrip("#")[:6]
    if key == "theme.wallpaper":
        # Flake yalnız git'in izlediği dosyayı görür: seçilen duvar kağıdı izlenmiyorsa ekle.
        src = REPO / "lib/wallpapers" / value
        if value and src.exists() and git("ls-files", "--error-unmatch", "--", str(src)).returncode != 0:
            run(["git", "-C", str(REPO), "add", "--", str(src)], timeout=10)
        p = wallpaper_path(value)
        if p:
            spawn(["awww", "img", str(p), "--transition-type", "fade", "--transition-duration", "1.2"])
            return "duvar kağıdı ekranda"
        return "palet duvar kağıdı inşadan sonra gelir"
    if key == "sunset.temperature":
        run(["hyprctl", "hyprsunset", "temperature", str(value)], timeout=5)
        return "önizleme; takvim bir sonraki geçişte düzeltir"
    if key == "rgb.kbd.color":
        spawn_locked("kbd", ["kbd-rgb", "set", hexv(value)])
        return "klavye rengi yazıldı"
    if key == "rgb.kbd.brightness":
        spawn_locked("kbd", ["kbd-rgb", "bright", str(value)])
        return "klavye parlaklığı yazıldı"
    if key == "rgb.kbd.effect":
        run(["systemctl", "--user", "stop", "kbd-rgb-anim@*.service"], timeout=10)
        if value in ("breathe", "rainbow"):
            run(["systemctl", "--user", "start", f"kbd-rgb-anim@{value}.service"], timeout=10)
        else:
            spawn_locked("kbd", ["kbd-rgb", "restore"])
        return "klavye efekti"
    if key in ("rgb.mouse.color", "rgb.mouse.mode"):
        mode = flat["rgb.mouse.mode"]
        argv = ["openrgb", "--noautoconnect", "-d", MOUSE, "-m", mode]
        if mode in ("Custom", "Breathing"):
            argv += ["-c", hexv(flat["rgb.mouse.color"]).upper()]
        spawn_locked("mouse", argv)
        return "fare ışığı yazılıyor (~3 sn)"
    return "inşadan sonra"


def apply_live(fields, key, flat, built_stamp):
    f = fields[key]
    live = f.get("live")
    value = flat[key]
    if live == "hypr" and f.get("lua"):
        ok = hypr_eval(lua_config_for(f["lua"], value))
        return {"applied": "hypr" if ok else "none", "note": None if ok else "hyprctl eval başarısız"}
    if live == "reload":
        if built_stamp is None:
            return {"applied": "none", "note": "ilk Kor Merkezi inşasından sonra canlı uygulanır"}
        r = run(["hyprctl", "reload"], timeout=10)
        return {"applied": "reload" if r.returncode == 0 else "none"}
    if live == "kitty":
        atomic_write(KITTY_LIVE, kitty_conf(flat))
        run(["pkill", "-USR1", "-x", "kitty"], timeout=5)
        return {"applied": "kitty"}
    if live == "cmd":
        return {"applied": "cmd", "note": apply_cmd(key, value, flat)}
    return {"applied": "none"}


# ── komutlar: değerler ───────────────────────────────────────────────────────

def state_obj():
    schema, fields = load_schema()
    ov = read_overrides()
    flat, problems, unknown = merged(fields, ov)
    if MODE == "plasma":
        return {
            "ok": True,
            "repo": "",
            "settings": str(SETTINGS),
            "values": flat,
            "overrides": {k: ov[k] for k in ov if k in fields},
            "built": flat,
            "builtStamp": "plasma",
            "bootstrap": False,
            "pending": [],
            "pendingSystem": [],
            "liveActive": True,
            "problems": problems,
            "unknown": unknown,
        }
    stamp, built = read_built(fields)
    pending = [k for k in fields if not same(flat[k], built[k])]
    live = read_json(STATE / "live.json", {}) or {}
    return {
        "ok": True,
        "repo": str(REPO),
        "settings": str(SETTINGS),
        "values": flat,
        "overrides": {k: ov[k] for k in ov if k in fields},
        "built": built,
        "builtStamp": stamp,
        "bootstrap": stamp is None,
        "pending": pending,
        "pendingSystem": [k for k in pending if needs_system(fields[k])],
        "liveActive": bool(stamp) and live.get("stamp") == stamp,
        "problems": problems,
        "unknown": unknown,
    }


def needs_system(f):
    return not f.get("live")


def cmd_state(a):
    out(state_obj())


def cmd_schema(a):
    s = read_json(SCHEMA)
    if not s:
        die(f"şema okunamadı: {SCHEMA}")
    if MODE == "plasma":
        pages = []
        for pg in s.get("pages", []):
            if pg.get("id") == "overview":
                pages.append(pg)
            elif pg.get("id") == "rgb":
                kbd_groups = [
                    dict(g, fields=[f for f in g.get("fields", []) if f.get("key", "").startswith("rgb.kbd.")])
                    for g in pg.get("groups", [])
                    if g.get("title") == "Klavye"
                ]
                pages.append(dict(pg, subtitle="Klavye RGB", groups=[g for g in kbd_groups if g["fields"]]))
        s = dict(s, pages=pages)
    out(s)


def cmd_get(a):
    _, fields = load_schema()
    flat, _, _ = merged(fields, read_overrides())
    if a.key not in fields:
        die(f"bilinmeyen anahtar: {a.key}")
    out({"ok": True, "key": a.key, "value": flat[a.key], "default": fields[a.key]["default"]})


@contextlib.contextmanager
def settings_lock():
    """settings.json + live.* oku-değiştir-yaz kilidi: GUI farklı anahtarları aynı anda yollar."""
    STATE.mkdir(parents=True, exist_ok=True)
    with open(STATE / ".settings.lock", "w") as fh:
        fcntl.flock(fh, fcntl.LOCK_EX)
        try:
            yield
        finally:
            fcntl.flock(fh, fcntl.LOCK_UN)


def set_values(changes, apply=True):
    with settings_lock():
        return _set_values(changes, apply)


def _set_values(changes, apply=True):
    schema, fields = load_schema()
    ov = read_overrides_strict()
    results, errors = [], []
    for key, raw in changes.items():
        if key not in fields:
            errors.append({"key": key, "error": "bilinmeyen anahtar"})
            continue
        if MODE == "plasma" and not key.startswith("rgb.kbd."):
            errors.append({"key": key, "error": "Plasma oturumunda yalnız klavye RGB değiştirilebilir"})
            continue
        ok, v = validate(fields[key], raw)
        if not ok:
            errors.append({"key": key, "error": v})
            continue
        ov[key] = v
        results.append(key)
    ov = write_settings(fields, ov)
    flat, _, _ = merged(fields, ov)
    if MODE == "plasma":
        stamp, built = "plasma", flat
    else:
        stamp, built = read_built(fields)
        write_live(stamp, flat)
    applied = []
    if apply:
        # reload ve kitty toplu değişiklikte bir kez yeter.
        once = {}
        for key in results:
            kind = fields[key].get("live")
            if kind in ("reload", "kitty") and kind in once:
                applied.append({"key": key, **once[kind]})
                continue
            res = apply_live(fields, key, flat, stamp)
            if kind in ("reload", "kitty"):
                once[kind] = res
            applied.append({"key": key, **res})
    pending = [] if MODE == "plasma" else [k for k in fields if not same(flat[k], built[k])]
    return {"ok": not errors, "set": results, "errors": errors, "applied": applied,
            "values": {k: flat[k] for k in results}, "pending": pending,
            "pendingSystem": [] if MODE == "plasma" else [k for k in pending if needs_system(fields[k])],
            **({"dry": dry_log} if DRY else {})}


def cmd_set(a):
    try:
        val = json.loads(a.value)
    except ValueError:
        val = a.value  # tırnaksız metin
    out(set_values({a.key: val}, apply=not a.no_apply))


def cmd_set_many(a):
    try:
        changes = json.loads(a.json)
        assert isinstance(changes, dict)
    except (ValueError, AssertionError):
        die("JSON nesnesi bekleniyor")
    out(set_values(changes, apply=not a.no_apply))


def cmd_reset(a):
    _, fields = load_schema()
    keys = list(fields) if a.all else ([a.key] if a.key else [])
    if a.page:
        keys = [k for k, f in fields.items() if f["page"] == a.page]
    if MODE == "plasma" and (a.all or a.page):
        keys = [k for k in keys if k.startswith("rgb.kbd.")]
    if not keys:
        die("anahtar, --page ya da --all gerekli")
    for k in keys:
        if k not in fields:
            die(f"bilinmeyen anahtar: {k}")
    out(set_values({k: fields[k]["default"] for k in keys}, apply=not a.no_apply))


def cmd_revert(a):
    """Bekleyen değişiklikleri etkin nesildeki değerlere geri al."""
    _, fields = load_schema()
    _, built = read_built(fields)
    keys = [a.key] if a.key else ([k for k in fields if k.startswith("rgb.kbd.")] if MODE == "plasma" else list(fields))
    for k in keys:
        if k not in fields:
            die(f"bilinmeyen anahtar: {k}")
    out(set_values({k: built[k] for k in keys}, apply=not a.no_apply))


def cmd_doctor(a):
    s, fields = load_schema()
    keys = list(fields)
    prefix = [k for k in keys if any(o.startswith(k + ".") for o in keys)]
    bad_defaults = []
    for k, f in fields.items():
        # Varsayılan katı denetimden geçmeli ve dönüşmeden kalmalı (kırpma/yuvarlama yok).
        ok, v = check(f, f["default"])
        if (not ok) or (not same(v, f["default"])):
            bad_defaults.append({"key": k, "error": v if not ok else f"varsayılan {v!r} olarak düzeltiliyor"})
    # Şema doğrulama bloğu eksikse her iki taraf da sessizce bozulur: burada yakala.
    missing = [t for t in sorted({f["type"] for f in fields.values()} - {"bool", "int", "float", "enum"})
               if t not in rules()]
    st = state_obj()
    out({"ok": not (prefix or bad_defaults or missing or st["problems"] or st["unknown"]), "fields": len(fields),
         "prefixConflicts": prefix, "badDefaults": bad_defaults, "missingRules": missing,
         "problems": st["problems"], "unknown": st["unknown"], "bootstrap": st["bootstrap"]})


# ── komutlar: sistem bilgisi ─────────────────────────────────────────────────

def sh(argv, timeout=10):
    r = run(argv, side_effect=False, timeout=timeout)
    return r.stdout.strip() if r.returncode == 0 else ""


def read(path, default=""):
    try:
        return Path(path).read_text(errors="replace").strip()
    except OSError:
        return default


def unit_active(unit):
    return sh(["systemctl", "--user", "is-active", unit]) == "active"


def gens_list():
    prof = Path("/nix/var/nix/profiles")
    cur = os.path.realpath("/run/current-system")
    booted = os.path.realpath("/run/booted-system")
    res = []
    for p in prof.glob("system-*-link"):
        m = re.match(r"system-(\d+)-link", p.name)
        if not m:
            continue
        target = os.path.realpath(p)
        label = re.sub(r"^/nix/store/[a-z0-9]+-nixos-system-[^-]+-", "", target)
        try:
            when = p.lstat().st_mtime
        except OSError:
            when = 0
        res.append({"n": int(m.group(1)), "path": target, "label": label,
                    "date": dt.datetime.fromtimestamp(when).strftime("%Y-%m-%d %H:%M"),
                    "current": target == cur, "booted": target == booted,
                    "default": target == os.path.realpath(prof / "system")})
    res.sort(key=lambda g: -g["n"])
    return res


def cmd_gens(a):
    require_hypr()
    out({"ok": True, "generations": gens_list()})


def flake_inputs():
    lock = read_json(REPO / "flake.lock", {}) or {}
    nodes = lock.get("nodes", {})
    root = nodes.get(lock.get("root", "root"), {}).get("inputs", {})
    res = []
    now = time.time()
    for name, ref in root.items():
        node = nodes.get(ref if isinstance(ref, str) else ref[0], {})
        locked = node.get("locked", {})
        lm = locked.get("lastModified")
        res.append({"name": name, "type": locked.get("type", ""),
                    "rev": (locked.get("rev") or "")[:8],
                    "date": dt.datetime.fromtimestamp(lm).strftime("%Y-%m-%d") if lm else "",
                    "ageDays": round((now - lm) / 86400, 1) if lm else None})
    return sorted(res, key=lambda i: i["name"])


def battery_info():
    bat = next(iter(sorted(Path("/sys/class/power_supply").glob("BAT*"))), None)
    if not bat:
        return None
    status = read(bat / "status")
    cur_raw = read(bat / "current_now", "0")
    cur_now = int(cur_raw) if cur_raw.isdigit() else 0
    lim_raw = read(bat / "charge_control_end_threshold")
    charge_limit = int(lim_raw) if lim_raw.isdigit() else None
    health_pct = None
    for full_k, des_k in (("charge_full", "charge_full_design"), ("energy_full", "energy_full_design")):
        fv, dv = read(bat / full_k), read(bat / des_k)
        if fv.isdigit() and dv.isdigit() and int(dv) > 0:
            health_pct = round(int(fv) * 100 / int(dv), 1)
            break
    cyc_raw = read(bat / "cycle_count")
    cycles = int(cyc_raw) if cyc_raw.isdigit() else None
    return {
        "pct": int(read(bat / "capacity", "0") or 0),
        "status": status,
        "chargingActive": status == "Charging" and cur_now > 0,
        "chargeLimit": charge_limit,
        "defaultChargeLimit": DEFAULT_CHARGE_LIMIT,
        "travelMode": charge_limit is not None and charge_limit >= 95,
        "healthPct": health_pct,
        "cycles": cycles,
    }


def read_fan_mode():
    wmi = next(iter(sorted(Path("/sys/bus/wmi/devices").glob("ABBC0F75-*/fan_mode"))), None)
    return read(wmi) if wmi else ""


def cmd_sys(a):
    up = float(read("/proc/uptime", "0").split()[0] or 0)
    mem = {}
    for line in read("/proc/meminfo").splitlines():
        k, _, v = line.partition(":")
        mem[k] = int(v.split()[0]) if v.split() else 0
    temps = []
    for h in Path("/sys/class/hwmon").glob("hwmon*"):
        name = read(h / "name")
        t = read(h / "temp1_input")
        if name in ("k10temp", "amdgpu", "nvme", "acpitz") and t.isdigit():
            temps.append({"name": name, "c": round(int(t) / 1000)})
    st = os.statvfs("/")
    gens = gens_list()
    cur = next((g for g in gens if g["current"]), None)
    if MODE == "plasma":
        git_obj = {"dirty": 0, "branch": "", "head": ""}
        inputs = []
        last = {}
        night = {"active": False, "timers": []}
    else:
        git_lines = sh(["git", "-C", str(REPO), "status", "--porcelain"]).splitlines()
        git_obj = {"dirty": len(git_lines), "branch": sh(["git", "-C", str(REPO), "branch", "--show-current"]),
                   "head": sh(["git", "-C", str(REPO), "log", "-1", "--format=%h %s"])}
        inputs = flake_inputs()
        last = read_json(OPS / "last.json", {}) or {}
        night = night_status()
    out({
        "ok": True,
        "host": read("/proc/sys/kernel/hostname"),
        "kernel": read("/proc/sys/kernel/osrelease"),
        "nixos": read("/run/current-system/nixos-version"),
        "uptime": int(up),
        "generation": cur["n"] if cur else None,
        "generations": len(gens),
        # Çekirdek ya da modüller değiştiyse yeni nesil tam ancak yeniden açılışla gelir.
        "rebootNeeded": any(os.path.realpath(f"/run/current-system/{p}") != os.path.realpath(f"/run/booted-system/{p}")
                            for p in ("kernel", "kernel-modules", "initrd")),
        "mem": {"totalMiB": mem.get("MemTotal", 0) // 1024, "availMiB": mem.get("MemAvailable", 0) // 1024},
        "disk": {"totalGiB": round(st.f_blocks * st.f_frsize / 2**30, 1), "freeGiB": round(st.f_bavail * st.f_frsize / 2**30, 1)},
        "battery": battery_info(),
        "ac": read("/sys/class/power_supply/ACAD/online") == "1",
        "profile": sh(["powerprofilesctl", "get"]),
        "fanMode": read_fan_mode(),
        "temps": temps,
        "awake": unit_active("kor-awake.service"),
        "night": night,
        "git": git_obj,
        "inputs": inputs,
        "lastOp": last,
    })


# ── uyanık kal / gece ────────────────────────────────────────────────────────

def night_bin():
    for c in (shutil.which("kor-night"), str(STATE / "night.sh")):
        if c and os.access(c, os.X_OK):
            return c
    return None


def night_status():
    runtime = Path(os.environ.get("XDG_RUNTIME_DIR", f"/run/user/{os.getuid()}"))
    timers = []
    days = ["Pzt", "Sal", "Çar", "Per", "Cum", "Cmt", "Paz"]
    # 17-18 Eki'nin geçici kor-night-on/off zamanlayıcıları yok (21 Eki list-units): yalnız kalıcılar.
    for t in ("kor-night-start.timer", "kor-night-end.timer"):
        if sh(["systemctl", "--user", "is-active", t]) != "active":
            continue
        nxt = sh(["systemctl", "--user", "show", "--timestamp=unix", t, "-p", "NextElapseUSecRealtime", "--value"])
        m = re.match(r"@(\d+)", nxt or "")
        if m:
            when = dt.datetime.fromtimestamp(int(m.group(1)))
            timers.append({"unit": t, "next": f"{days[when.weekday()]} {when:%d.%m %H:%M}", "ts": int(m.group(1))})
    timers.sort(key=lambda x: x["ts"])
    return {"active": (runtime / "kor-night").exists(), "timers": timers}


def cmd_awake(a):
    if a.what == "status":
        out({"ok": True, "awake": unit_active("kor-awake.service")})
        return
    if a.what == "on":
        if unit_active("kor-awake.service"):
            out({"ok": True, "awake": True})
            return
        # HM kalıcı birimi varsa onu, yoksa geçici birim.
        r = run(["systemctl", "--user", "start", "kor-awake.service"], timeout=10)
        if r.returncode != 0:
            r = run(["systemd-run", "--user", "--unit=kor-awake", "--description=Kor: uyanık kal",
                     "systemd-inhibit", "--what=sleep:handle-lid-switch:handle-suspend-key:handle-hibernate-key",
                     "--mode=block", "--who=Kor Merkezi", "--why=Uyanık kal açık", "sleep", "infinity"], timeout=10)
        out({"ok": r.returncode == 0, "awake": r.returncode == 0, "error": r.stderr.strip() or None})
        return
    r = run(["systemctl", "--user", "stop", "kor-awake.service"], timeout=10)
    out({"ok": r.returncode == 0, "awake": False})


def cmd_night(a):
    require_hypr()
    if a.what == "status":
        out({"ok": True, **night_status()})
        return
    b = night_bin()
    if not b:
        die("gece betiği yok (inşa sonrası kor-night gelir)")
    r = run([b, "on" if a.what == "on" else "off"], timeout=90)
    out({"ok": r.returncode == 0, **night_status(), **({"dry": dry_log} if DRY else {})})


def cmd_travel(a):
    ok, err = True, None
    if a.what == "on":
        r = run(["systemctl", "start", "aero-set-charge@100.service"], timeout=15)
        ok, err = r.returncode == 0, (r.stderr.strip() or None)
    elif a.what == "off":
        r = run(["systemctl", "start", "aero-charge-limit.service"], timeout=15)
        ok, err = r.returncode == 0, (r.stderr.strip() or None)
    bat = battery_info() or {}
    if DRY and a.what in ("on", "off"):
        limit = 100 if a.what == "on" else DEFAULT_CHARGE_LIMIT
        travel = limit >= 95
    else:
        limit = bat.get("chargeLimit")
        travel = bool(bat.get("travelMode"))
    out({"ok": ok, "chargeLimit": limit, "defaultChargeLimit": DEFAULT_CHARGE_LIMIT,
         "travelMode": travel, "error": err, **({"dry": dry_log} if DRY else {})})


def cmd_fan(a):
    ok, err = True, None
    mode = (a.mode or "").strip().lower()
    if a.what == "cycle":
        r = run(["systemctl", "start", "aero-fan-cycle.service"], timeout=15)
        ok, err = r.returncode == 0, (r.stderr.strip() or None)
    elif a.what == "set":
        if mode not in FAN_MODES:
            die(f"geçersiz fan modu: {mode!r} ({', '.join(FAN_MODES)})")
        r = run(["systemctl", "start", f"aero-set-fan@{mode}.service"], timeout=15)
        ok, err = r.returncode == 0, (r.stderr.strip() or None)
    cur = mode if (DRY and a.what == "set") else read_fan_mode()
    out({"ok": ok, "fanMode": cur, "error": err, **({"dry": dry_log} if DRY else {})})


# ── Hyprland bilgisi ─────────────────────────────────────────────────────────

MODBITS = [(64, "SUPER"), (4, "CTRL"), (8, "ALT"), (1, "SHIFT"), (2, "CAPS"), (16, "MOD2"), (32, "MOD3"), (128, "MOD5")]


def cmd_binds(a):
    require_hypr()
    r = run(["hyprctl", "-j", "binds"], side_effect=False, timeout=5)
    try:
        raw = json.loads(r.stdout) if r.returncode == 0 else []
    except ValueError:
        raw = []
    _, fields = load_schema()
    flat, _, _ = merged(fields, read_overrides())
    disabled = {norm_combo(c) for c in flat["binds.disabled"]}
    res = []
    for b in raw:
        mods = " + ".join(n for bit, n in MODBITS if b.get("modmask", 0) & bit)
        key = b.get("key") or (f"code:{b['keycode']}" if b.get("keycode") else "")
        c = norm_combo(combo(mods, key))
        res.append({"combo": c, "mods": mods, "key": key,
                    "desc": b.get("description") or "",
                    "dispatcher": b.get("dispatcher", ""), "arg": b.get("arg", ""),
                    "locked": b.get("locked", False), "repeat": b.get("repeat", False),
                    "mouse": b.get("mouse", False), "submap": b.get("submap", ""),
                    "disabled": c in disabled})
    custom = {norm_combo(combo(b["mods"], b["key"])) for b in flat["binds.custom"]}
    for r_ in res:
        r_["custom"] = r_["combo"] in custom
    # Açıklama önbelleği: kapatılan bağ hyprctl'de görünmez, açıklaması buradan gelir.
    cache_f = STATE / "binds-cache.json"
    cache = read_json(cache_f, {}) or {}
    for r_ in res:
        if r_["desc"]:
            cache[r_["combo"]] = r_["desc"]
    if res:
        atomic_write(cache_f, json.dumps(cache, ensure_ascii=False))
    for c in sorted(disabled):
        if not any(r_["combo"] == c for r_ in res):
            mods, _, key = c.rpartition(" + ")
            res.append({"combo": c, "mods": mods, "key": key, "desc": cache.get(c, ""), "dispatcher": "", "arg": "",
                        "locked": False, "repeat": False, "mouse": False, "submap": "",
                        "disabled": True, "custom": False})
    out({"ok": r.returncode == 0, "binds": res, "error": None if r.returncode == 0 else "hyprctl yanıt vermedi"})


def cmd_monitors(a):
    require_hypr()
    r = run(["hyprctl", "-j", "monitors", "all"], side_effect=False, timeout=5)
    try:
        mons = json.loads(r.stdout)
    except ValueError:
        mons = []
    out({"ok": bool(mons), "monitors": [{
        "name": m.get("name"), "description": m.get("description", ""),
        "mode": f"{m.get('width')}x{m.get('height')}@{round(m.get('refreshRate', 0))}",
        "scale": m.get("scale"), "vrr": m.get("vrr"), "dpms": m.get("dpmsStatus"),
        "modes": sorted({re.sub(r"\.\d+Hz$", "", md).replace("Hz", "") for md in m.get("availableModes", [])},
                        key=lambda s: [-int(n) for n in re.findall(r"\d+", s)]),
    } for m in mons]})


STORE_SYSTEM = re.compile(r"/nix/store/[0-9a-z]{32}-nixos-system-[A-Za-z0-9._+-]+")


def system_path(p):
    """Root'la çalıştırılacak yol yalnız bir NixOS sistem kapanışı olabilir.

    Kaynak kullanıcının yazabildiği ~/.local/state/kor/result bağı ya da nix build
    çıktısı; ikisi de başka bir şeye işaret ederse parola onu root'la koşturur."""
    return bool(p) and STORE_SYSTEM.fullmatch(p) is not None and os.path.isfile(os.path.join(p, "bin/switch-to-configuration"))


def cmd_terminal(a):
    """Yedek yol: parola penceresi (pkexec/polkit) çıkmazsa son inşayı kitty'de sudo ile etkinleştir."""
    require_hypr()
    path = ""  # rollback son inşaya bağlı değil
    if a.what != "rollback":
        link = STATE / "result"
        if not link.exists():
            die("önce inşa et (son inşa yok)")
        path = os.path.realpath(link)
        if not system_path(path):
            die(f"son inşa bir NixOS sistem yolu değil: {path}")
    q = shlex.quote(path or "önceki nesil")
    if a.what == "test":
        cmd = f"sudo {q}/bin/switch-to-configuration test"
    elif a.what in ("switch", "boot"):
        cmd = f"sudo nix-env -p /nix/var/nix/profiles/system --set {q} && sudo {q}/bin/switch-to-configuration {a.what}"
    elif a.what == "rollback":
        cmd = "sudo nix-env -p /nix/var/nix/profiles/system --rollback && sudo /nix/var/nix/profiles/system/bin/switch-to-configuration switch"
    else:
        die("test | switch | boot | rollback")
    # Değerler biçim dizgisine değil printf argümanına; rc komuttan hemen sonra alınır
    # (eskiden araya giren echo'nun kodu, yani hep 0 yazılıyordu).
    script = (f"printf '\\033[1;33mKor Merkezi\\033[0m — %s: %s\\n\\n' {shlex.quote(a.what)} {q}; {cmd}; rc=$?; "
              "echo; printf 'Bitti (çıkış kodu %s). Kapatmak için Enter.\\n' \"$rc\"; read _")
    spawn(["uwsm-app", "--", "kitty", "--title", f"Kor Merkezi · {a.what}", "sh", "-c", script])
    out({"ok": True, "path": path, "command": cmd, **({"dry": dry_log} if DRY else {})})


def cmd_copy_log(a):
    require_hypr()
    cur = ops_current() or read_json(OPS / "last.json") or {}
    name = a.name or cur.get("name")
    if not name:
        die("günlük yok")
    text = (OPS / f"{name}.log").read_text(errors="replace") if (OPS / f"{name}.log").exists() else ""
    if not DRY:
        try:
            subprocess.run(["wl-copy"], input=text, text=True, timeout=10, check=True)
        except (OSError, subprocess.SubprocessError) as e:
            die(f"wl-copy çalışmadı: {e}")
    out({"ok": True, "name": name, "bytes": len(text)})


def cmd_clients(a):
    require_hypr()
    r = run(["hyprctl", "-j", "clients"], side_effect=False, timeout=5)
    try:
        cl = json.loads(r.stdout)
    except ValueError:
        cl = []
    out({"ok": r.returncode == 0, "clients": [{
        "class": c.get("class", ""), "title": c.get("title", ""), "initialClass": c.get("initialClass", ""),
        "workspace": (c.get("workspace") or {}).get("name", ""), "floating": c.get("floating", False),
        "size": c.get("size", [0, 0]),
    } for c in cl if c.get("mapped", True)]})


def cmd_wallpapers(a):
    require_hypr()
    _, fields = load_schema()
    flat, _, _ = merged(fields, read_overrides())
    d = REPO / "lib/wallpapers"
    items = []
    for p in sorted(d.iterdir()):
        if p.suffix.lower() in (".jpg", ".jpeg", ".png", ".webp", ".svg"):
            prev = wallpaper_path(p.name) if p.suffix.lower() == ".svg" else p
            items.append({"name": p.name, "path": str(p), "preview": str(prev) if prev else "",
                          "sizeKiB": p.stat().st_size // 1024})
    out({"ok": True, "current": flat["theme.wallpaper"], "palette": flat["theme.palette"], "items": items})


def cmd_wallpaper_import(a):
    require_hypr()
    src = Path(a.path).expanduser()
    if not src.is_file() or src.suffix.lower() not in (".jpg", ".jpeg", ".png", ".webp", ".svg"):
        die("jpg/png/webp/svg dosyası gerekli")
    name = re.sub(r"[^A-Za-z0-9._-]+", "-", src.name).strip("-._").lower()
    # Kopyalamadan önce: şemadan geçmeyen ad (ör. "---.png" → "png") depoya girmesin.
    if not name or not full(rules()["wallpaper"]["pattern"], name):
        die(f"dosya adı duvar kağıdı kuralına uymuyor: {name!r}")
    dst = REPO / "lib/wallpapers" / name
    if dst.exists() and dst.resolve() != src.resolve():
        if dst.read_bytes() != src.read_bytes():
            die(f"lib/wallpapers'ta aynı adlı başka bir dosya var: {name}")
    if not DRY:
        try:
            if dst.resolve() != src.resolve():
                shutil.copy2(src, dst)
        except OSError as e:
            die(f"kopyalanamadı: {e}")
        run(["git", "-C", str(REPO), "add", "--", str(dst)], timeout=10)
    out({"ok": True, "name": name, **set_values({"theme.wallpaper": name})})


# ── paketler ─────────────────────────────────────────────────────────────────

def cmd_pkgsearch(a):
    require_hypr()
    q = a.query.strip()
    if len(q) < 2:
        die("en az 2 harf")
    r = run(["nix", "search", "nixpkgs", q, "--json"], side_effect=False, timeout=240)
    if r.returncode == 124:
        die("nix search zaman aşımına uğradı (ilk arama nixpkgs'i değerlendirir; tekrar dene)")
    if r.returncode != 0 and "no results" not in (r.stderr or ""):
        die("nix search başarısız", stderr=(r.stderr or "")[-300:])
    try:
        data = json.loads(r.stdout or "{}")
    except ValueError:
        die("nix search çıktısı okunamadı", stderr=r.stderr[-800:])
    items = []
    for attr, info in data.items():
        short = re.sub(r"^legacyPackages\.[^.]+\.", "", attr)
        score = 0 if short == q else 1 if short.startswith(q) else 2 if q in short else 3
        items.append({"attr": short, "pname": info.get("pname", ""), "version": info.get("version", ""),
                      "description": info.get("description", ""), "score": score})
    items.sort(key=lambda i: (i["score"], len(i["attr"]), i["attr"]))
    out({"ok": True, "query": q, "count": len(items), "items": items[:a.limit]})


def installed_packages():
    """Sistem + kullanıcı profilindeki paket adları (bilgi amaçlı)."""
    names = set()
    for prof in ("/run/current-system/sw", f"/etc/profiles/per-user/{os.environ.get('USER', 'zixar')}"):
        try:
            refs = sh(["nix-store", "-q", "--references", os.path.realpath(prof)], timeout=20).splitlines()
        except Exception:
            refs = []
        for r in refs:
            m = re.match(r"/nix/store/[a-z0-9]+-(.+?)(-\d[\w.+-]*)?$", r)
            if m:
                names.add(m.group(1))
    return sorted(names)


def cmd_installed(a):
    require_hypr()
    out({"ok": True, "packages": installed_packages()})


# ── git ──────────────────────────────────────────────────────────────────────

def git(*args, timeout=30):
    return run(["git", "-C", str(REPO), *args], side_effect=False, timeout=timeout)


def cmd_git(a):
    require_hypr()
    if a.what == "status":
        r = git("status", "--porcelain=v1")
        files = []
        for line in r.stdout.splitlines():
            files.append({"state": line[:2], "path": line[3:]})
        out({"ok": r.returncode == 0, "branch": git("branch", "--show-current").stdout.strip(),
             "files": files, "head": git("log", "-1", "--format=%h %s (%cr)").stdout.strip()})
    elif a.what == "diff":
        args = ["diff", "--stat"] if a.stat else ["diff"]
        if a.path:
            args += ["--", a.path]
        r = git(*args)
        out({"ok": r.returncode == 0, "diff": r.stdout[-200000:]})
    elif a.what == "log":
        r = git("log", "-n", str(a.n), "--format=%h\x1f%s\x1f%an\x1f%cr")
        out({"ok": r.returncode == 0, "log": [dict(zip(("hash", "subject", "author", "when"), l.split("\x1f")))
                                            for l in r.stdout.splitlines()]})
    elif a.what == "commit":
        if not a.message:
            die("commit mesajı gerekli (-m)")
        msg = a.message
        if DRY:
            dry_log.append(f"git commit -m {msg!r}")
            out({"ok": True, "dry": dry_log})
            return
        if a.all:
            r = git("commit", "-a", "-m", msg)
        else:
            rel = os.path.relpath(SETTINGS, REPO)
            r = git("commit", "-m", msg, "--", rel)
        out({"ok": r.returncode == 0, "output": (r.stdout + r.stderr).strip()[-4000:]})


# ── ops: doğrula / inşa / test / uygula ──────────────────────────────────────
# `ops start <ad>` işi geçici bir systemd kullanıcı birimine verir: GUI kapansa da sürer,
# yeniden açılınca günlüğü (~/.local/state/kor/ops/<ad>.log) kaldığı yerden izler.
# Günlükte '@@' ile başlayan satırlar yapılandırılmış: @@STEP metin, @@PROG {json}, @@DONE {json}.

OPS_NAMES = {
    "eval": "Değerlendir (eval)",
    "lint": "Lint (statix + deadnix)",
    "verify": "Tam doğrulama (verify-context)",
    "build": "İnşa et",
    "test": "Test et (geçici etkinleştir)",
    "switch": "Uygula (kalıcı)",
    "boot": "Sonraki açılışa ayarla",
    "rollback": "Önceki nesle dön",
    "update": "Flake girdilerini güncelle",
    "gc": "Çöp topla",
}
PRIV = {"test", "switch", "boot", "rollback", "gc"}


def ops_current():
    cur = read_json(OPS / "current.json")
    if not cur:
        return None
    if DRY:
        return cur
    if sh(["systemctl", "--user", "is-active", cur.get("unit", "")]) in ("active", "activating"):
        return cur
    return None


def cmd_ops(a):
    require_hypr()
    OPS.mkdir(parents=True, exist_ok=True)
    if a.what == "list":
        out({"ok": True, "ops": [{"id": k, "label": v, "privileged": k in PRIV} for k, v in OPS_NAMES.items()]})
    elif a.what == "status":
        hist = []
        try:
            hist = [json.loads(l) for l in (OPS / "history.jsonl").read_text().splitlines()[-30:]]
        except (OSError, ValueError):
            pass
        out({"ok": True, "running": ops_current(), "last": read_json(OPS / "last.json"),
             "lastBuild": read_json(OPS / "build.json"), "history": hist[::-1], "logDir": str(OPS)})
    elif a.what == "start":
        if a.name not in OPS_NAMES:
            die(f"bilinmeyen iş: {a.name}")
        # Kontrol + başlatma tek kilitte: iki tık (ya da GUI + elle korctl) iki iş açmasın.
        lockf = open(OPS / ".start.lock", "w")
        fcntl.flock(lockf, fcntl.LOCK_EX)
        cur = ops_current()
        if cur:
            die(f"zaten çalışıyor: {cur['name']}", running=cur)
        unit = f"kor-op-{a.name}-{int(time.time())}"
        log = OPS / f"{a.name}.log"
        log.write_text("")
        argv = ["systemd-run", "--user", f"--unit={unit}", "--collect", "--quiet",
                f"--description=Kor Merkezi: {OPS_NAMES[a.name]}",
                "--setenv=KOR_REPO=" + str(REPO), "--setenv=PATH=" + os.environ.get("PATH", ""),
                *[f"--setenv={k}={v}" for k, v in os.environ.items() if k.startswith("KOR_") and k not in ("KOR_REPO", "KOR_DRY")],
                f"--property=StandardOutput=append:{log}", f"--property=StandardError=append:{log}",
                "--property=Nice=5", "--property=IOSchedulingClass=idle",
                sys.executable, os.path.abspath(__file__), "ops", "run", a.name]
        if DRY:
            argv = ["true"]
        r = run(argv, side_effect=False, timeout=15)
        cur = {"name": a.name, "label": OPS_NAMES[a.name], "unit": unit, "log": str(log),
               "started": int(time.time())}
        atomic_write(OPS / "current.json", json.dumps(cur))
        out({"ok": r.returncode == 0, "running": cur, "error": r.stderr.strip() or None})
    elif a.what == "cancel":
        cur = ops_current()
        if not cur:
            out({"ok": True, "running": None})
            return
        run(["systemctl", "--user", "stop", cur["unit"]], timeout=15)
        finish(cur["name"], False, {"cancelled": True}, started=cur.get("started"))
        out({"ok": True, "cancelled": cur["name"]})
    elif a.what == "run":
        op_run(a.name)


def emit(kind, payload=None):
    if payload is None:
        print(f"@@{kind}", flush=True)
    elif isinstance(payload, str):
        print(f"@@{kind} {payload}", flush=True)
    else:
        print(f"@@{kind} {json.dumps(payload, ensure_ascii=False)}", flush=True)


def finish(name, ok, extra=None, started=None):
    rec = {"name": name, "label": OPS_NAMES.get(name, name), "ok": ok,
           "finished": int(time.time()), "started": started, **(extra or {})}
    atomic_write(OPS / "last.json", json.dumps(rec, ensure_ascii=False))
    with open(OPS / "history.jsonl", "a") as h:
        h.write(json.dumps(rec, ensure_ascii=False) + "\n")
    return rec


def stream(argv, cwd=None, env=None):
    """Komutu satır satır günlüğe akıt; dönüş kodu."""
    print("$ " + shlex.join(argv), flush=True)
    try:
        p = subprocess.Popen(argv, cwd=cwd, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                             text=True, bufsize=1)
    except FileNotFoundError as e:
        print(str(e), flush=True)
        return 127
    for line in p.stdout:
        print(line.rstrip("\n"), flush=True)
    return p.wait()


def nix_build(out_link):
    """nix build --log-format internal-json: ilerlemeyi @@PROG, derleme günlüğünü düz satır olarak yaz."""
    argv = ["nix", "build", f"{REPO}#{FLAKE_ATTR}.config.system.build.toplevel",
            "--out-link", str(out_link), "--log-format", "internal-json", "-v", "--print-out-paths"]
    print("$ " + shlex.join(argv), flush=True)
    p = subprocess.Popen(argv, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, bufsize=1)
    acts = {}
    prog = {"builds": [0, 0, 0], "downloads": [0, 0, 0], "current": "", "phase": ""}
    last_emit = 0
    errors = []
    for line in p.stderr:
        if not line.startswith("@nix "):
            print(line.rstrip(), flush=True)
            continue
        try:
            m = json.loads(line[5:])
        except ValueError:
            continue
        act = m.get("action")
        if act == "start":
            acts[m["id"]] = m.get("type")
            t = m.get("type")
            if t == 105 and m.get("text"):
                prog["current"] = m["text"]
                print("▸ " + m["text"], flush=True)
            elif t == 108 and m.get("text"):
                prog["current"] = m["text"]
        elif act == "result":
            t, f = m.get("type"), m.get("fields", [])
            at = acts.get(m.get("id"))
            if t == 101 and f:  # derleme günlüğü
                print(str(f[0]), flush=True)
            elif t == 104 and f:
                prog["phase"] = str(f[0])
            elif t == 105 and len(f) >= 3:  # ilerleme: done, expected, running, failed
                if at == 104:
                    prog["builds"] = f[:3]
                elif at in (101, 103, 100):
                    prog["downloads"] = f[:3]
        elif act == "msg":
            lvl, msg = m.get("level", 3), m.get("msg", "")
            if lvl <= 1:
                errors.append(re.sub(r"\x1b\[[0-9;]*m", "", msg))
            if lvl <= 3 and msg:
                print(re.sub(r"\x1b\[[0-9;]*m", "", msg), flush=True)
        if time.time() - last_emit > 0.4:
            emit("PROG", prog)
            last_emit = time.time()
    rc = p.wait()
    emit("PROG", prog)
    path = (p.stdout.read() or "").strip().splitlines()
    return rc, (path[-1] if path else ""), errors


def closure_diff(new):
    r = run(["nix", "store", "diff-closures", "/run/current-system", new], side_effect=False, timeout=120)
    lines = [re.sub(r"\x1b\[[0-9;]*m", "", l) for l in r.stdout.splitlines()]
    size = 0.0
    unit = {"KiB": 1 / 1024, "MiB": 1.0, "GiB": 1024.0}
    for l in lines:
        # Nix büyümeyi işaretsiz, küçülmeyi '-' ile yazar (yeni paket satırları da işaretsiz).
        m = re.search(r"([+-]?\d+(?:\.\d+)?) (KiB|MiB|GiB)", l)
        if m:
            size += float(m.group(1)) * unit[m.group(2)]
    return {"changes": len(lines), "lines": lines[:400], "deltaMiB": round(size, 1)}


def pkexec(script, *args):
    sh_ = "/run/current-system/sw/bin/bash"
    return stream(["pkexec", sh_, "-c", script, "kor", *args])


def gc_user_argv(flat):
    """Kullanıcı profilleri aynı eşiği kullanır: nix.gc.keepSince (varsayılan + override)."""
    return ["nix-collect-garbage", "--delete-older-than", flat["nix.gc.keepSince"]]


def op_run(name):
    if DRY:
        out({"ok": True, "dry": [f"ops run {name}"]})
        return
    started = int(time.time())
    print(f"── {OPS_NAMES.get(name, name)} — {dt.datetime.now():%Y-%m-%d %H:%M:%S}", flush=True)
    extra, ok = {}, False
    try:
        if name == "eval":
            emit("STEP", "Sistem değerlendiriliyor")
            rc = stream(["nix", "eval", "--raw", f"{REPO}#{FLAKE_ATTR}.config.system.build.toplevel.drvPath"])
            emit("STEP", "Home Manager değerlendiriliyor")
            rc2 = stream(["nix", "eval", "--raw",
                          f"{REPO}#{FLAKE_ATTR}.config.home-manager.users.zixar.home.activationPackage.drvPath"])
            print("", flush=True)
            ok = rc == 0 and rc2 == 0
        elif name == "lint":
            emit("STEP", "statix")
            rc = stream(["statix", "check", str(REPO)], cwd=str(REPO))  # statix.toml cwd'den okunur
            emit("STEP", "deadnix")
            # verify-context.sh ile aynı tek istisna: üretilmiş donanım dosyası.
            rc2 = stream(["deadnix", "--fail", "--exclude", str(REPO / "hardware-configuration.nix"), "--", str(REPO)])
            ok = rc == 0 and rc2 == 0
        elif name == "verify":
            emit("STEP", "verify-context.sh")
            ok = stream(["bash", str(REPO / "scripts/verify-context.sh")], cwd=str(REPO)) == 0
        elif name in ("build", "test", "switch", "boot"):
            emit("STEP", "İnşa ediliyor")
            link = STATE / "result"
            rc, path, errs = nix_build(link)
            if rc != 0:
                extra["errors"] = errs[-5:]
                raise SystemExit
            if not system_path(path):
                # Aşağıda bu yol pkexec ile root'la koşar: beklenmedik çıktıya güvenme.
                extra["errors"] = [f"nix build beklenmedik çıktı verdi: {path!r}"]
                print(extra["errors"][0], flush=True)
                raise SystemExit
            emit("STEP", "Kapanış farkı hesaplanıyor")
            diff = closure_diff(path)
            print("\n".join(diff["lines"][:120]), flush=True)
            snap = state_obj()
            build = {"path": path, "time": int(time.time()), "diff": {k: diff[k] for k in ("changes", "deltaMiB")},
                     "pending": snap["pending"], "same": os.path.realpath("/run/current-system") == path}
            atomic_write(OPS / "build.json", json.dumps(build, ensure_ascii=False))
            extra["build"] = build
            ok = True
            if name != "build":
                if build["same"] and name == "test":
                    print("Yeni nesil etkin olanla aynı; etkinleştirme yine de çalışıyor.", flush=True)
                emit("STEP", {"test": "Geçici etkinleştiriliyor (parola sorulacak)",
                              "switch": "Kalıcı uygulanıyor (parola sorulacak)",
                              "boot": "Önyükleme girdisi yazılıyor (parola sorulacak)"}[name])
                if name == "test":
                    rc = pkexec('"$1/bin/switch-to-configuration" test', path)
                else:
                    rc = pkexec('/run/current-system/sw/bin/nix-env -p /nix/var/nix/profiles/system --set "$1" '
                                '&& "$1/bin/switch-to-configuration" "$2"', path, name)
                ok = rc == 0
                if rc in (126, 127):
                    extra["auth"] = "yetki verilmedi ya da parola penceresi kapatıldı"
                if ok and name in ("test", "switch"):
                    # HM Hyprland'i kendisi yeniden yüklemez (paket null): yeni Lua/renk/kısayol
                    # hemen gelsin; kitty de yeni user.conf'u okusun.
                    emit("STEP", "Oturum yenileniyor (hyprctl reload, kitty)")
                    stream(["hyprctl", "reload"])
                    run(["pkill", "-USR1", "-x", "kitty"], timeout=5)
        elif name == "rollback":
            emit("STEP", "Önceki nesle dönülüyor (parola sorulacak)")
            ok = pkexec('/run/current-system/sw/bin/nix-env -p /nix/var/nix/profiles/system --rollback '
                        '&& /nix/var/nix/profiles/system/bin/switch-to-configuration switch') == 0
        elif name == "update":
            before = flake_inputs()
            emit("STEP", "nix flake update")
            ok = stream(["nix", "flake", "update", "--flake", str(REPO)]) == 0
            after = {i["name"]: i for i in flake_inputs()}
            changed = [{"name": i["name"], "from": i["rev"], "to": after.get(i["name"], {}).get("rev", ""),
                        "date": after.get(i["name"], {}).get("date", "")}
                       for i in before if after.get(i["name"], {}).get("rev") != i["rev"]]
            for c in changed:
                print(f"  {c['name']}: {c['from']} → {c['to']} ({c['date']})", flush=True)
            extra["changed"] = changed
        elif name == "gc":
            _, fields = load_schema()
            flat, _, _ = merged(fields, read_overrides())
            emit("STEP", "Kullanıcı profilleri")
            stream(gc_user_argv(flat))
            emit("STEP", "Sistem nesilleri ve depo (parola sorulacak)")
            ok = pkexec('/run/current-system/sw/bin/nh clean all --keep-since "$1" --keep "$2"',
                        flat["nix.gc.keepSince"], str(flat["nix.gc.keep"])) == 0
        else:
            print(f"bilinmeyen iş: {name}", flush=True)
    except SystemExit:
        ok = False
    except Exception as e:  # günlüğe düşsün, birim sessiz ölmesin
        print(f"HATA: {e!r}", flush=True)
        ok = False
    rec = finish(name, ok, extra, started=started)
    emit("DONE", rec)
    # GUI kapalıyken de duyulsun (gece rahatsız etme açıkken bildirim geçmişe düşer).
    took = int(time.time()) - started
    run(["notify-send", "-a", "Kor Merkezi", "-i", os.environ.get("KOR_ICON", "kor-center"), "-u", "normal" if ok else "critical",
         f"{OPS_NAMES.get(name, name)} {'tamamlandı' if ok else 'başarısız'}",
         f"{took // 60} dk {took % 60} sn" + ("" if ok else " · ayrıntı: Kor Merkezi → İnşa ve test")], timeout=5)
    try:
        (OPS / "current.json").unlink()
    except OSError:
        pass
    sys.exit(0 if ok else 1)


# ── giriş ────────────────────────────────────────────────────────────────────

def main():
    ap = argparse.ArgumentParser(prog="korctl", description="Kor Merkezi arka ucu")
    sp = ap.add_subparsers(dest="cmd", required=True)

    sp.add_parser("state").set_defaults(fn=cmd_state)
    sp.add_parser("schema").set_defaults(fn=cmd_schema)
    sp.add_parser("doctor").set_defaults(fn=cmd_doctor)
    p = sp.add_parser("get"); p.add_argument("key"); p.set_defaults(fn=cmd_get)
    p = sp.add_parser("set"); p.add_argument("key"); p.add_argument("value")
    p.add_argument("--no-apply", action="store_true"); p.set_defaults(fn=cmd_set)
    p = sp.add_parser("set-many"); p.add_argument("json"); p.add_argument("--no-apply", action="store_true")
    p.set_defaults(fn=cmd_set_many)
    p = sp.add_parser("reset"); p.add_argument("key", nargs="?"); p.add_argument("--all", action="store_true")
    p.add_argument("--page"); p.add_argument("--no-apply", action="store_true"); p.set_defaults(fn=cmd_reset)
    p = sp.add_parser("revert"); p.add_argument("key", nargs="?"); p.add_argument("--no-apply", action="store_true")
    p.set_defaults(fn=cmd_revert)

    sp.add_parser("sys").set_defaults(fn=cmd_sys)
    sp.add_parser("gens").set_defaults(fn=cmd_gens)
    sp.add_parser("binds").set_defaults(fn=cmd_binds)
    sp.add_parser("monitors").set_defaults(fn=cmd_monitors)
    sp.add_parser("wallpapers").set_defaults(fn=cmd_wallpapers)
    sp.add_parser("clients").set_defaults(fn=cmd_clients)
    p = sp.add_parser("copy-log"); p.add_argument("name", nargs="?"); p.set_defaults(fn=cmd_copy_log)
    p = sp.add_parser("terminal"); p.add_argument("what", choices=["test", "switch", "boot", "rollback"]); p.set_defaults(fn=cmd_terminal)
    p = sp.add_parser("wallpaper-import"); p.add_argument("path"); p.set_defaults(fn=cmd_wallpaper_import)
    p = sp.add_parser("pkgsearch"); p.add_argument("query"); p.add_argument("--limit", type=int, default=60)
    p.set_defaults(fn=cmd_pkgsearch)
    sp.add_parser("installed").set_defaults(fn=cmd_installed)
    p = sp.add_parser("awake"); p.add_argument("what", choices=["on", "off", "status"]); p.set_defaults(fn=cmd_awake)
    p = sp.add_parser("night"); p.add_argument("what", choices=["on", "off", "status"]); p.set_defaults(fn=cmd_night)
    p = sp.add_parser("travel"); p.add_argument("what", choices=["on", "off", "status"]); p.set_defaults(fn=cmd_travel)
    p = sp.add_parser("fan"); p.add_argument("what", choices=["cycle", "status", "set"]); p.add_argument("mode", nargs="?"); p.set_defaults(fn=cmd_fan)

    p = sp.add_parser("git"); p.add_argument("what", choices=["status", "diff", "log", "commit"])
    p.add_argument("path", nargs="?"); p.add_argument("--stat", action="store_true")
    p.add_argument("-n", type=int, default=20); p.add_argument("-m", "--message")
    p.add_argument("--all", action="store_true"); p.set_defaults(fn=cmd_git)

    p = sp.add_parser("ops"); p.add_argument("what", choices=["list", "status", "start", "cancel", "run"])
    p.add_argument("name", nargs="?"); p.set_defaults(fn=cmd_ops)

    a = ap.parse_args()
    a.fn(a)


if __name__ == "__main__":
    main()

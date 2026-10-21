"""mfgctl — oyunlarda DLSS 4.5 MFG'yi açmak için oyun klasörüne dokunan işler (lib/mfg.nix).

Hedef (TARGET): Steam AppID, oyun klasörü ya da .exe yolu.

  mfgctl status TARGET
      Streamline sürümü, yedek, OptiScaler kurulumu, prefix'teki DLSS DLL'leri.
  mfgctl sl-upgrade TARGET [--min 2.7] [--force]
      Oyunun sl.*.dll'lerini resmî Streamline SDK'sıyla değiştirir (yedek: .mfg-sl-backup/<sürüm>/).
      Varsayılan: yalnız sürüm --min'in altındaysa (MFG Streamline 2.7 ile geldi; dinamik MFG 2.11).
      Steam doğrulaması/güncellemesi eskisini geri koyar → gamerun her açılışta yeniden bakar.
  mfgctl sl-restore TARGET
  Anti-cheat kapısı: oyun dizininde EasyAntiCheat / BattlEye / Vanguard / XIGNCODE / GameGuard /
      PunkBuster / Ricochet vb. imzası varsa sl-upgrade ve opti install REDDEDİLİR (DLL değiştirmek
      ban sebebi olabilir). Yalnız elle, açık bayrakla geçilir: --allow-anticheat. gamerun'ın
      otomatik sl-upgrade'i bayrağı ASLA vermez. Sürümü okunamayan sl.interposer.dll de yükseltilmez.
  mfgctl opti install TARGET [--fg 2..6|dyn] [--input auto|upscaler|fsrfg|dlssg] [--exe-dir DIR]
      OptiScaler fork'unu (FGOutput=dlssg) exe'nin yanına dxgi.dll olarak kurar; FG çıkışı NVIDIA'nın
      kendi DLSS-G'si (Streamline SDK'dan OptiScaler/streamline/). Oyunda temporal upscaler (DLSS /
      FSR2+ / XeSS) AÇIK olmalı: OptiScaler o girdinin derinlik + hareket vektörünü FG'ye verir.
      Oyun içi menü: Insert. gamerun kurulumu görüp WINEDLLOVERRIDES=dxgi=n,b ekler.
      --fg game  → OptiScaler FG'ye dokunmaz (oyunun kendi DLSS-G'si + gamerun GR_MFG çalışır).
      --nr [ölçek] → DLSS 5 (NR) OptiScaler içinde, upscale'den ÖNCE (RunBeforeSR): oyunun kendi derinlik +
                 hareket vektörüyle, yalnız gerçek karede; FG ara kareleri işlenmez. Model DLL'i
                 ~/.local/share/dlssnr/binaries/nvngx_dlssnr.dll'den kopyalanır. ölçek = WorkingScale (vars. 0.5).
  mfgctl opti set TARGET Bölüm.Anahtar=değer ...     (ör. DLSSG.InterpolationCount=3)
  mfgctl opti remove TARGET
  mfgctl opti fg TARGET 2..6|dyn [--target-fps N]   (gamerun GR_MFG bunu çağırır)
  mfgctl opti active EXE      (gamerun için) kuruluysa çıkış 0
"""

import json
import os
import re
import shutil
import sys
from pathlib import Path

STREAMLINE = Path("@STREAMLINE@")
OPTISCALER = Path("@OPTISCALER@")

SL_BACKUP = ".mfg-sl-backup"
SL_STATE = ".mfg-sl-state.json"
OPTI_MARK = ".mfg-optiscaler.json"
# OptiScaler'ın kendi FG çıkışı için gereken Streamline alt kümesi (fork belgesi: DLSS-FRAME-GENERATION.md).
OPTI_SL = ["sl.interposer.dll", "sl.common.dll", "sl.dlss_g.dll", "sl.reflex.dll", "sl.pcl.dll", "nvngx_dlssg.dll"]
JUNK_EXE = re.compile(r"unins|crash|redist|setup|vc_?redist|dxsetup|easyanticheat|start_protected|"
                      r"launcher|prereq|ue4prereq|dotnet|cefprocess|helper|report", re.I)

# Anti-cheat imzaları. Dizin adı (küçük harf) tam eşleşir; dosya adı kalıba uyar.
# EOSSDK bilerek yok: Epic Online Services çevrimiçi/overlay için de kullanılır, tek başına AC değildir.
AC_DIRS = {"easyanticheat", "easyanticheat_eos", "battleye", "vgk", "vanguard", "xigncode", "xigncode3",
           "gameguard", "nprotect", "punkbuster", "eaanticheat", "anticheat", "equ8", "ricochet"}
AC_FILE = re.compile(r"^(easyanticheat.*\.(exe|dll|sys)|start_protected_game\.exe|beservice.*\.exe|"
                     r"beclient.*\.dll|battleye.*\.(exe|dll)|vgc\.exe|vgk\.sys|xigncode.*|gameguard.*|"
                     r"npggnt.*|pnkbstr[ab]\.exe|eaanticheat.*|equ8_.*|ricochet.*|atvi-anticheat.*)$", re.I)


def say(*a):
    print("mfgctl:", *a, file=sys.stderr)


def die(*a):
    say(*a)
    sys.exit(1)


# ---------- hedef çözümleme ----------

def steam_libraries():
    root = Path.home() / ".local/share/Steam"
    libs = [root / "steamapps"]
    vdf = root / "steamapps/libraryfolders.vdf"
    if vdf.exists():
        for m in re.finditer(r'"path"\s+"([^"]+)"', vdf.read_text(errors="ignore")):
            p = Path(m.group(1)) / "steamapps"
            if p not in libs:
                libs.append(p)
    return libs


def appid_dir(appid):
    for lib in steam_libraries():
        acf = lib / f"appmanifest_{appid}.acf"
        if acf.exists():
            m = re.search(r'"installdir"\s+"([^"]+)"', acf.read_text(errors="ignore"))
            if m:
                return lib / "common" / m.group(1)
    return None


def game_root(p):
    """steamapps/common/<oyun> kökü; Steam dışıysa verilen klasör."""
    p = p.resolve()
    parts = p.parts
    for i in range(len(parts) - 1):
        if parts[i] == "steamapps" and parts[i + 1] == "common" and i + 2 < len(parts):
            return Path(*parts[: i + 3])
    return p if p.is_dir() else p.parent


def resolve(target):
    if re.fullmatch(r"\d+", target):
        d = appid_dir(target)
        if not d or not d.is_dir():
            die(f"AppID {target} kurulu değil")
        return d
    p = Path(target).expanduser()
    if not p.exists():
        die(f"yok: {p}")
    return p


def walk(root, depth=6):
    root = Path(root)
    base = len(root.parts)
    for dp, dns, fns in os.walk(root):
        if len(Path(dp).parts) - base >= depth:
            dns[:] = []
        # yedekler (bizimki ve elle alınanlar: sl-2.4-yedek) ve OptiScaler'ın kendi Streamline'ı sayılmaz
        dns[:] = [d for d in dns if d != "OptiScaler" and not re.search(r"yedek|backup|\.mfg-", d, re.I)]
        yield Path(dp), fns


def anticheat_hits(root):
    """Oyun kökünde anti-cheat izleri: dizin/dosya imzası + Steam appmanifest metni.
    walk() yedek ve OptiScaler dizinlerini atlar (kendi eklediklerimiz iz sayılmaz)."""
    hits = []
    base = Path(root)
    for dp, fns in walk(base):
        for d in os.listdir(dp):
            if d.lower() in AC_DIRS and (dp / d).is_dir():
                hits.append(str((dp / d).relative_to(base)))
        for f in fns:
            if AC_FILE.match(f):
                hits.append(str((dp / f).relative_to(base)))
    if base.parent.name == "common":
        for a in base.parent.parent.glob("appmanifest_*.acf"):
            t = a.read_text(errors="ignore")
            m = re.search(r'"installdir"\s+"([^"]+)"', t)
            if m and m.group(1) == base.name:
                for k in ("EasyAntiCheat", "BattlEye", "Vanguard"):
                    if k.lower() in t.lower():
                        hits.append(f"{a.name}: {k}")
    return hits[:8]


def ac_gate(root, allow):
    """Anti-cheat izi varsa durdur (allow=True ise yalnız uyar). Dönüş: True = devam."""
    hits = anticheat_hits(root)
    if not hits:
        return True
    say(f"{root.name}: anti-cheat izi: {', '.join(hits)}")
    if allow:
        say("UYARI: --allow-anticheat verildi — DLL değişikliği ban riski taşır, sorumluluk sende")
        return True
    say("REDDEDİLDİ: korumalı oyunda sl.*.dll / dxgi.dll değişikliği ban sebebi olabilir "
        "(zorlamak için elle --allow-anticheat)")
    return False


def main_exe_dir(root):
    """OptiScaler'ın gideceği klasör: asıl oyun exe'sinin yanı (UE: *-Shipping.exe)."""
    exes = []
    for dp, fns in walk(root):
        for f in fns:
            if f.lower().endswith(".exe") and not JUNK_EXE.search(f):
                try:
                    exes.append((dp / f, (dp / f).stat().st_size))
                except OSError:
                    pass
    if not exes:
        die(f"{root} altında oyun exe'si bulunamadı (--exe-dir ver)")
    ship = [e for e in exes if e[0].name.lower().endswith("shipping.exe")]
    pick = max(ship or exes, key=lambda e: e[1])[0]
    return pick.parent


# ---------- PE sürümü (VS_FIXEDFILEINFO) ----------

def pe_version(path):
    try:
        data = Path(path).read_bytes()
    except OSError:
        return None
    i = data.find(b"\xbd\x04\xef\xfe\x00\x00\x01\x00")    # imza + dwStrucVersion 1.0
    if i < 0 or i + 16 > len(data):
        return None
    ms = int.from_bytes(data[i + 8:i + 12], "little")
    ls = int.from_bytes(data[i + 12:i + 16], "little")
    return (ms >> 16, ms & 0xFFFF, ls >> 16, ls & 0xFFFF)


def vstr(v):
    return ".".join(map(str, v)) if v else "?"


def parse_v(s):
    return tuple(int(x) for x in s.split(".")) + (0,) * (4 - len(s.split(".")))


def copy(src, dst):
    dst.parent.mkdir(parents=True, exist_ok=True)
    if dst.is_symlink() or dst.exists():
        dst.unlink()
    shutil.copyfile(src, dst)
    dst.chmod(0o644)          # store'dan gelen 0444 → Steam/kaldırma silebilsin


# ---------- Streamline yükseltme ----------

def sl_dirs(root):
    return sorted({dp for dp, fns in walk(root) if "sl.interposer.dll" in [f.lower() for f in fns]})


def sl_upgrade(target, minv="2.7", force=False, allow_ac=False):
    root = game_root(resolve(target))
    new = pe_version(STREAMLINE / "sl.interposer.dll")
    dirs = sl_dirs(root)
    if not dirs:
        say(f"{root.name}: Streamline yok (oyun DLSS-FG kullanmıyor) — opti install yolu")
        return 0
    if not ac_gate(root, allow_ac):
        return 3
    rc = 0
    for d in dirs:
        cur = pe_version(d / "sl.interposer.dll")
        if cur is None:
            # Sürüm okunamadı: --min denetimi yapılamaz, koşulsuz yükseltme + "?" adlı yedek olurdu → dokunma.
            say(f"{d.relative_to(root.parent)}: sl.interposer.dll sürümü okunamadı — yükseltme REDDEDİLDİ")
            rc = 1
            continue
        if cur and cur >= new:
            say(f"{d.relative_to(root.parent)}: Streamline {vstr(cur)} ≥ {vstr(new)}, dokunulmadı")
            continue
        if cur and not force and cur >= parse_v(minv):
            say(f"{d.relative_to(root.parent)}: Streamline {vstr(cur)} ≥ {minv} (MFG destekli), dokunulmadı")
            continue
        bk = d / SL_BACKUP / vstr(cur)
        game_sl = [f for f in os.listdir(d) if f.lower().startswith("sl.") and f.lower().endswith(".dll")]
        if not bk.exists():
            bk.mkdir(parents=True)
            for f in game_sl:
                shutil.copy2(d / f, bk / f)
        added = []
        names = {f.lower(): f for f in game_sl}
        for f in sorted(os.listdir(STREAMLINE)):
            if not (f.startswith("sl.") and f.endswith(".dll")):
                continue
            if f in names or f == "sl.common.dll":      # SL2 çekirdeği hep gerekir
                if f not in names:
                    added.append(f)
                copy(STREAMLINE / f, d / names.get(f, f))
        (d / SL_STATE).write_text(json.dumps({"from": vstr(cur), "to": vstr(new), "added": added}))
        say(f"{d.relative_to(root.parent)}: Streamline {vstr(cur)} → {vstr(new)} (yedek: {SL_BACKUP}/{vstr(cur)})")
    return rc


def sl_restore(target):
    root = game_root(resolve(target))
    for d in sl_dirs(root):
        st = d / SL_STATE
        if not st.exists():
            continue
        s = json.loads(st.read_text())
        bk = d / SL_BACKUP / s["from"]
        for f in os.listdir(bk):
            copy(bk / f, d / f)
        for f in s.get("added", []):
            (d / f).unlink(missing_ok=True)
        st.unlink()
        say(f"{d.relative_to(root.parent)}: Streamline {s['from']} geri yüklendi")
    return 0


# ---------- OptiScaler ----------

def ini_set(path, pairs):
    lines = path.read_text(encoding="utf-8", errors="replace").splitlines()
    for sec, key, val in pairs:
        start = next((i for i, l in enumerate(lines) if l.strip() == f"[{sec}]"), None)
        if start is None:
            lines += ["", f"[{sec}]", f"{key}={val}"]
            continue
        end = next((i for i in range(start + 1, len(lines)) if lines[i].startswith("[")), len(lines))
        for i in range(start + 1, end):
            if re.match(rf"\s*{re.escape(key)}\s*=", lines[i]):
                lines[i] = f"{key}={val}"
                break
        else:
            lines.insert(start + 1, f"{key}={val}")
    path.write_text("\n".join(lines) + "\n", encoding="utf-8")


def fg_pairs(fg, target_fps=None):
    if fg == "dyn":
        p = [("DLSSG", "ForceDMFG", "true"), ("DLSSG", "InterpolationCount", "auto")]
        if target_fps:
            p.append(("DLSSG", "FramerateTargetDMFG", str(target_fps)))
        return p
    n = int(fg)
    if not 2 <= n <= 6:
        die("--fg 2..6 ya da dyn")
    return [("DLSSG", "ForceDMFG", "false"), ("DLSSG", "InterpolationCount", str(n - 1))]


def find_opti(root):
    for dp, fns in walk(root):
        if OPTI_MARK in fns:
            return dp
    return None


NR_DLL = Path.home() / ".local/share/dlssnr/binaries/nvngx_dlssnr.dll"


def opti_install(target, fg="2", inp="auto", exe_dir=None, target_fps=None, nr=None, allow_ac=False):
    root = game_root(resolve(target))
    if not ac_gate(root, allow_ac):
        return 3
    e = Path(exe_dir).resolve() if exe_dir else main_exe_dir(root)
    old = find_opti(root)
    if old and old != e:
        die(f"zaten kurulu: {old} (önce opti remove)")
    proxy = e / "dxgi.dll"
    if proxy.exists() and not (e / OPTI_MARK).exists():
        die(f"{proxy} başka bir moda ait — dokunulmadı")
    lower = {f.lower() for _, fns in walk(root) for f in fns}
    if nr is not None and not NR_DLL.exists():
        die(f"--nr: {NR_DLL} yok (dlssnr-helper import-binaries <klasör>)")
    if fg == "game":
        inp = "nofg"
    elif inp == "auto":
        if "sl.dlss_g.dll" in lower:
            say("UYARI: oyunun kendi DLSS-FG'si var; MFG için opti gerekmez (gamerun GR_MFG + sl-upgrade).")
            say("        Yine de kuruluyor: FGInput=dlssg (oyunun DLSSG'si OptiScaler'ın Streamline'ından geçer).")
            inp = "dlssg"
        elif any(re.match(r"(amd_fidelityfx_(dx12|framegeneration_dx12)|ffx_frameinterpolation|ffx_fsr3).*\.dll", f) for f in lower):
            inp = "upscaler"   # FSR3-FG'li oyunlarda fsrfg denenebilir: --input fsrfg
        else:
            inp = "upscaler"
    files = ["dxgi.dll", "OptiScaler.ini"]
    copy(OPTISCALER / "OptiScaler.dll", proxy)
    for dp, _, fns in os.walk(OPTISCALER / "OptiScaler"):
        for f in fns:
            s = Path(dp) / f
            rel = s.relative_to(OPTISCALER)
            copy(s, e / rel)
            files.append(str(rel))
    if fg != "game":
        for f in OPTI_SL + [x for x in os.listdir(STREAMLINE) if x.endswith((".txt", ".md"))]:
            copy(STREAMLINE / f, e / "OptiScaler/streamline" / f)
            files.append(f"OptiScaler/streamline/{f}")
    if nr is not None:
        copy(NR_DLL, e / "nvngx_dlssnr.dll")
        files.append("nvngx_dlssnr.dll")
    ini = e / "OptiScaler.ini"
    if not ini.exists():
        copy(OPTISCALER / "OptiScaler.ini", ini)
    if fg == "game":
        pairs = [("FrameGen", "Enabled", "false"), ("FrameGen", "FGInput", "nofg"), ("FrameGen", "FGOutput", "nofg")]
    else:
        pairs = [("FrameGen", "Enabled", "true"), ("FrameGen", "External", "false"), ("FrameGen", "FGInput", inp),
                 ("FrameGen", "FGOutput", "dlssg"), ("FrameGen", "FGNvngxReplacement", "None")] + fg_pairs(fg, target_fps)
    if nr is not None:
        # Style=1 (Natural): KCD'de sıcak ışık, Default/Cinematic gri-soluk (17 Eki, dlssnr katmanı).
        pairs += [("DlssNr", "Enabled", "true"), ("DlssNr", "RunBeforeSR", "true"), ("DlssNr", "Passes", "1"),
                  ("DlssNr", "WorkingScale", nr or "0.5"), ("DlssNr", "Style", "1")]
    else:
        pairs += [("DlssNr", "Enabled", "false")]   # GR_DLSS5 (Vulkan katmanı) ayrı yol
    ini_set(ini, pairs + [("Log", "LogToFile", "true"), ("Log", "LogLevel", "2")])
    (e / OPTI_MARK).write_text(json.dumps({"optiscaler": str(OPTISCALER), "streamline": str(STREAMLINE),
                                           "input": inp, "fg": fg, "files": files}, indent=1))
    say(f"OptiScaler (FGInput={inp}, fg={fg}, nr={nr or ('yok' if nr is None else '0.5')}) → {e}")
    if fg == "game":
        say("oyunda: DLSS AÇIK; FG oyunun kendisinde (oyun içi FG açık + gamerun GR_MFG)")
    else:
        say("oyunda: temporal upscaler (DLSS/FSR/XeSS) AÇIK, oyunun kendi FG'si KAPALI, VSync kapalı;")
    say("        menü Insert; log: " + str(e / "OptiScaler.log"))
    return 0


def opti_remove(target):
    root = game_root(resolve(target))
    e = find_opti(root)
    if not e:
        die("kurulu değil")
    m = json.loads((e / OPTI_MARK).read_text())
    for f in m["files"]:
        (e / f).unlink(missing_ok=True)
    for dp, dns, fns in sorted(os.walk(e / "OptiScaler"), key=lambda x: -len(x[0])):
        if not os.listdir(dp):
            os.rmdir(dp)
    (e / "OptiScaler.log").unlink(missing_ok=True)
    (e / OPTI_MARK).unlink()
    say(f"OptiScaler kaldırıldı: {e}")
    return 0


def opti_set(target, kvs):
    e = find_opti(game_root(resolve(target)))
    if not e:
        die("kurulu değil")
    pairs = []
    for kv in kvs:
        m = re.fullmatch(r"([A-Za-z0-9_-]+)\.([A-Za-z0-9_]+)=(.*)", kv)
        if not m:
            die(f"biçim Bölüm.Anahtar=değer: {kv}")
        pairs.append(m.groups())
    ini_set(e / "OptiScaler.ini", pairs)
    say(f"{e / 'OptiScaler.ini'}: {' '.join(kvs)}")
    return 0


def opti_fg(target, fg, target_fps=None):
    """gamerun GR_MFG → OptiScaler'ın kendi DLSSG çıkışı (ini yalnız değer değişince yazılır)."""
    e = find_opti(game_root(resolve(target)))
    if not e:
        return 1
    if json.loads((e / OPTI_MARK).read_text()).get("fg") == "game":
        return 0                                   # FG oyunun kendisinde: DRS override yeter
    ini = e / "OptiScaler.ini"
    before = ini.read_text(errors="replace")
    ini_set(ini, fg_pairs(fg, target_fps))
    if ini.read_text(errors="replace") != before:
        say(f"OptiScaler FG → {fg}")
    return 0


def opti_active(exe):
    p = Path(exe)
    if not p.exists():
        return 1
    return 0 if find_opti(game_root(p)) else 1


# ---------- durum ----------

def status(target):
    root = game_root(resolve(target))
    print(f"oyun: {root}")
    for d in sl_dirs(root):
        st = d / SL_STATE
        extra = f" (mfgctl: {json.loads(st.read_text())['from']} → yükseltildi)" if st.exists() else ""
        print(f"  Streamline {vstr(pe_version(d / 'sl.interposer.dll'))}: {d.relative_to(root)}{extra}")
    if not sl_dirs(root):
        print("  Streamline yok → oyunun kendi DLSS-FG'si yok")
    e = find_opti(root)
    if e:
        m = json.loads((e / OPTI_MARK).read_text())
        ini = (e / "OptiScaler.ini").read_text(errors="replace")
        g = {k: re.search(rf"^{k}=(.*)$", ini, re.M) for k in ("FGInput", "FGOutput", "InterpolationCount", "ForceDMFG")}
        print(f"  OptiScaler: {e.relative_to(root)} " + " ".join(f"{k}={v.group(1)}" for k, v in g.items() if v)
              + f" (fork {Path(m['optiscaler']).parent.parent.name})")
    print("  SDK: Streamline " + vstr(pe_version(STREAMLINE / "sl.interposer.dll"))
          + ", nvngx_dlssg " + vstr(pe_version(STREAMLINE / "nvngx_dlssg.dll")))
    return 0


def main(a):
    def opt(name, default=None):
        if name in a:
            i = a.index(name)
            v = a[i + 1]
            del a[i:i + 2]
            return v
        return default

    def flag(name):
        if name in a:
            a.remove(name)
            return True
        return False

    if not a or a[0] in ("-h", "--help", "help"):
        print(__doc__)
        return 0
    cmd = a.pop(0)
    if cmd == "status" and a:
        return status(a[0])
    if cmd == "sl-upgrade":
        minv, force, ac = opt("--min", "2.7"), flag("--force"), flag("--allow-anticheat")
        if not a:
            die("sl-upgrade TARGET gerekli")
        return sl_upgrade(a[0], minv, force, ac)
    if cmd == "sl-restore":
        return sl_restore(a[0])
    if cmd == "opti" and a:
        sub = a.pop(0)
        if sub == "install":
            fg, inp, ed, tf = opt("--fg", "2"), opt("--input", "auto"), opt("--exe-dir"), opt("--target-fps")
            ac = flag("--allow-anticheat")
            nr = None
            if "--nr" in a:
                i = a.index("--nr")
                nr = a[i + 1] if i + 1 < len(a) and re.fullmatch(r"[0-9.]+", a[i + 1]) else ""
                del a[i:i + (2 if nr else 1)]
            return opti_install(a[0], fg, inp, ed, tf, nr, ac)
        if sub == "remove":
            return opti_remove(a[0])
        if sub == "set":
            return opti_set(a[0], a[1:])
        if sub == "fg":
            tf = opt("--target-fps")
            return opti_fg(a[0], a[1], tf)
        if sub == "active":
            return opti_active(a[0])
    print(__doc__)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))

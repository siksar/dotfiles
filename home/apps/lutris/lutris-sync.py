#!/usr/bin/env python3
"""lutris-sync: Lutris ayarlarını bildirimsel yönetir, PS3/PS4 oyunlarını kütüphaneye ekler.

Girdi: LUTRIS_SYNC_MANAGED ortam değişkeni (JSON metni ya da JSON dosyasının yolu, şema home/apps/lutris.nix'te).
  ini   -> lutris.conf anahtarları     {"bölüm": {"anahtar": {"value", "mode"}}}
  yaml  -> runners/*.yml anahtarları   {"üst": {"anahtar": {"value", "mode"}}}
  games -> PS3/PS4 tarama ayarları
mode: "force"   her koşuda yazılır (store yolları gibi)
      "default" yalnız anahtar yoksa yazılır (kullanıcı GUI'den değiştirebilir)
Yönetilmeyen anahtar/bölüme dokunulmaz. Betik idempotenttir: değişiklik yoksa
hiçbir dosya yeniden yazılmaz.

Eklediği oyunlar pga.db'de installer_slug = "lutris-sync" taşır; yalnız bunlar
güncellenir (kaybolunca installed=0), asla silinmez. Kullanıcının elle eklediği
ya da Lutris'ten kaldırdığı kayıtlara dokunulmaz (kaldırılanlar durum
dosyasında tutulur, yeniden eklenmez; sıfırlamak için dosyayı sil).

Yeniden deneme: path birimi yalnız oyun kökünün doğrudan çocuklarını görür; klasör
boşken (içeriği henüz kopyalanırken) tetiklenir ve kopya bitince tekrar tetiklenmez.
Bu yüzden koşu "tanınan ama eksik" klasör görürse (boş ya da yapı iskeleti var, çalıştırılabilir
dosya yok) kendini RETRY_DELAYS aralıklarıyla en çok 3 kez, systemd-run ile tek seferlik
zamanlayıcıdan yeniden çalıştırır (--retry N adım sayacı); eksik kalmayınca ya da adımlar bitince durur.
"""

import argparse
import configparser
import fcntl
import io
import json
import os
import re
import shutil
import sqlite3
import struct
import subprocess
import sys
import time
import unicodedata
import uuid

try:
    import yaml
except ImportError:  # PyYAML yoksa yalnız ini kısmı çalışır
    yaml = None

MARKER = "lutris-sync"
PS3_PLATFORM = "Sony PlayStation 3"
PS4_PLATFORM = "Sony PlayStation 4"
# PS3: yalnız disk oyunu (DG) ve HDD oyunu (HG); GD yama/oyun verisidir.
PS3_GAME_CATEGORIES = {"DG", "HG"}
# PS4: gp = yama, ac = ek içerik; bunlar kendi başına oyun değildir.
PS4_SKIP_CATEGORIES = {"gp", "ac"}
HDD0_SKIP = {"$locks", "＄locks", "TEST12345"}
# Eksik klasör için gecikmeli yeniden deneme (sn); sayaç --retry ile taşınır, durum dosyasına yazılmaz.
RETRY_DELAYS = (30, 120, 600)

VERBOSE = False
DRY = False
PENDING = []  # tanınan ama henüz oyun olmayan (kopyalanıyor olabilecek) klasörler


def log(msg):
    print("lutris-sync: " + msg, file=sys.stderr)


def vlog(msg):
    if VERBOSE:
        log(msg)


# ---------------------------------------------------------------------------
# Lutris dizinleri (lutris/settings.py ile aynı mantık)
# ---------------------------------------------------------------------------


def xdg(name, default):
    return os.environ.get(name) or os.path.expanduser(default)


def lutris_dirs():
    cfg = os.path.join(xdg("XDG_CONFIG_HOME", "~/.config"), "lutris")
    data_home = xdg("XDG_DATA_HOME", "~/.local/share")
    data = os.path.join(data_home, "lutris")
    # ~/.config/lutris yoksa Lutris yapılandırmayı DATA_DIR'de tutar; biz de
    # eski dizini asla oluşturmayız.
    config = cfg if os.path.isdir(cfg) else data
    return config, data, data_home


# ---------------------------------------------------------------------------
# Atomik yazım
# ---------------------------------------------------------------------------


def atomic_write(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    tmp = path + ".tmp-sync"
    try:
        with open(tmp, "w", encoding="utf-8") as fh:
            fh.write(text)
        os.replace(tmp, path)
    finally:
        if os.path.exists(tmp):
            os.unlink(tmp)


def atomic_copy(src, dst):
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    tmp = dst + ".tmp-sync"
    try:
        shutil.copyfile(src, tmp)
        os.replace(tmp, dst)
    finally:
        if os.path.exists(tmp):
            os.unlink(tmp)


# ---------------------------------------------------------------------------
# Yapılandırma birleştirme
# ---------------------------------------------------------------------------


def merge_ini(config_dir, spec):
    for rel, sections in spec.items():
        path = os.path.join(config_dir, rel)
        # interpolation=None: Lutris'in yazdığı değerleri bozmadan oku/yaz
        cp = configparser.ConfigParser(interpolation=None)
        if os.path.exists(path):
            try:
                cp.read([path], encoding="utf-8")
            except (configparser.Error, UnicodeDecodeError) as ex:
                log("%s okunamadı, atlandı: %s" % (path, ex))
                continue
        changed = False
        for section, keys in sections.items():
            for key, ent in keys.items():
                value = str(ent["value"])
                has = cp.has_section(section) and cp.has_option(section, key)
                if ent.get("mode", "default") == "default" and has:
                    continue
                if has and cp.get(section, key) == value:
                    continue
                if not cp.has_section(section):
                    cp.add_section(section)
                cp.set(section, key, value)
                changed = True
                vlog("%s [%s] %s = %s" % (rel, section, key, value))
        if changed and not DRY:
            buf = io.StringIO()
            cp.write(buf)
            atomic_write(path, buf.getvalue())


def merge_yaml(config_dir, spec):
    if not spec:
        return
    if yaml is None:
        log("PyYAML yok, yaml ayarları atlandı")
        return
    for rel, tops in spec.items():
        path = os.path.join(config_dir, rel)
        data = {}
        if os.path.exists(path):
            try:
                with open(path, encoding="utf-8") as fh:
                    data = yaml.safe_load(fh) or {}
            except (yaml.YAMLError, UnicodeDecodeError, OSError) as ex:
                log("%s okunamadı, atlandı: %s" % (path, ex))
                continue
            if not isinstance(data, dict):
                log("%s sözlük değil, atlandı" % path)
                continue
        changed = False
        for top, keys in tops.items():
            section = data.get(top)
            if not isinstance(section, dict):
                section = {}
            for key, ent in keys.items():
                if ent.get("mode", "default") == "default" and key in section:
                    continue
                if key in section and section[key] == ent["value"]:
                    continue
                section[key] = ent["value"]
                data[top] = section
                changed = True
                vlog("%s %s.%s = %r" % (rel, top, key, ent["value"]))
        if changed and not DRY:
            atomic_write(path, yaml.safe_dump(data, default_flow_style=False))


# ---------------------------------------------------------------------------
# SFO ayrıştırıcı (PS3 PARAM.SFO / PS4 param.sfo)
# ---------------------------------------------------------------------------


def parse_sfo(path):
    """PARAM.SFO'yu {anahtar: değer} olarak döner; bozuk/eksikse {}."""
    try:
        with open(path, "rb") as fh:
            raw = fh.read(1 << 20)
        if raw[:4] != b"\x00PSF":
            return {}
        _ver, key_start, data_start, count = struct.unpack_from("<IIII", raw, 4)
        out = {}
        for i in range(min(count, 512)):
            key_off, fmt, length, _maxlen, data_off = struct.unpack_from("<HHIII", raw, 20 + i * 16)
            kpos = key_start + key_off
            key = raw[kpos : raw.index(b"\x00", kpos)].decode("ascii", "replace")
            dpos = data_start + data_off
            if fmt == 0x0404:
                out[key] = struct.unpack_from("<i", raw, dpos)[0]
            else:  # 0x0004 / 0x0204: utf-8
                out[key] = raw[dpos : dpos + length].split(b"\x00", 1)[0].decode("utf-8", "replace")
        return out
    except (OSError, struct.error, ValueError):
        return {}


def clean_title(title):
    title = re.sub(r"[™®©]", "", title)
    return re.sub(r"\s+", " ", title).strip()


def slugify(value):
    """lutris/util/strings.py slugify ile aynı davranış."""
    v = unicodedata.normalize("NFD", str(value)).encode("ascii", "ignore").decode("utf-8")
    v = re.sub(r"[^\w\s-]", "", v).strip().lower()
    slug = re.sub(r"[-\s]+", "-", v)
    if not slug:
        slug = str(uuid.uuid5(uuid.NAMESPACE_URL, str(value)))
    return slug


# ---------------------------------------------------------------------------
# Oyun tarama
# ---------------------------------------------------------------------------


def find_ci(directory, name):
    """Dizinde büyük/küçük harf duyarsız ad ara."""
    try:
        for ent in os.listdir(directory):
            if ent.lower() == name.lower():
                return os.path.join(directory, ent)
    except OSError:
        pass
    return None


def subdirs(root):
    try:
        names = sorted(os.listdir(root))
    except OSError:
        return []
    return [(n, os.path.join(root, n)) for n in names if os.path.isdir(os.path.join(root, n))]


def partial(d, markers):
    """Klasör boşsa ya da oyun yapısının bir parçası varsa kopya sürüyor olabilir."""
    try:
        if not os.listdir(d):
            return True
    except OSError:
        return False
    return any(find_ci(d, m) for m in markers)


def scan_ps3(roots, hdd0):
    games = []
    seen_ids = set()
    for root in roots:
        for name, d in subdirs(root):
            eboot = os.path.join(d, "PS3_GAME", "USRDIR", "EBOOT.BIN")
            if not os.path.isfile(eboot):
                if partial(d, ("PS3_GAME",)):
                    PENDING.append(d)
                continue
            sfo = parse_sfo(os.path.join(d, "PS3_GAME", "PARAM.SFO"))
            if sfo.get("TITLE_ID"):
                seen_ids.add(sfo["TITLE_ID"])
            icon = os.path.join(d, "PS3_GAME", "ICON0.PNG")
            games.append(
                dict(kind="ps3", name=clean_title(sfo.get("TITLE") or "") or name,
                     directory=d, main_file=eboot, icon=icon, banner=icon)
            )
    if hdd0:
        for name, d in subdirs(hdd0):
            if name in HDD0_SKIP or name.startswith(("$", "＄")):
                continue
            eboot = os.path.join(d, "USRDIR", "EBOOT.BIN")
            if not os.path.isfile(eboot):
                # SFO'su okunan ve oyun olmayan kayıt (tema, yama verisi) kalıcı olarak eksiktir: beklenmez.
                cat = parse_sfo(os.path.join(d, "PARAM.SFO")).get("CATEGORY")
                if (cat is None or cat in PS3_GAME_CATEGORIES) and partial(d, ("USRDIR", "PARAM.SFO")):
                    PENDING.append(d)
                continue
            sfo = parse_sfo(os.path.join(d, "PARAM.SFO"))
            if sfo.get("CATEGORY") not in PS3_GAME_CATEGORIES:
                continue
            tid = sfo.get("TITLE_ID") or name
            if tid in seen_ids:  # disk kaydı yeter
                continue
            seen_ids.add(tid)
            icon = os.path.join(d, "ICON0.PNG")
            games.append(
                dict(kind="ps3", name=clean_title(sfo.get("TITLE") or "") or name,
                     directory=d, main_file=eboot, icon=icon, banner=icon)
            )
    return games


def scan_ps4(roots):
    games = []
    for root in roots:
        for name, d in subdirs(root):
            if not find_ci(d, "eboot.bin"):
                sce = find_ci(d, "sce_sys")
                cat = str(parse_sfo(find_ci(sce, "param.sfo") or "").get("CATEGORY", "")).lower() if sce else ""
                if cat not in PS4_SKIP_CATEGORIES and partial(d, ("sce_sys",)):
                    PENDING.append(d)
                continue
            sce = find_ci(d, "sce_sys")
            sfo = parse_sfo(find_ci(sce, "param.sfo") or "") if sce else {}
            if str(sfo.get("CATEGORY", "")).lower() in PS4_SKIP_CATEGORIES:
                continue
            icon = (find_ci(sce, "icon0.png") if sce else None) or ""
            # arka plan (pic1/pic0) varsa banner için o; yoksa ikon
            banner = (find_ci(sce, "pic1.png") or find_ci(sce, "pic0.png")) if sce else None
            games.append(
                dict(kind="ps4", name=clean_title(sfo.get("TITLE") or "") or name,
                     directory=d, main_file=d, icon=icon, banner=banner or icon)
            )
    return games


# ---------------------------------------------------------------------------
# pga.db
# ---------------------------------------------------------------------------

# lutris/database/schema.py DATABASE["games"] ile birebir
GAMES_COLUMNS = [
    ("id", "INTEGER PRIMARY KEY"),
    ("name", "TEXT"),
    ("sortname", "TEXT"),
    ("slug", "TEXT"),
    ("installer_slug", "TEXT"),
    ("parent_slug", "TEXT"),
    ("platform", "TEXT"),
    ("runner", "TEXT"),
    ("executable", "TEXT"),
    ("directory", "TEXT"),
    ("updated", "DATETIME"),
    ("lastplayed", "INTEGER"),
    ("installed", "INTEGER"),
    ("installed_at", "INTEGER"),
    ("year", "INTEGER"),
    ("configpath", "TEXT"),
    ("has_custom_banner", "INTEGER"),
    ("has_custom_icon", "INTEGER"),
    ("has_custom_coverart_big", "INTEGER"),
    ("playtime", "REAL"),
    ("service", "TEXT"),
    ("service_id", "TEXT"),
    ("discord_id", "TEXT"),
]


def lutris_running():
    me = os.getpid()
    try:
        pids = [p for p in os.listdir("/proc") if p.isdigit() and int(p) != me]
    except OSError:
        return False
    for pid in pids:
        try:
            with open("/proc/%s/cmdline" % pid, "rb") as fh:
                args = fh.read().split(b"\x00")
        except OSError:
            continue
        for a in args[:3]:
            if os.path.basename(a.decode("utf-8", "replace")) in ("lutris", ".lutris-wrapped", "lutris-wrapped"):
                return True
    return False


def read_main_file(config_dir, configpath):
    if not configpath or yaml is None:
        return None
    path = os.path.join(config_dir, "games", configpath + ".yml")
    try:
        with open(path, encoding="utf-8") as fh:
            cfg = yaml.safe_load(fh) or {}
        return (cfg.get("game") or {}).get("main_file")
    except (OSError, yaml.YAMLError, AttributeError):
        return None


def load_state(path):
    try:
        with open(path, encoding="utf-8") as fh:
            st = json.load(fh)
        if isinstance(st, dict):
            st.setdefault("added", {})
            st.setdefault("missing", [])
            return st
    except (OSError, ValueError):
        pass
    return {"added": {}, "missing": []}


def media_exists(data_dir, sub, slug):
    return any(os.path.exists(os.path.join(data_dir, sub, slug + ext)) for ext in (".jpg", ".png"))


def sync_games(spec, config_dir, data_dir, data_home, db_path):
    # Tarama, durum okuma, DB işlemi ve durum yazımı tek koşuya ait olsun diye
    # eşzamanlı koşular (HM aktivasyonu, path-tetikli servis, elle çalıştırma)
    # dosya kilidiyle serileştirilir.
    if DRY:
        return _sync_games(spec, config_dir, data_dir, data_home, db_path)
    os.makedirs(data_dir, exist_ok=True)
    with open(os.path.join(data_dir, "lutris-sync.lock"), "w") as lock_fh:
        fcntl.flock(lock_fh, fcntl.LOCK_EX)
        return _sync_games(spec, config_dir, data_dir, data_home, db_path)


def _sync_games(spec, config_dir, data_dir, data_home, db_path):
    ps3_runner = spec.get("rpcs3_runner", "rpcs3")
    ps4_runner = spec.get("ps4_runner", "shadps4")
    found = scan_ps3(spec.get("ps3_roots") or [], spec.get("rpcs3_hdd0")) + scan_ps4(spec.get("ps4_roots") or [])
    for g in found:
        ps3 = g["kind"] == "ps3"
        g["runner"] = ps3_runner if ps3 else ps4_runner
        g["platform"] = PS3_PLATFORM if ps3 else PS4_PLATFORM
        g["key"] = "%s:%s" % (g["runner"], g["main_file"])

    state_path = os.path.join(data_dir, "lutris-sync-state.json")
    state = load_state(state_path)
    state0 = json.dumps(state, sort_keys=True)

    db_exists = os.path.exists(db_path)
    if not db_exists and not found:
        vlog("pga.db yok ve eklenecek oyun yok")
        return
    if DRY and not db_exists:
        for g in found:
            log("[dry-run] eklenir: %s (%s)" % (g["name"], g["runner"]))
        return
    if yaml is None:
        log("PyYAML yok, oyun senkronu atlandı")
        return

    os.makedirs(os.path.dirname(db_path), exist_ok=True)
    conn = sqlite3.connect(db_path, timeout=15, isolation_level=None)
    changed_rows = 0
    created = []  # işlem geri alınırsa silinecek yetim dosyalar
    try:
        conn.execute("PRAGMA busy_timeout = 15000")
        conn.execute("BEGIN IMMEDIATE")
        if not conn.execute("SELECT 1 FROM sqlite_master WHERE type='table' AND name='games'").fetchone():
            if DRY:
                conn.execute("ROLLBACK")
                return
            conn.execute("CREATE TABLE games (%s)" % ", ".join("%s %s" % c for c in GAMES_COLUMNS))
        cols = [r[1] for r in conn.execute("PRAGMA table_info('games')")]
        cur = conn.execute("SELECT * FROM games")
        names = [d[0] for d in cur.description]
        rows = [dict(zip(names, r)) for r in cur.fetchall()]
        by_id = {r["id"]: r for r in rows}

        # Mevcut kayıtların (runner, main_file/directory) anahtarları
        known = set()
        for r in rows:
            mf = read_main_file(config_dir, r.get("configpath"))
            if mf:
                known.add((r.get("runner"), mf.rstrip("/")))
            if r.get("directory"):
                known.add((r.get("runner"), r["directory"].rstrip("/")))

        now = int(time.time())

        # 1) İşaretli kayıtların installed durumu
        for r in rows:
            if r.get("installer_slug") != MARKER:
                continue
            mf = read_main_file(config_dir, r.get("configpath"))
            if not mf:
                continue
            exists = os.path.exists(mf)
            if not exists and r.get("installed"):
                vlog("kayıp: %s -> installed=0" % r["name"])
                if not DRY:
                    conn.execute("UPDATE games SET installed=0 WHERE id=?", (r["id"],))
                    if r["id"] not in state["missing"]:
                        state["missing"].append(r["id"])
                changed_rows += 1
            elif exists and not r.get("installed") and r["id"] in state["missing"]:
                # yalnız bizim installed=0 yaptıklarımız geri açılır (kullanıcının kaldırdığı kalır)
                vlog("geri geldi: %s -> installed=1" % r["name"])
                if not DRY:
                    conn.execute("UPDATE games SET installed=1 WHERE id=?", (r["id"],))
                    state["missing"].remove(r["id"])
                changed_rows += 1

        # 2) Yeni oyunlar
        for g in found:
            mf_key = (g["runner"], g["main_file"].rstrip("/"))
            dir_key = (g["runner"], g["directory"].rstrip("/"))
            if mf_key in known or dir_key in known:
                continue
            prev = state["added"].get(g["key"])
            if prev is not None:
                # SQLite id'si (AUTOINCREMENT yok) en yüksek satır silinince yeniden
                # kullanılır; bu yüzden yeni kayıtlarda configpath ile eşleştirilir.
                # Eski int girdilerde id yine bizim işaretli satırımıza ait olmalı.
                if isinstance(prev, dict):
                    removed = not any(r.get("configpath") == prev.get("configpath") for r in rows)
                else:
                    removed = prev not in by_id or by_id[prev].get("installer_slug") != MARKER
                if removed:
                    vlog("kullanıcı kütüphaneden kaldırmış, atlandı: %s" % g["name"])
                    continue
            if DRY:
                log("[dry-run] eklenir: %s (%s)" % (g["name"], g["runner"]))
                continue
            slug = slugify(g["name"])
            ts = now
            while os.path.exists(os.path.join(config_dir, "games", "%s-%d.yml" % (slug, ts))):
                ts += 1
            configpath = "%s-%d" % (slug, ts)
            yml_path = os.path.join(config_dir, "games", configpath + ".yml")
            atomic_write(yml_path, yaml.safe_dump({"game": {"main_file": g["main_file"]}}, default_flow_style=False))
            created.append(yml_path)

            # Medya: Lutris banner için .jpg/.png, ikon için lutris_<slug>.png okur.
            # Mevcut dosya ezilmez.
            # Okunamayan tek bir medya dosyası oyunu ya da işlemi düşürmesin.
            banner_ok = icon_ok = False
            try:
                if g["banner"] and os.path.isfile(g["banner"]) and not media_exists(data_dir, "banners", slug):
                    banner_dst = os.path.join(data_dir, "banners", slug + ".png")
                    atomic_copy(g["banner"], banner_dst)
                    created.append(banner_dst)
                    banner_ok = True
            except OSError as ex:
                log("banner kopyalanamadı (%s): %s" % (g["name"], ex))
            icon_dst = os.path.join(data_home, "icons", "hicolor", "128x128", "apps", "lutris_%s.png" % slug)
            try:
                if g["icon"] and os.path.isfile(g["icon"]) and not os.path.exists(icon_dst):
                    atomic_copy(g["icon"], icon_dst)
                    created.append(icon_dst)
                    icon_ok = True
            except OSError as ex:
                log("ikon kopyalanamadı (%s): %s" % (g["name"], ex))

            values = {
                "name": g["name"],
                "slug": slug,
                "installer_slug": MARKER,
                "platform": g["platform"],
                "runner": g["runner"],
                "directory": g["directory"],
                "installed": 1,
                "installed_at": now,
                "configpath": configpath,
                "has_custom_banner": int(banner_ok),
                "has_custom_icon": int(icon_ok),
                "has_custom_coverart_big": 0,
            }
            values = {k: v for k, v in values.items() if k in cols}
            cur = conn.execute(
                "INSERT INTO games(%s) VALUES (%s)" % (", ".join(values), ", ".join("?" * len(values))),
                tuple(values.values()),
            )
            state["added"][g["key"]] = {"id": cur.lastrowid, "configpath": configpath}
            known.add(mf_key)
            known.add(dir_key)
            changed_rows += 1
            vlog("eklendi: %s (%s) -> %s" % (g["name"], g["runner"], configpath))

        conn.execute("COMMIT")
    except BaseException:
        try:
            conn.execute("ROLLBACK")
        except sqlite3.Error:
            pass
        for path in created:
            try:
                os.unlink(path)
            except OSError:
                pass
        raise
    finally:
        conn.close()

    if not DRY and json.dumps(state, sort_keys=True) != state0:
        atomic_write(state_path, json.dumps(state, indent=1, sort_keys=True) + "\n")
    if changed_rows and lutris_running():
        vlog("Lutris açık, kütüphaneyi yenileyin")


# ---------------------------------------------------------------------------


def schedule_retry(step):
    """Eksik klasör varsa step. adımı gecikmeyle yeniden zamanla (sınırlı, yoklama yok)."""
    if not PENDING or DRY:
        return
    if step >= len(RETRY_DELAYS):
        vlog("eksik klasörler için deneme hakkı bitti: %s" % ", ".join(PENDING))
        return
    run = os.environ.get("LUTRIS_SYNC_RUN")
    me = os.environ.get("LUTRIS_SYNC_SELF")
    if not run or not me:
        vlog("yeniden deneme zamanlanamadı (LUTRIS_SYNC_RUN/SELF yok)")
        return
    # Ad adıma bağlı: aynı adım zaten bekliyorsa systemd-run reddeder, bekleyen koşu işi görür.
    cmd = [run, "--user", "--quiet", "--collect", "--unit=lutris-sync-retry-%d" % (step + 1),
           "--description=Lutris senkronu yeniden deneme (eksik oyun klasörü)",
           "--on-active=%ds" % RETRY_DELAYS[step]]
    target = os.environ.get("LUTRIS_SYNC_TARGET")
    if target:
        cmd.append("--timer-property=PartOf=" + target)
    cmd += [me, "--games-only", "--retry", str(step + 1)]
    vlog("eksik klasör (%s): %d sn sonra yeniden denenecek" % (", ".join(PENDING), RETRY_DELAYS[step]))
    try:
        subprocess.run(cmd, check=False, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                       stderr=subprocess.DEVNULL, timeout=30)
    except (OSError, subprocess.SubprocessError) as ex:
        vlog("yeniden deneme zamanlanamadı: %s" % ex)


def main():
    global VERBOSE, DRY
    ap = argparse.ArgumentParser(description="Lutris ayarlarını yönet, PS3/PS4 oyunlarını senkronla")
    grp = ap.add_mutually_exclusive_group()
    grp.add_argument("--config-only", action="store_true", help="yalnız ayar birleştirme")
    grp.add_argument("--games-only", action="store_true", help="yalnız oyun senkronu")
    ap.add_argument("--dry-run", action="store_true", help="hiçbir şey yazma")
    ap.add_argument("-v", "--verbose", action="store_true")
    ap.add_argument("--retry", type=int, default=0, help=argparse.SUPPRESS)  # kendi zamanladığı koşunun adım sayacı
    args = ap.parse_args()
    VERBOSE, DRY = args.verbose, args.dry_run

    try:
        raw = os.environ.get("LUTRIS_SYNC_MANAGED") or "{}"
        if not raw.lstrip().startswith("{"):
            # Nix sarmalayıcısı JSON'u store dosyası olarak verir: değer bir yolsa içeriğini oku
            with open(raw, encoding="utf-8") as fh:
                raw = fh.read()
        managed = json.loads(raw)
    except (OSError, ValueError) as ex:
        log("LUTRIS_SYNC_MANAGED geçersiz JSON: %s" % ex)
        return 1

    config_dir, data_dir, data_home = lutris_dirs()
    vlog("CONFIG_DIR=%s DATA_DIR=%s" % (config_dir, data_dir))

    if not args.games_only:
        merge_ini(config_dir, managed.get("ini") or {})
        merge_yaml(config_dir, managed.get("yaml") or {})

    if not args.config_only and managed.get("games"):
        # lutris.conf'ta pga_path varsa Lutris onu kullanır
        cp = configparser.ConfigParser(interpolation=None)
        db_path = None
        try:
            cp.read([os.path.join(config_dir, "lutris.conf")], encoding="utf-8")
            db_path = cp.get("lutris", "pga_path", fallback=None)
        except (configparser.Error, UnicodeDecodeError):
            pass
        sync_games(managed["games"], config_dir, data_dir, data_home, db_path or os.path.join(data_dir, "pga.db"))
        schedule_retry(args.retry)
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except sqlite3.Error as ex:
        log("veritabanı hatası: %s" % ex)
        sys.exit(1)

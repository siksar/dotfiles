"""ryoku-clipd — Ryoku pano geçmişi, ryoku-shell olmadan (UWSM Hyprland oturumu).

Ryoku'nun Super+V yüzeyi (ClipboardSurface.qml) geçmişi ryoku-shell Go daemon'unun
`clipboard` konusundan okur; o daemon bar/dock/bildirim/polkit… hepsini birden
getirdiği için UWSM'de çalıştırılmaz. Bu betik yalnız pano parçasını aynı sözleşmeyle
sunar (ryoku/shell/ipc/clipboard.go + statestream.go):

  subscribe clipboard\\n          → her değişimde {"entries":[…]} satırı (yeniden önce)
  call clipboard.<yöntem> {json}\\n → {"ok":true} satırı; copy/delete/clear/star/stats

Depo da Ryoku'nunki: ~/.local/state/ryoku/clipboard/{index.json,data/<hash>.bin},
küçük resimler ~/.cache/ryoku/clipboard/thumb-<hash>.png. İki oturum aynı geçmişi
görür; ikisi aynı anda koşmaz (ryoku-shell yalnız Ryoku oturumunda).

Kurallar Go'dakiyle aynı: 100 kayıt, FNV-64a içerik özetiyle tekilleştirme (tekrar
öne alınır, id ve yıldız korunur), kayıt başına 10 MiB, 200 karakter önizleme, 512 px
küçük resim, yıldızlılar temizlemeden ve taşmadan korunur.

Haftalık budama da Go'daki gibi (clipboard.go autoPrune/pruneIfDue): Ryoku Hub →
Masaüstü'ndeki `clipboard.pruneWeekly` (~/.config/ryoku/shell.json) açıkken 15 dk'da
bir bakılır; ilk bakış yalnız saati başlatır (lastPrune), 7 gün dolunca yıldızsız
geçmiş dosyalarıyla silinir. Saat index.json'da: iki daemon aynı haftayı paylaşır,
yeniden başlatma iki kez budatmaz.
"""

import asyncio
import ctypes
import io
import json
import os
import signal
import sys
import time

from PIL import Image

MAX_ENTRIES = 100
MAX_BYTES = 10 << 20
PREVIEW_LEN = 200
THUMB = 512
PRUNE_EVERY = 7 * 24 * 3600   # clipPruneEvery
PRUNE_CHECK = 15 * 60         # clipPruneCheck

HOME = os.path.expanduser("~")
STATE = os.environ.get("RYOKU_CLIP_STATE") or os.path.join(
    os.environ.get("XDG_STATE_HOME", os.path.join(HOME, ".local", "state")), "ryoku", "clipboard")
CACHE = os.environ.get("RYOKU_CLIP_CACHE") or os.path.join(
    os.environ.get("XDG_CACHE_HOME", os.path.join(HOME, ".cache")), "ryoku", "clipboard")
DATA = os.path.join(STATE, "data")
INDEX = os.path.join(STATE, "index.json")
SOCK = os.environ.get("RYOKU_CLIP_SOCK") or os.path.join(
    os.environ.get("XDG_RUNTIME_DIR", "/tmp"), "ryoku-clip.sock")
# Ryoku'nun ayar dosyası (ryokuConfigDir()/shell.json); yalnız okunur, sahibi ryoku-shell/Hub.
SETTINGS = os.environ.get("RYOKU_SHELL_SETTINGS") or os.path.join(
    os.environ.get("XDG_CONFIG_HOME") or os.path.join(HOME, ".config"), "ryoku", "shell.json")

TEXT_TYPES = ["text/plain;charset=utf-8", "text/plain", "UTF8_STRING", "STRING", "TEXT"]
IMAGE_TYPES = ["image/png", "image/jpeg", "image/bmp", "image/tiff"]
# Parola yöneticileri bu türü ekler: geçmişe yazılmaz (cliphist de böyle yapar).
SECRET = "x-kde-passwordManagerHint"


def fnv64a(data):
    h = 0xcbf29ce484222325
    for b in data:
        h = ((h ^ b) * 0x100000001b3) & 0xFFFFFFFFFFFFFFFF
    return h


def data_path(h):
    return os.path.join(DATA, f"{h:016x}.bin")


def write_atomic(path, raw, mode=0o600):
    tmp = path + ".tmp"
    fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, mode)
    with os.fdopen(fd, "wb") as f:
        f.write(raw)
    os.replace(tmp, path)


class History:
    def __init__(self):
        os.makedirs(DATA, mode=0o700, exist_ok=True)
        os.makedirs(CACHE, mode=0o700, exist_ok=True)
        self.entries = []   # en yeni önde; her biri persistedEntry sözlüğü
        self.next_id = 0
        self.last_prune = 0
        self.subs = set()
        self.load()

    # -- depo ---------------------------------------------------------------

    def load(self):
        try:
            with open(INDEX) as f:
                p = json.load(f)
        except (OSError, ValueError):
            return
        self.next_id = int(p.get("nextID", 0))
        self.last_prune = int(p.get("lastPrune", 0))
        for e in p.get("entries") or []:
            if not os.path.exists(data_path(e["hash"])):
                continue
            if e.get("thumb") and not os.path.exists(e["thumb"]):
                e.pop("thumb", None)
                if e.get("kind") == "image":
                    e["kind"] = "binary"
            self.next_id = max(self.next_id, e["id"])
            self.entries.append(e)

    def persist(self):
        p = {"nextID": self.next_id, "entries": self.entries}
        if self.last_prune:
            p["lastPrune"] = self.last_prune
        write_atomic(INDEX, json.dumps(p, ensure_ascii=False, separators=(",", ":")).encode())

    def drop_files(self, e):
        for path in (e.get("thumb"), data_path(e["hash"])):
            if path:
                try:
                    os.remove(path)
                except OSError:
                    pass

    # -- yayın --------------------------------------------------------------

    def frame(self):
        view = []
        for e in self.entries:
            v = {k: e[k] for k in ("id", "kind", "mime", "size") if k in e}
            for k in ("preview", "thumb", "thumbW", "thumbH"):
                if e.get(k):
                    v[k] = e[k]
            v["starred"] = bool(e.get("starred"))
            view.append(v)
        return (json.dumps({"entries": view}, ensure_ascii=False) + "\n").encode()

    def publish(self):
        line = self.frame()
        for w in list(self.subs):
            try:
                w.write(line)
            except Exception:
                self.subs.discard(w)

    # -- işlemler -----------------------------------------------------------

    async def ingest(self, mime, data):
        if not data:
            return
        data = data[:MAX_BYTES]
        # Özet ve küçük resim büyük resimde saniyeyi bulur: soket beklemesin.
        e = await asyncio.to_thread(self.build, mime, data)
        h = e["hash"]
        for i, ex in enumerate(self.entries):
            if ex["hash"] == h:
                e["id"] = ex["id"]
                if ex.get("starred"):
                    e["starred"] = True
                del self.entries[i]
                break
        else:
            self.next_id += 1
            e["id"] = self.next_id
        self.entries.insert(0, e)
        if len(self.entries) > MAX_ENTRIES:
            for i in range(len(self.entries) - 1, -1, -1):
                if not self.entries[i].get("starred"):
                    self.drop_files(self.entries.pop(i))
                    break
        self.persist()
        self.publish()

    def build(self, mime, data):
        h = fnv64a(data)
        e = {"id": 0, "kind": "binary", "mime": mime, "size": len(data),
             "hash": h, "ts": time.time_ns()}
        if mime.startswith("text/") or mime in TEXT_TYPES:
            e["kind"] = "text"
            e["preview"] = data.decode("utf-8", "replace")[:PREVIEW_LEN]
        elif mime.startswith("image/"):
            self.thumbnail(e, data)
        if not os.path.exists(data_path(h)):
            write_atomic(data_path(h), data)
        return e

    def thumbnail(self, e, data):
        try:
            im = Image.open(io.BytesIO(data))
            im.load()
            im.thumbnail((THUMB, THUMB))
            out = io.BytesIO()
            im.save(out, "PNG")
        except Exception:
            return  # çözülemeyen resim: binary kalır
        path = os.path.join(CACHE, f"thumb-{e['hash']:016x}.png")
        raw = out.getvalue()
        write_atomic(path, raw)
        e.update(kind="image", thumb=path, thumbW=im.width, thumbH=im.height, thumbBytes=len(raw))

    def find(self, eid):
        for i, e in enumerate(self.entries):
            if e["id"] == eid:
                return i, e
        raise KeyError(f"no clipboard entry {eid}")

    async def copy(self, eid):
        i, e = self.find(eid)
        e["ts"] = time.time_ns()
        self.entries.insert(0, self.entries.pop(i))
        self.persist()
        self.publish()
        with open(data_path(e["hash"]), "rb") as f:
            data = f.read()
        # wl-copy arka planda seçimi tutar; yankılanan olay aynı özetle öne alınır.
        p = await asyncio.create_subprocess_exec("wl-copy", "--type", e["mime"],
                                                 stdin=asyncio.subprocess.PIPE)
        await p.communicate(data)

    def delete(self, eid):
        try:
            i, e = self.find(eid)
        except KeyError:
            return
        self.drop_files(self.entries.pop(i))
        self.persist()
        self.publish()

    def clear(self):
        kept = []
        for e in self.entries:
            if e.get("starred"):
                kept.append(e)
            else:
                self.drop_files(e)
        self.entries = kept
        self.persist()
        self.publish()

    def star(self, eid, starred):
        _, e = self.find(eid)
        if starred:
            e["starred"] = True
        else:
            e.pop("starred", None)
        self.persist()
        self.publish()

    def prune_if_due(self, on, now):
        """Go pruneIfDue: kapalıysa dokunma; ilk bakış saati başlatır; 7 günde bir budar."""
        if not on:
            return False
        if not self.last_prune:
            self.last_prune = int(now)
            self.persist()
            return False
        if now - self.last_prune < PRUNE_EVERY:
            return False
        self.last_prune = int(now)
        self.clear()   # yıldızsızları dosyalarıyla siler, yeni saati yazar, yayınlar
        return True

    def stats(self):
        size = sum(e.get("size", 0) + e.get("thumbBytes", 0) for e in self.entries)
        return {"entries": len(self.entries), "bytes": size}

    async def call(self, method, args):
        eid = args.get("entry")
        if method == "clipboard.copy":
            await self.copy(eid)
        elif method == "clipboard.delete":
            self.delete(eid)
        elif method == "clipboard.clear":
            self.clear()
        elif method == "clipboard.star":
            self.star(eid, bool(args.get("starred")))
        elif method == "clipboard.stats":
            return self.stats()
        else:
            raise KeyError(f"unknown method: {method}")
        return None


def prune_enabled(path=None):
    """shell.json → clipboard.pruneWeekly; yok/bozuk/bool değil = kapalı (Go boolAt)."""
    try:
        with open(path or SETTINGS) as f:
            v = json.load(f).get("clipboard", {}).get("pruneWeekly")
    except (OSError, ValueError, AttributeError):
        return False
    return v is True


async def prune_loop(hist):
    while True:
        try:
            hist.prune_if_due(prune_enabled(), time.time())
        except Exception as err:  # noqa: BLE001 — budama hatası daemon'u düşürmesin
            print(f"ryoku-clipd: prune: {err}", file=sys.stderr)
        await asyncio.sleep(PRUNE_CHECK)


# -- soket --------------------------------------------------------------------

async def serve(hist, reader, writer):
    try:
        line = (await reader.readline()).decode().strip()
        if line.startswith("subscribe "):
            if line.split(None, 1)[1] != "clipboard":
                return
            hist.subs.add(writer)
            writer.write(hist.frame())
            await writer.drain()
            # Abonelik bağlantısına ikinci yazım akışı kapatır (Ryoku kuralı).
            await reader.read()
            return
        while line:
            if line.startswith("call "):
                rest = line[5:].strip()
                method, _, raw = rest.partition(" ")
                # Her istekte sıfırla: bozuk JSON'da UnboundLocalError ya da önceki
                # isteğin id'si yanıta sızmasın.
                args = {}
                try:
                    args = json.loads(raw) if raw else {}
                    result = await hist.call(method, args)
                    reply = {"ok": True}
                    if result is not None:
                        reply["result"] = result
                except Exception as err:  # noqa: BLE001 — her hata yanıta döner
                    reply = {"ok": False, "error": str(err).strip("'\"")}
                if isinstance(args, dict) and "id" in args:
                    reply["id"] = args["id"]
                writer.write((json.dumps(reply) + "\n").encode())
                await writer.drain()
            line = (await reader.readline()).decode().strip()
    except (ConnectionError, ValueError):
        pass
    finally:
        hist.subs.discard(writer)
        writer.close()


# -- seçim izleyici -------------------------------------------------------------

def die_with_parent():
    # PR_SET_PDEATHSIG: daemon sert ölürse wl-paste veri-denetim yuvasını tutmasın.
    ctypes.CDLL("libc.so.6", use_errno=True).prctl(1, signal.SIGKILL)


def pick(types):
    usable = [t for t in types if t and not t.startswith("chromium/x-internal-")]
    for t in TEXT_TYPES + IMAGE_TYPES:
        if t in usable:
            return t
    return usable[0] if usable else ""


async def capture(hist):
    p = await asyncio.create_subprocess_exec("wl-paste", "--list-types",
                                             stdout=asyncio.subprocess.PIPE,
                                             stderr=asyncio.subprocess.DEVNULL)
    out, _ = await p.communicate()
    types = out.decode(errors="replace").split("\n")
    if SECRET in types:
        return
    mime = pick(types)
    if not mime:
        return
    p = await asyncio.create_subprocess_exec("wl-paste", "--no-newline", "--type", mime,
                                             stdout=asyncio.subprocess.PIPE,
                                             stderr=asyncio.subprocess.DEVNULL)
    data, _ = await p.communicate()
    if p.returncode == 0:
        await hist.ingest(mime, data)


async def watch(kick, *flt):
    # wl-paste her seçim değişiminde komutu koşar; komut yalnız satır basar, veri
    # ayrıca en uygun türle okunur (Go'daki pickBestMime sırası). Türsüz izleyici
    # yalnız metinde tetiklenir: resimler için ikincisi --type image ile koşar.
    # Wayland yoksa wl-paste hemen çıkar: sabit 2 sn'lik çatal döngüsü yerine üstel
    # geri çekilme (2 → 60 sn); bir dakikadan uzun yaşayan izleyici süreyi sıfırlar.
    delay = 2
    while True:
        started = time.monotonic()
        p = await asyncio.create_subprocess_exec(
            "wl-paste", *flt, "--watch", "sh", "-c", "cat >/dev/null; echo",
            stdout=asyncio.subprocess.PIPE, stderr=asyncio.subprocess.DEVNULL,
            preexec_fn=die_with_parent)
        while await p.stdout.readline():
            kick.set()
        await p.wait()
        delay = 2 if time.monotonic() - started > 60 else min(delay * 2, 60)
        await asyncio.sleep(delay)


async def ingest_loop(hist, kick):
    while True:
        await kick.wait()
        # Hem metin hem resim sunan bir kopya iki izleyiciyi de tetikler: tek okuma.
        await asyncio.sleep(0.05)
        kick.clear()
        try:
            await capture(hist)
        except Exception as err:  # noqa: BLE001
            print(f"ryoku-clipd: capture: {err}", file=sys.stderr)


async def main():
    hist = History()
    try:
        os.unlink(SOCK)
    except FileNotFoundError:
        pass
    server = await asyncio.start_unix_server(lambda r, w: serve(hist, r, w), path=SOCK)
    os.chmod(SOCK, 0o600)
    kick = asyncio.Event()
    async with server:
        await asyncio.gather(watch(kick), watch(kick, "--type", "image"),
                             ingest_loop(hist, kick), prune_loop(hist))


if __name__ == "__main__":
    asyncio.run(main())

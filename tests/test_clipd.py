"""ryoku-clipd (home/desktop/hyprland/ryoku-bridge/clipd.py) testleri: soket sözleşmesi ve
haftalık budama. Wayland, wl-paste ya da Pillow gerekmez (PIL sahte modülle değiştirilir).

    python3 -m unittest discover -s tests -v
"""

import asyncio
import importlib.util
import json
import os
import shutil
import sys
import tempfile
import types
import unittest
from pathlib import Path

sys.dont_write_bytecode = True   # yüklenen modüller ağaca __pycache__ bırakmasın

REPO = Path(__file__).resolve().parent.parent
_TMP = tempfile.mkdtemp(prefix="clipd-test-")


def _load_clipd():
    os.environ.update({
        "RYOKU_CLIP_STATE": os.path.join(_TMP, "state"),
        "RYOKU_CLIP_CACHE": os.path.join(_TMP, "cache"),
        "RYOKU_CLIP_SOCK": os.path.join(_TMP, "clip.sock"),
        "RYOKU_SHELL_SETTINGS": os.path.join(_TMP, "shell.json"),
    })
    if "PIL" not in sys.modules:
        pil = types.ModuleType("PIL")
        pil.Image = types.SimpleNamespace(open=lambda *_: (_ for _ in ()).throw(OSError("PIL yok")))
        sys.modules["PIL"] = pil
    spec = importlib.util.spec_from_file_location("clipd", REPO / "home/desktop/hyprland/ryoku-bridge/clipd.py")
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


C = _load_clipd()


def tearDownModule():
    shutil.rmtree(_TMP, ignore_errors=True)


class FakeWriter:
    def __init__(self):
        self.buf = bytearray()
        self.closed = False

    def write(self, b):
        self.buf += b

    async def drain(self):
        pass

    def close(self):
        self.closed = True

    def lines(self):
        return [json.loads(x) for x in self.buf.decode().splitlines() if x]


def fresh_history():
    shutil.rmtree(C.STATE, ignore_errors=True)
    shutil.rmtree(C.CACHE, ignore_errors=True)
    return C.History()


def talk(hist, *requests):
    async def go():
        r = asyncio.StreamReader()
        for line in requests:
            r.feed_data((line + "\n").encode())
        r.feed_eof()
        w = FakeWriter()
        await C.serve(hist, r, w)
        return w
    return asyncio.run(go())


def add(hist, text, starred=False):
    asyncio.run(hist.ingest("text/plain", text.encode()))
    if starred:
        hist.star(hist.entries[0]["id"], True)
    return hist.entries[0]


class Serve(unittest.TestCase):
    def setUp(self):
        self.h = fresh_history()

    def test_bad_json_first_request_replies(self):
        # Eskiden UnboundLocalError: yanıt yazılmadan bağlantı düşüyordu (F-1).
        w = talk(self.h, "call clipboard.stats {bozuk")
        out = w.lines()
        self.assertEqual(len(out), 1)
        self.assertFalse(out[0]["ok"])
        self.assertNotIn("id", out[0])
        self.assertTrue(w.closed)

    def test_bad_json_does_not_leak_previous_id(self):
        w = talk(self.h, 'call clipboard.stats {"id": 7}', "call clipboard.stats {bozuk")
        a, b = w.lines()
        self.assertEqual(a["id"], 7)
        self.assertTrue(a["ok"])
        self.assertEqual(a["result"], {"entries": 0, "bytes": 0})
        self.assertFalse(b["ok"])
        self.assertNotIn("id", b)

    def test_non_object_args(self):
        out = talk(self.h, "call clipboard.delete [1,2]").lines()
        self.assertFalse(out[0]["ok"])

    def test_unknown_method(self):
        out = talk(self.h, 'call clipboard.nope {"id": 1}').lines()
        self.assertEqual(out[0], {"ok": False, "error": "unknown method: clipboard.nope", "id": 1})

    def test_star_and_delete(self):
        e = add(self.h, "merhaba")
        out = talk(self.h, f'call clipboard.star {{"entry": {e["id"]}, "starred": true}}',
                   f'call clipboard.delete {{"entry": {e["id"]}}}').lines()
        self.assertTrue(all(o["ok"] for o in out))
        self.assertEqual(self.h.entries, [])
        self.assertFalse(os.path.exists(C.data_path(e["hash"])))

    def test_subscribe_frame(self):
        add(self.h, "bir")
        add(self.h, "iki")
        out = talk(self.h, "subscribe clipboard").lines()
        self.assertEqual([x["preview"] for x in out[0]["entries"]], ["iki", "bir"])
        self.assertNotIn("hash", out[0]["entries"][0])
        self.assertEqual(self.h.subs, set())   # bağlantı kapanınca abonelik düşer

    def test_dedup_keeps_id_and_star(self):
        e = add(self.h, "aynı", starred=True)
        add(self.h, "başka")
        add(self.h, "aynı")
        self.assertEqual(len(self.h.entries), 2)
        self.assertEqual(self.h.entries[0]["id"], e["id"])
        self.assertTrue(self.h.entries[0].get("starred"))


class Prune(unittest.TestCase):
    def setUp(self):
        self.h = fresh_history()
        self.keep = add(self.h, "yıldızlı", starred=True)
        self.drop = add(self.h, "geçici")

    def index(self):
        return json.loads(Path(C.INDEX).read_text())

    def test_off_never_prunes(self):
        self.assertFalse(self.h.prune_if_due(False, 10 ** 10))
        self.assertEqual(len(self.h.entries), 2)
        self.assertNotIn("lastPrune", self.index())

    def test_first_look_starts_clock(self):
        self.assertFalse(self.h.prune_if_due(True, 1000))
        self.assertEqual(len(self.h.entries), 2)
        self.assertEqual(self.index()["lastPrune"], 1000)

    def test_weekly(self):
        self.h.prune_if_due(True, 1000)
        self.assertFalse(self.h.prune_if_due(True, 1000 + C.PRUNE_EVERY - 1))
        self.assertEqual(len(self.h.entries), 2)
        self.assertTrue(self.h.prune_if_due(True, 1000 + C.PRUNE_EVERY))
        self.assertEqual([e["id"] for e in self.h.entries], [self.keep["id"]])
        self.assertFalse(os.path.exists(C.data_path(self.drop["hash"])))
        self.assertTrue(os.path.exists(C.data_path(self.keep["hash"])))
        self.assertEqual(self.index()["lastPrune"], 1000 + C.PRUNE_EVERY)

    def test_clock_survives_restart(self):
        self.h.prune_if_due(True, 1000)
        h2 = C.History()
        self.assertEqual(h2.last_prune, 1000)
        self.assertFalse(h2.prune_if_due(True, 2000))
        self.assertEqual(len(h2.entries), 2)

    def test_prune_enabled(self):
        p = Path(os.environ["RYOKU_SHELL_SETTINGS"])
        for body, want in [('{"clipboard": {"pruneWeekly": true}}', True),
                           ('{"clipboard": {"pruneWeekly": false}}', False),
                           ('{"clipboard": {"pruneWeekly": "true"}}', False),
                           ('{"clipboard": []}', False),
                           ('{}', False), ('bozuk', False)]:
            with self.subTest(body=body):
                p.write_text(body)
                self.assertEqual(C.prune_enabled(), want)
        p.unlink()
        self.assertFalse(C.prune_enabled())


if __name__ == "__main__":
    unittest.main()

"""Kor Merkezi arka ucu (korctl) ve lib/kor için testler.

Çalıştırma (bağımlılık yok, unittest; pytest de aynı dosyaları toplar):
    python3 -m unittest discover -s tests -v
    scripts/verify-context.sh   # kapının parçası

Nix karşılaştırması (KorNixParity) `nix-instantiate` ister; yoksa ya da KOR_TEST_NIX=0
ise atlanır. Aynı girdiler korctl `check`/`merged` ve lib/kor/default.nix'e verilir,
sonuç (flat değerler + reddedilen anahtarlar) birebir aynı olmalı: kurallar tek kaynakta
(schema.json → validation) olduğu için iki dil ayrışamaz.
"""

import importlib.util
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

sys.dont_write_bytecode = True   # yüklenen modüller ağaca __pycache__ bırakmasın

REPO = Path(__file__).resolve().parent.parent
_TMP = tempfile.mkdtemp(prefix="kor-test-")


def _load_korctl():
    os.environ.update({
        "KOR_REPO": str(REPO),
        "KOR_STATE": os.path.join(_TMP, "state"),
        "KOR_CONFIG": os.path.join(_TMP, "config"),
        "KOR_KITTY_LIVE": os.path.join(_TMP, "kitty.conf"),
        "KOR_SETTINGS": os.path.join(_TMP, "settings.json"),
        "KOR_DRY": "1",
    })
    spec = importlib.util.spec_from_file_location("korctl", REPO / "home/apps/kor-center/korctl.py")
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


K = _load_korctl()
SCHEMA, FIELDS = K.load_schema()


def tearDownModule():
    shutil.rmtree(_TMP, ignore_errors=True)


def first_of(t):
    return next(f for f in FIELDS.values() if f["type"] == t)


WALL = sorted(p.name for p in (REPO / "lib/wallpapers").iterdir()
              if p.is_file() and not p.is_symlink() and p.suffix.lower() in (".jpg", ".jpeg", ".png", ".webp", ".svg"))[0]

GOOD_BIND = {"mods": "SUPER + SHIFT", "key": "T", "action": "exec", "arg": "kitty", "desc": "Terminal",
             "repeat": False, "locked": False}
GOOD_RULE = {"name": "kor-1", "class": "^(pavucontrol)$", "float": True, "size": "800 600", "enabled": True}

# (anahtar, değer, Python ve Nix kabul etmeli mi). Her satır iki tarafta da sınanır.
CASES = [
    ("hypr.dim_inactive", True, True),
    ("hypr.dim_inactive", 1, False),
    ("hypr.dim_inactive", "true", False),
    ("theme.cursorSize", 3.0, True),          # tam değerli float → int
    ("theme.cursorSize", 3.5, False),
    ("theme.cursorSize", 10 ** 6, True),      # sınıra kırpılır
    ("theme.cursorSize", "24", False),
    ("theme.cursorSize", True, False),
    ("hypr.rounding_power", 99, True),
    ("hypr.rounding_power", None, False),
    ("input.kb_variant", "intl", True),
    ("input.kb_variant", "intl;rm", False),
    ("input.kb_options", "grp:alt_shift_toggle,caps:escape", True),
    ("input.kb_options", "caps:escape\nx", False),
    ("launcher.terminal", "kitty", True),
    ("launcher.terminal", "/run/current-system/sw/bin/foot", True),
    ("launcher.terminal", "kitty -e sh", False),
    ("term.directory", "/home/zixar/Masaüstü", True),
    ("term.directory", "/tmp/a b", False),
    ("term.directory", "/tmp/$(id)", False),
    ("term.directory", "relative/path", False),
    ("display.mode", "2560x1600@165", True),
    ("display.mode", "1920x1080", True),
    ("display.mode", "preferred", True),
    ("display.mode", "2560x1600@165\n", False),
    ("display.mode", "abc", False),
    ("hypr.border.active1", "#AABBCC", True),
    ("hypr.border.active1", "#aabbccdd", True),
    ("hypr.border.active1", "red", False),
    ("sunset.start", "07:30", True),
    ("sunset.start", "24:00", False),
    ("theme.wallpaper", WALL, True),
    ("theme.wallpaper", "", True),
    ("theme.wallpaper", "yok-boyle-dosya.png", False),
    ("theme.wallpaper", "../flake.nix", False),
    ("theme.wallpaper", WALL.rsplit(".", 1)[0], False),   # uzantısız ad
    ("theme.palette", "kor", True),
    ("theme.palette", "yok", False),
    ("display.vrr_ac", 0, True),
    ("display.vrr_ac", 0.0, True),
    ("display.vrr_ac", False, False),
    ("display.scale", 1.25, True),
    ("bar.modules", ["clock", "workspaces"], True),
    ("bar.modules", ["clock", "clock"], False),
    ("bar.modules", ["clock", "yok"], False),
    ("bar.modules", "clock", False),
    ("binds.disabled", ["SUPER + Q", "SUPER + SHIFT + E"], True),
    ("binds.disabled", ["SUPER + Q\n"], False),
    ("autostart", ["uwsm-app -- vesktop"], True),
    ("autostart", [" boşluklu "], False),
    ("autostart", [""], False),
    ("autostart", [1], False),
    ("packages.system", ["ripgrep", "python3Packages.rich", "_1password-gui"], True),
    ("packages.system", ["rm -rf /"], False),
    ("packages.system", ["a..b"], False),
    ("binds.custom", [GOOD_BIND], True),
    ("binds.custom", [dict(GOOD_BIND, action="shell")], False),
    ("binds.custom", [dict(GOOD_BIND, extra=1)], False),
    ("binds.custom", [{k: v for k, v in GOOD_BIND.items() if k != "locked"}], False),
    ("binds.custom", [dict(GOOD_BIND, key="a b")], False),
    ("binds.custom", [dict(GOOD_BIND, repeat="yes")], False),
    ("binds.custom", [dict(GOOD_BIND, mods="super")], False),
    ("rules.custom", [GOOD_RULE], True),
    ("rules.custom", [dict(GOOD_RULE, float="evet")], False),
    ("rules.custom", [{k: v for k, v in GOOD_RULE.items() if k != "enabled"}], False),
    ("rules.custom", [dict(GOOD_RULE, title="")], False),
    ("rules.custom", [dict(GOOD_RULE, bogus="x")], False),
    ("rules.custom", {"name": "x"}, False),
]


class KorCheck(unittest.TestCase):
    def test_cases(self):
        for key, value, want in CASES:
            with self.subTest(key=key, value=value):
                ok, _ = K.check(FIELDS[key], value)
                self.assertEqual(ok, want)

    def test_every_type_has_case(self):
        covered = {FIELDS[k]["type"] for k, _, _ in CASES}
        self.assertEqual(covered, {f["type"] for f in FIELDS.values()})

    def test_defaults_pass_unchanged(self):
        for k, f in FIELDS.items():
            with self.subTest(key=k):
                ok, v = K.check(f, f["default"])
                self.assertTrue(ok, v)
                self.assertTrue(K.same(v, f["default"]))

    def test_conversions(self):
        self.assertEqual(K.check(FIELDS["theme.cursorSize"], 24.0), (True, 24))
        self.assertIsInstance(K.check(FIELDS["theme.cursorSize"], 24.0)[1], int)
        f = FIELDS["theme.cursorSize"]
        self.assertEqual(K.check(f, 10 ** 6), (True, f["max"]))
        self.assertEqual(K.check(f, -5), (True, f["min"]))
        # enum seçeneğin kendi değerini döndürür (1.0 → 1).
        ok, v = K.check(FIELDS["display.vrr_ac"], 1.0)
        self.assertTrue(ok)
        self.assertIsInstance(v, int)


class KorNormalize(unittest.TestCase):
    """validate = normalize + check: GUI'nin kolaylıkları, sonuç her zaman katı kuraldan geçer."""

    def test_color_lowercased(self):
        self.assertEqual(K.validate(first_of("color"), "#AABBCC"), (True, "#aabbcc"))

    def test_list_stripped(self):
        self.assertEqual(K.validate(FIELDS["autostart"], [" a ", "", "  "]), (True, ["a"]))

    def test_disabled_combos(self):
        ok, v = K.validate(FIELDS["binds.disabled"], ["super+q", "SUPER + Q", "shift+super+e"])
        self.assertTrue(ok)
        self.assertEqual(v, ["SUPER + Q", "SUPER + SHIFT + E"])

    def test_binds_filled(self):
        ok, v = K.validate(FIELDS["binds.custom"], [{"mods": "win shift", "key": " t ", "action": "bogus"},
                                                    {"key": ""}])
        self.assertTrue(ok, v)
        self.assertEqual(v, [{"mods": "SUPER + SHIFT", "key": "t", "action": "exec", "arg": "", "desc": "",
                              "repeat": False, "locked": False}])

    def test_binds_bad_key_rejected(self):
        ok, _ = K.validate(FIELDS["binds.custom"], [{"key": "a\nb"}])
        self.assertFalse(ok)

    def test_rules_filled(self):
        ok, v = K.validate(FIELDS["rules.custom"], [{"class": "x", "float": 1, "title": "", "bogus": 1}])
        self.assertTrue(ok, v)
        self.assertEqual(v, [{"class": "x", "float": True, "name": "kor-1", "enabled": True}])

    def test_modules_dedup(self):
        self.assertEqual(K.validate(FIELDS["bar.modules"], ["clock", "clock"]), (True, ["clock"]))

    def test_newline_rejected(self):
        for k in ("input.kb_variant", "display.mode", "term.directory"):
            with self.subTest(key=k):
                self.assertFalse(K.validate(FIELDS[k], "x\ny")[0])


class KorLua(unittest.TestCase):
    def test_lua_str_escapes(self):
        self.assertEqual(K.lua_str('a"b\\c'), '"a\\"b\\\\c"')
        self.assertEqual(K.lua_str("a\nb\r"), '"a\\nb\\r"')
        self.assertEqual(K.lua_str("\x01\t"), '"\\001\\009"')
        self.assertEqual(K.lua_str("\x011"), '"\\0011"')   # ondalık kaçış hep 3 hane
        self.assertEqual(K.lua_str("çağ"), '"çağ"')

    def test_lua_str_no_raw_control(self):
        s = K.lua_str("".join(chr(i) for i in range(32)) + '"]]--')
        self.assertFalse(any(ord(c) < 32 for c in s))
        # Tırnak dışına çıkış yok: kaçışsız tek tırnak yalnız baş ve sonda.
        body = s[1:-1].replace("\\\\", "").replace('\\"', "")
        self.assertNotIn('"', body)

    def test_to_lua_scalars(self):
        self.assertEqual(K.to_lua(None), "nil")
        self.assertEqual(K.to_lua(True), "true")
        self.assertEqual(K.to_lua(False), "false")
        self.assertEqual(K.to_lua(3), "3")
        self.assertEqual(K.to_lua(0.5), "0.5")
        self.assertEqual(K.to_lua(float("nan")), "0")
        self.assertEqual(K.to_lua(float("inf")), "0")
        self.assertEqual(K.to_lua([]), "{}")
        self.assertEqual(K.to_lua({}), "{}")

    def test_to_lua_table(self):
        self.assertEqual(K.to_lua({"a": [1, "x"]}), '{\n  ["a"] = {\n    1,\n    "x",\n  },\n}')
        # Anahtar da kaçışlanır: tablo yapısına enjeksiyon yok.
        self.assertEqual(K.to_lua({'k"]=1': 1}), '{\n  ["k\\"]=1"] = 1,\n}')

    def test_lua_config_for(self):
        self.assertEqual(K.lua_config_for("input.kb_variant", "intl"),
                         'hl.config({\n  ["input"] = {\n    ["kb_variant"] = "intl",\n  },\n})')


class KorRoot(unittest.TestCase):
    """Root'la çalışan yol yalnız NixOS sistem kapanışı olabilir."""

    def test_system_path(self):
        self.assertFalse(K.system_path(""))
        self.assertFalse(K.system_path("/tmp/x"))
        self.assertFalse(K.system_path("/nix/store/" + "a" * 32 + "-nixos-system-x; rm -rf /"))
        self.assertFalse(K.system_path("/nix/store/" + "a" * 32 + "-hello-1.0"))
        cur = os.path.realpath("/run/current-system")
        if os.path.isfile(os.path.join(cur, "bin/switch-to-configuration")):
            self.assertTrue(K.system_path(cur))

    def test_doctor_clean(self):
        r = subprocess.run([sys.executable, "-I", str(REPO / "home/apps/kor-center/korctl.py"), "doctor"],
                           capture_output=True, text=True, timeout=60,
                           env=dict(os.environ, KOR_SETTINGS=str(REPO / "lib/kor/settings.json")))
        self.assertEqual(r.returncode, 0, r.stderr)
        d = json.loads(r.stdout)
        self.assertTrue(d["ok"], d)


class KorSettingsIO(unittest.TestCase):
    def setUp(self):
        Path(os.environ["KOR_SETTINGS"]).write_text("{}\n")

    def test_set_writes_normalized_only_diffs(self):
        r = K.set_values({"hypr.border.active1": "#ABCDEF", "theme.cursorSize": FIELDS["theme.cursorSize"]["default"]},
                         apply=False)
        self.assertTrue(r["ok"], r)
        saved = json.loads(Path(os.environ["KOR_SETTINGS"]).read_text())
        self.assertEqual(saved, {"hypr.border.active1": "#abcdef"})

    def test_set_rejects(self):
        r = K.set_values({"term.directory": "/tmp/$(reboot)", "nope": 1}, apply=False)
        self.assertFalse(r["ok"])
        self.assertEqual({e["key"] for e in r["errors"]}, {"term.directory", "nope"})
        self.assertEqual(json.loads(Path(os.environ["KOR_SETTINGS"]).read_text()), {})

    def test_merged_strict(self):
        # Elle yazılmış normalize edilmemiş değer: GUI de Nix gibi varsayılana düşer.
        f = FIELDS["autostart"]
        flat, problems, _ = K.merged(FIELDS, {"autostart": [" x "]})
        self.assertEqual(flat["autostart"], f["default"])
        self.assertEqual([p["key"] for p in problems], ["autostart"])


def _nix_lib():
    """Flake'in kilitli nixpkgs'inin lib'i (yerel depoda; ağ gerekmez)."""
    r = subprocess.run(["nix", "flake", "archive", "--dry-run", "--json"], cwd=REPO,
                       capture_output=True, text=True, timeout=120)
    if r.returncode != 0:
        return None
    return json.loads(r.stdout)["inputs"]["nixpkgs"]["path"] + "/lib"


@unittest.skipIf(os.environ.get("KOR_TEST_NIX") == "0" or not shutil.which("nix-instantiate"),
                 "nix-instantiate yok ya da KOR_TEST_NIX=0")
class KorNixParity(unittest.TestCase):
    def test_python_and_nix_agree(self):
        lib = _nix_lib()
        if not lib:
            self.skipTest("nixpkgs yolu bulunamadı")
        # Her durum ayrı overrides kümesi; hepsi tek nix-instantiate çağrısında.
        vectors = [{k: v} for k, v, _ in CASES]
        vectors.append(json.loads((REPO / "lib/kor/settings.json").read_text()))
        vec = Path(_TMP) / "vectors.json"
        vec.write_text(json.dumps(vectors, ensure_ascii=False))
        expr = (f"let lib = import {lib}; kor = ov: import {REPO}/lib/kor {{ inherit lib; overrides = ov; }}; "
                f"in map (ov: let k = kor ov; in {{ inherit (k) flat rejected; }}) "
                f"(builtins.fromJSON (builtins.readFile {vec}))")
        r = subprocess.run(["nix-instantiate", "--eval", "--strict", "--json", "--expr", expr],
                           capture_output=True, text=True, timeout=120)
        self.assertEqual(r.returncode, 0, r.stderr[-2000:])
        nix = json.loads(r.stdout)
        self.assertEqual(len(nix), len(vectors))
        for ov, got in zip(vectors, nix):
            with self.subTest(overrides=ov):
                flat, problems, _ = K.merged(FIELDS, ov)
                self.assertEqual(sorted(p["key"] for p in problems), sorted(got["rejected"]))
                # JSON gidiş-dönüşü: iki tarafın değeri aynı JSON'a yazılmalı (1 ile 1.0 dahil).
                for k in ov:
                    if k in FIELDS:
                        self.assertEqual(json.dumps(flat[k], sort_keys=True, ensure_ascii=False),
                                         json.dumps(got["flat"][k], sort_keys=True, ensure_ascii=False), k)
        # Beklenen kabul/ret de iki tarafta tutuyor mu (CASES'in üçüncü sütunu).
        for (k, _, want), got in zip(CASES, nix):
            with self.subTest(key=k):
                self.assertEqual(k not in got["rejected"], want)


if __name__ == "__main__":
    unittest.main()

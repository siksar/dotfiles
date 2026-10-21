"""aero-mux: AERO X16 EG61H panel MUX'u (iGPU <-> dGPU), BIOS'a girmeden.

FB0A BIOS'undan çıkarıldı (IFR + AmdPbsSetupDxe disassembly, 9 Eki 2026):
  - Setup sayfasındaki "Switchable Graphics device" = T99SetupVariable[3] (0 Discrete, 1 MSHybrid).
    Değişken runtime erişimsiz, OS'tan görünmez.
  - Windows yolu: WMI WMBD 0xE6 -> CMOS ext bank (0x72/0x73) indeks 0xD0 = 1 (dGPU) / 0 (hibrit).
    Açılışta AmdPbsSetupDxe bayt bit 7 değilse T99[3], AMD_PBS_SETUP[4] ve EC EDPW'ye kopyalar,
    sonra 0x81 (dGPU uygulandı) / 0x80 (hibrit uygulandı) yazar. Yani: yaz + yeniden başlat.
  - EDPW (EC 0xF423 bit 4) panel MUX'unu canlı çeviriyor (9 Eki denendi: panel karardı), ama NVIDIA
    eDP-2 disconnected kalıyor — firmware'de Advanced Optimus (DDS) arayüzü yok, sürücü paneli yalnız
    açılışta alıyor. Canlı geçiş bu makinede yok; EDPW yalnız durum için okunur.
"""

import json
import os
import subprocess
import sys
import time

ACPI_CALL = "/proc/acpi/call"
RUN_DIR = "/run/aero-mux"
STATE = RUN_DIR + "/state.json"
DRM = "/sys/class/drm"
CMOS_IDX = 0xD0
MODES = {"dgpu": 1, "hybrid": 0}
NAMES = {1: "dgpu", 0: "hybrid"}
LABEL = {"dgpu": "dGPU (MUX, panel NVIDIA'da)", "hybrid": "Hibrit (panel AMD iGPU'da)"}


def die(msg, code=1):
    print("aero-mux: " + msg, file=sys.stderr)
    sys.exit(code)


def acpi(expr):
    if not os.path.exists(ACPI_CALL):
        raise RuntimeError("acpi_call modülü yüklü değil")
    with open(ACPI_CALL, "w") as f:
        f.write(expr)
    with open(ACPI_CALL) as f:
        out = f.read().strip("\x00\n ")
    if out.startswith("Error") or out.startswith("not called"):
        raise RuntimeError(f"ACPI çağrısı başarısız: {expr!r} -> {out}")
    return int(out, 16) if out.startswith("0x") else out


def cmos_raw():
    raw = acpi(f"\\_SB.PCI0.AMW0.RXCM 0x{CMOS_IDX:x}")
    # Buffer/başka tür dönerse `raw & 1` TypeError'a düşerdi (main yalnız RuntimeError/OSError yakalar).
    if not isinstance(raw, int):
        raise RuntimeError(f"RXCM beklenmeyen çıktı: {raw!r}")
    return raw


def read_text(path):
    with open(path) as f:
        return f.read().strip()


def edpw():
    try:
        return acpi("\\ZMXG")
    except RuntimeError:
        return None


def cards():
    """{driver: (cardN, [eDP konnektörleri])}"""
    out = {}
    for name in sorted(os.listdir(DRM)):
        if not name.startswith("card") or "-" in name:
            continue
        try:
            drv = os.path.basename(os.readlink(f"{DRM}/{name}/device/driver"))
        except OSError:
            continue
        edp = [c for c in os.listdir(DRM) if c.startswith(name + "-eDP-")]
        out[drv] = (name, edp)
    return out


def panel_owner(cs):
    for drv, (_, edp) in cs.items():
        for c in edp:
            try:
                if read_text(f"{DRM}/{c}/status") == "connected":
                    return drv
            except OSError:
                pass
    return None


def need_root():
    if os.geteuid() != 0:
        die("root gerekli (sudo aero-mux ...)")


def cmd_detect():
    """Açılışta (display-manager'dan önce): modu kaydet, birincil GPU symlink'lerini kur."""
    need_root()
    os.makedirs(RUN_DIR, exist_ok=True)
    deadline = time.monotonic() + 15
    cs = cards()
    while time.monotonic() < deadline:
        cs = cards()
        if "amdgpu" in cs and "nvidia" in cs and panel_owner(cs):
            break
        time.sleep(0.25)
    owner = panel_owner(cs)
    try:
        raw = cmos_raw()
    except RuntimeError:
        raw = None
    if owner == "nvidia":
        mode = "dgpu"
    elif owner == "amdgpu" or raw is None:
        mode = "hybrid"
    else:
        mode = NAMES[raw & 1]
    prim_drv = "nvidia" if mode == "dgpu" else "amdgpu"
    links = {}
    order = [prim_drv] + [d for d in ("amdgpu", "nvidia") if d != prim_drv]
    for role, drv in zip(("gpu-primary", "gpu-secondary"), order):
        path = f"/dev/dri/{role}"
        if os.path.lexists(path):
            os.unlink(path)
        if drv in cs:
            os.symlink(cs[drv][0], path)
            links[role] = cs[drv][0]
    st = {"mode": mode, "panel": owner, "cmos": raw, "edpw": edpw(), "links": links}
    # Atomik yaz: status (root'suz) yarım JSON okumasın.
    tmp = STATE + ".tmp"
    with open(tmp, "w") as f:
        json.dump(st, f)
    os.replace(tmp, STATE)
    print(f"aero-mux: mod={mode} panel={owner} cmos={raw} edpw={st['edpw']} {links}")


def cmd_status():
    st = {}
    try:
        with open(STATE) as f:
            st = json.load(f)
    except (OSError, ValueError):
        pass
    live = panel_owner(cards())
    cur = {"nvidia": "dgpu", "amdgpu": "hybrid"}.get(live, st.get("mode", "?"))
    print(f"Şu an      : {LABEL.get(cur, cur)}")
    raw = cmos_raw() if os.geteuid() == 0 else st.get("cmos")
    if raw is None:
        print("BIOS isteği: bilinmiyor (aero-mux-detect koşmamış)")
        return
    want = NAMES[raw & 1]
    applied = bool(raw & 0x80)
    if os.geteuid() != 0 and os.path.exists(RUN_DIR + "/pending"):
        want, applied = read_text(RUN_DIR + "/pending"), False
        if want not in MODES:  # bozuk dosya LABEL[want] KeyError'una düşmesin
            want = NAMES[raw & 1]
    if applied or want == cur:
        print(f"BIOS isteği: {LABEL[want]} (uygulandı)")
    else:
        print(f"BIOS isteği: {LABEL[want]} — BEKLİYOR, yeniden başlatınca geçer")
    if os.geteuid() == 0:
        print(f"Ham        : CMOS[0xD0]=0x{raw:02x} EDPW={edpw()}")


def cmd_set(mode, reboot):
    if mode not in MODES:
        die("mod: dgpu | hybrid")
    if os.geteuid() != 0:
        # polkit: zixar bu iki örneği parolasız başlatabilir (mux.nix).
        r = subprocess.run(["systemctl", "start", f"aero-mux-set@{mode}.service"])
        if r.returncode != 0:
            die("aero-mux-set servisi başarısız: journalctl -u aero-mux-set@" + mode)
    else:
        v = MODES[mode]
        acpi(f"\\_SB.PCI0.AMW0.WMBD 0 0xe6 {v}")
        raw = cmos_raw()
        if raw != v:
            die(f"CMOS doğrulanamadı: 0x{raw:02x} != 0x{v:02x}")
        os.makedirs(RUN_DIR, exist_ok=True)
        tmp = RUN_DIR + "/pending.tmp"
        with open(tmp, "w") as f:
            f.write(mode)
        os.replace(tmp, RUN_DIR + "/pending")
    print(f"Sonraki açılış: {LABEL[mode]}")
    if reboot:
        print("Yeniden başlatılıyor…")
        subprocess.run(["systemctl", "reboot"])


USAGE = """kullanım: aero-mux <komut>
  status                       şu anki mod + BIOS'taki bekleyen istek
  set dgpu|hybrid [--reboot]   sonraki açılışın modunu yaz (BIOS menüsüz)
  detect                       açılış servisi (root)"""


def main():
    try:
        dispatch(sys.argv[1:])
    except (RuntimeError, OSError) as e:
        die(str(e))


def dispatch(a):
    if not a or a[0] in ("-h", "--help", "help"):
        print(USAGE)
    elif a[0] == "status":
        cmd_status()
    elif a[0] == "set" and len(a) >= 2:
        cmd_set(a[1], "--reboot" in a[2:])
    elif a[0] == "detect":
        cmd_detect()
    else:
        die(USAGE, 2)


main()

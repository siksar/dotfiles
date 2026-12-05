"""fetch — dönen 3B NixOS logosu + fastfetch bilgisi (10Hour rice'ı, tenhour.nix).

Logo nixos-icons'ın nix-snowflake.svg'sinden derlemede rasterlenen maskedir (mask.txt:
'.' boş, '1' açık mavi, '2' koyu mavi). Maske kalınlığı olan bir levha olarak ön/arka yüz ve
kenar duvarı noktalarına çevrilir, Y ekseninde döndürülür, perspektifle izdüşürülür, z-tamponla
çizilir ve Braille hücrelerine (2x4 alt piksel, hücre başına 24 bit renk) dökülür.

Logo sabit, yumuşak bir hızla (PERIOD saniyede bir tur) tuşa basılana dek döner; tuş öne
dönük son kareyi bırakır. --keyfile YOL: basılan yazdırılabilir karakterler oraya yazılır
(fish onu komut satırına geri koyar, ilk tuş kaybolmasın). --once: eski kip, iki tur
yavaşlayarak öne oturur. Terminal değilse ya da yer yoksa durağan kare basılır.

Güç: bir turun kareleri (FPS * PERIOD) ilk turda hesaplanıp önbelleğe alınır; sonraki
turlar yalnız hazır satırları yazar (kare başı ~15 ms Python yerine ~0).
"""

import math
import os
import select
import subprocess
import sys
import termios
import time
import tty

MASK, FF_CONF = sys.argv[1], sys.argv[2]
ARGS = sys.argv[3:]
ONCE = "--once" in ARGS
KEYFILE = ARGS[ARGS.index("--keyfile") + 1] if "--keyfile" in ARGS else None

COLS, ROWS = 34, 17                # logo alanı (hücre); alt piksel 68x68
W, H = COLS * 2, ROWS * 4
RADIUS = 30.0                      # logo yarıçapı, alt piksel
THICK = 0.13                       # levha yarı kalınlığı (logo yarıçapı birimi)
TILT = 0.30                        # X ekseni eğimi: üstten hafif bakış
CAM = 4.2                          # kamera uzaklığı (perspektif)
COLORS = {"1": (126, 186, 228), "2": (82, 119, 195)}
L = (-0.45, 0.55, 0.70)            # ışık yönü
_n = math.sqrt(sum(c * c for c in L))
L = tuple(c / _n for c in L)
SPIN_TIME = 2.6                    # s (--once)
SPINS = 2
PERIOD = 7.0                       # s, bir tam tur (yavaş, yumuşak)
FPS = 24


def load_points():
    rows = [r.rstrip("\n") for r in open(MASK) if r.strip()]
    n = len(rows)
    half = (n - 1) / 2.0
    filled = lambda x, y: 0 <= y < n and 0 <= x < len(rows[y]) and rows[y][x] != "."
    pts = []
    for y, row in enumerate(rows):
        for x, ch in enumerate(row):
            if ch == ".":
                continue
            u, v = (x - half) / half, (half - y) / half
            col = COLORS[ch]
            pts.append((u, v, THICK, 0.0, 0.0, 1.0, col))
            pts.append((u, v, -THICK, 0.0, 0.0, -1.0, col))
            # Kenar duvarı: boş komşulara doğru dışa bakan normal.
            nx = (not filled(x + 1, y)) - (not filled(x - 1, y))
            ny = (not filled(x, y - 1)) - (not filled(x, y + 1))
            if nx or ny:
                m = math.hypot(nx, ny)
                for k in range(1, 6):
                    z = -THICK + 2 * THICK * k / 6
                    pts.append((u, v, z, nx / m, ny / m, 0.0, col))
    return pts


def render(pts, angle):
    ca, sa = math.cos(angle), math.sin(angle)
    ct, st = math.cos(TILT), math.sin(TILT)
    zbuf = [-1e9] * (W * H)
    cbuf = [None] * (W * H)
    cx, cy = W / 2.0, H / 2.0
    lx, ly, lz = L
    for (x, y, z, nx, ny, nz, col) in pts:
        # Y ekseni dönüşü, sonra X eğimi.
        x1 = x * ca + z * sa
        z1 = -x * sa + z * ca
        nx1 = nx * ca + nz * sa
        nz1 = -nx * sa + nz * ca
        y2 = y * ct - z1 * st
        z2 = y * st + z1 * ct
        ny2 = ny * ct - nz1 * st
        nz2 = ny * st + nz1 * ct
        if nz2 < -0.05:            # arkaya bakan yüz
            continue
        s = CAM / (CAM - z2)
        px = int(cx + x1 * s * RADIUS)
        py = int(cy - y2 * s * RADIUS)
        if not (0 <= px < W and 0 <= py < H):
            continue
        i = py * W + px
        if z2 <= zbuf[i]:
            continue
        zbuf[i] = z2
        d = nx1 * lx + ny2 * ly + nz2 * lz
        # Yansıma: ışık ile görüş (0,0,1) arasındaki yarı vektör.
        hz = lz + 1.0
        hm = math.sqrt(lx * lx + ly * ly + hz * hz)
        spec = max(0.0, (nx1 * lx + ny2 * ly + nz2 * hz) / hm) ** 24
        shade = 0.5 + 0.6 * max(0.0, d)
        cbuf[i] = tuple(min(255, int(c * shade + 255 * 0.55 * spec)) for c in col)
    return cbuf


DOTS = ((0, 0, 0x01), (0, 1, 0x02), (0, 2, 0x04), (1, 0, 0x08),
        (1, 1, 0x10), (1, 2, 0x20), (0, 3, 0x40), (1, 3, 0x80))


def to_rows(cbuf):
    out = []
    for r in range(ROWS):
        line, last = [], None
        for c in range(COLS):
            bits, acc, k = 0, [0, 0, 0], 0
            for dx, dy, b in DOTS:
                p = cbuf[(r * 4 + dy) * W + c * 2 + dx]
                if p is not None:
                    bits |= b
                    acc[0] += p[0]; acc[1] += p[1]; acc[2] += p[2]
                    k += 1
            if not bits:
                line.append(" ")
                continue
            rgb = (acc[0] // k, acc[1] // k, acc[2] // k)
            if rgb != last:
                line.append("\x1b[38;2;%d;%d;%dm" % rgb)
                last = rgb
            line.append(chr(0x2800 + bits))
        out.append("  " + "".join(line) + "\x1b[0m  ")
    return out


def info_lines():
    try:
        r = subprocess.run(["fastfetch", "-c", FF_CONF, "--logo-type", "none", "--pipe", "false"],
                           capture_output=True, text=True, timeout=10)
        lines = r.stdout.rstrip("\n").split("\n")
    except Exception:
        lines = []
    return lines


def ease(t):
    return 1 - (1 - t) ** 3


def main():
    pts = load_points()
    info = info_lines()
    top = max(0, (len(info) - ROWS) // 2)
    height = max(ROWS, len(info))

    def frame_lines(angle):
        logo = to_rows(render(pts, angle))
        blank = " " * (COLS + 4)
        return [logo[i - top] if 0 <= i - top < ROWS else blank for i in range(height)]

    tty_ok = sys.stdout.isatty() and sys.stdin.isatty()
    try:
        term_rows = os.get_terminal_size().lines
    except OSError:
        term_rows = 0
    animate = tty_ok and term_rows > height + 1

    w = sys.stdout.write
    first = frame_lines(0.0)
    for i, l in enumerate(first):
        w(l + (info[i] if i < len(info) else "") + "\n")
    sys.stdout.flush()
    if not animate:
        return

    nframes = int(PERIOD * FPS)
    cache = {}

    def spin_frame(i):
        if i not in cache:
            cache[i] = frame_lines(2 * math.pi * i / nframes)
        return cache[i]

    def draw(lines):
        w("\x1b[%dA" % height)
        for l in lines:
            w("\r" + l + "\n")
        sys.stdout.flush()

    fd = sys.stdin.fileno()
    old = termios.tcgetattr(fd)
    w("\x1b[?25l")
    typed = b""
    try:
        tty.setcbreak(fd)
        t0 = time.monotonic()
        while True:
            t = time.monotonic() - t0
            if ONCE:
                p = min(1.0, t / SPIN_TIME)
                draw(frame_lines(-2 * math.pi * SPINS * (1 - ease(p))))
                if t >= SPIN_TIME:
                    break
            else:
                draw(spin_frame(int(t * FPS) % nframes))
            # Kare saatine hizalı bekle: hesap süresi hızı oynatmasın.
            nxt = (int(t * FPS) + 1) / FPS
            r, _, _ = select.select([sys.stdin], [], [], max(0.0, nxt - (time.monotonic() - t0)))
            if r:
                typed = os.read(fd, 64)
                draw(spin_frame(0) if not ONCE else frame_lines(0.0))
                break
    except KeyboardInterrupt:
        pass
    finally:
        termios.tcsetattr(fd, termios.TCSADRAIN, old)
        w("\x1b[?25h")
        sys.stdout.flush()
        if KEYFILE:
            # Yalnız yazdırılabilir metin (Enter, oklar, Esc dizileri komut satırına girmesin).
            txt = typed.decode("utf-8", "ignore")
            txt = "" if "\x1b" in txt else "".join(ch for ch in txt if ch.isprintable())
            with open(KEYFILE, "w") as fh:
                fh.write(txt)


main()

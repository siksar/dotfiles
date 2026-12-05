# claude-ses — Copilot tuşunun sesli Claude'u (25 Eki 2026). Web sayfası değil,
# gerçek Claude Code ajanı: araçlar, MCP, hafıza, alt ajanlar ve Remote Control.
#
#   claude-ses daemon     systemd kullanıcı servisi (claude-ses.nix)
#   claude-ses toggle     tuşun işi: konuşmayı aç / sözü kes / kapat
#   claude-ses cancel     her şeyi durdur (Claude'un turunu da keser), gizle
#   claude-ses say METİN  yazılı mesaj (sesli yanıt), ör. başlatıcıdan
#   claude-ses new        yeni oturum (Remote Control bağlantısı da yenilenir)
#   claude-ses url        Remote Control oturum adresi
#   claude-ses status     durum JSON'u
#   claude-ses watch      olay akışı (JSON satırları) — shell.qml bunu okur
#
# Akış: tuş → dinle (parec 16 kHz) → webrtcvad sözün bittiğini anlar →
# whisper-server (Vulkan; fişte dGPU, pilde iGPU) → metin stream-json ile kalıcı
# `claude -p` sürecine → yanıt parça parça gelir, cümle cümle Piper'la okunur
# (pacat) → bitince yeniden dinler; 9 s sessizlikte konuşma kapanır.
#
# Claude süreci servisle birlikte açılır ve sıcak bekler; Remote Control açılışta
# etkinleşir (control_request subtype "remote_control" — Claude Desktop'un SDK
# yolu, 25 Eki'de 2.1.292'de denendi): aynı oturum claude.ai/code ve telefondan
# da sürülür. Uzaktan gelen turlar sesli okunmaz, kartta ve bildirimde görünür.
# Oturum kimliği saklanır; 24 saat içinde servis yeniden başlarsa --resume.
#
# Mikrofon Claude konuşurken kapalı (yankı iptali yok, kendi sesini duymasın);
# sözü kesmek tuşla.
import array
import io
import json
import math
import os
import queue
import re
import shutil
import signal
import socket
import struct
import subprocess
import sys
import threading
import time
import urllib.request
import uuid
import wave

import webrtcvad
from piper import PiperVoice

WHISPER_SERVER = "@whisper_server@"
WHISPER_MODEL = "@whisper_model@"
PIPER_MODEL = "@piper_model@"
PIPER_CONFIG = "@piper_config@"
SYSTEM_PROMPT = @system_prompt@
CLAUDE = os.environ.get("CLAUDE_SES_CLAUDE", "claude")
MODEL = os.environ.get("CLAUDE_SES_MODEL", "opus")
EFFORT = os.environ.get("CLAUDE_SES_EFFORT", "medium")
REMOTE = os.environ.get("CLAUDE_SES_REMOTE", "1") == "1"
CWD = os.path.expanduser(os.environ.get("CLAUDE_SES_CWD", "~/nixos-zixar"))
# Masaüstü MCP sunucusu (masaustu.py): tarayıcı, YouTube, ekran, tık/yazı.
MCP_CONFIG = os.environ.get("CLAUDE_SES_MCP", "")
# Sesli yanıt hızı (Piper length_scale; küçük = hızlı).
SPEED = float(os.environ.get("CLAUDE_SES_SPEED", "0.92"))

RUNTIME = os.environ.get("XDG_RUNTIME_DIR", f"/run/user/{os.getuid()}")
SOCK = os.path.join(RUNTIME, "claude-ses.sock")
QR = os.path.join(RUNTIME, "claude-ses-qr.png")
STATE_DIR = os.path.join(os.environ.get("XDG_STATE_HOME", os.path.expanduser("~/.local/state")), "claude-ses")
STATE_FILE = os.path.join(STATE_DIR, "session.json")
RESUME_MAX_AGE = 24 * 3600
AC_ONLINE = "/sys/class/power_supply/ACAD/online"
RADV_ICD = "/run/opengl-driver/share/vulkan/icd.d/radeon_icd.x86_64.json"

RATE = 16000
FRAME_MS = 30
FRAME = RATE * FRAME_MS // 1000          # örnek / kare
FRAME_BYTES = FRAME * 2
START_FRAMES = 8                         # son 10 karenin 8'i sesli → söz başladı
END_SILENCE_MS = 850                     # bu kadar sessizlik → söz bitti
PREROLL_MS = 360
MAX_UTTER_S = 90
FOLLOWUP_S = 9.0                         # yanıttan sonra bu kadar söz yoksa kapan
FIRST_S = 12.0                           # ilk açılışta biraz daha sabır
WHISPER_IDLE_S = 600                     # whisper-server bu kadar boşta kalınca kapanır

# Whisper'ın sessizlikte uydurduğu altyazı kalıpları.
HALLUCINATIONS = re.compile(
    r"^(altyaz[ıi].*|izledi[gğ]iniz i[cç]in te[sş]ekk[uü]rler.*|abone ol.*|m\.?k\.?|"
    r"teşekkürler\.?|\.+|…)$", re.I)

# Piper (dfki) bazı adları yanlış okur; yalnız sese giden metinde düzeltilir.
SAY_FIX = [
    (r"\bClaude\b", "Klod"), (r"\bNixOS\b", "Niks O Es"), (r"\bHyprland\b", "Haypırlend"),
    (r"\bGitHub\b", "Githab"), (r"\bdGPU\b", "di ci pi yu"), (r"\biGPU\b", "ay ci pi yu"),
    (r"\bGPU\b", "ci pi yu"), (r"\bCPU\b", "si pi yu"), (r"\bUWSM\b", "yu dabılyu es em"),
    (r"\bsystemd\b", "sistem di"), (r"\bcommit\b", "komit"), (r"\bswitch\b", "suviç"),
]
# Konuşmayı yerel olarak yöneten kısa komutlar (Claude'a gitmez).
CMD_END = {"kapat", "görüşürüz", "bu kadar", "tamam bu kadar", "teşekkürler bu kadar", "hoşça kal", "sağ ol bu kadar"}
CMD_HUSH = {"sus", "dur", "tamam sus", "yeter"}
CMD_NEW = {"yeni sohbet", "yeni konuşma", "sohbeti sıfırla", "baştan başla"}
CMD_LINK = {"bağlantıyı göster", "telefona aktar", "karekodu göster", "kare kodu göster"}


def log(*a):
    print("claude-ses:", *a, file=sys.stderr, flush=True)


def norm(s):
    return re.sub(r"[^\wçğıöşü ]+", "", s.replace("İ", "i").replace("I", "ı").lower()).strip()


def on_ac():
    try:
        with open(AC_ONLINE) as f:
            return f.read().strip() == "1"
    except OSError:
        return True


def notify(title, body="", urgency="normal"):
    if shutil.which("notify-send"):
        subprocess.Popen(["notify-send", "-a", "Claude", "-i", "claude-desktop", "-u", urgency, title, body[:400]],
                         stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


# ---- olay yayını ------------------------------------------------------------

class Bus:
    """`watch` istemcilerine JSON satırı yayar; son durum yeni gelene hemen gider."""

    def __init__(self):
        self.lock = threading.Lock()
        self.clients = []
        self.snapshot = {}

    def add(self, conn):
        # Yalnız gönderme zaman aşımı: settimeout okumayı da keserdi ve izleyici düşerdi.
        # Donmuş istemci emit'i (lock altında) sonsuza dek bloklamasın.
        conn.setsockopt(socket.SOL_SOCKET, socket.SO_SNDTIMEO, struct.pack("ll", 2, 0))
        # Hello kilit altında gider: araya giren emit eski anlık görüntünün üstüne yazılmasın.
        with self.lock:
            if self._send(conn, {"ev": "hello", **self.snapshot}):
                self.clients.append(conn)

    def _send(self, conn, obj):
        try:
            conn.sendall((json.dumps(obj, ensure_ascii=False) + "\n").encode())
            return True
        except OSError:
            return False

    def emit(self, ev, **kw):
        obj = {"ev": ev, **kw}
        with self.lock:
            dead = [c for c in self.clients if not self._send(c, obj)]
            for c in dead:
                self.clients.remove(c)
                try:
                    c.close()
                except OSError:
                    pass

    def set(self, **kw):
        with self.lock:
            self.snapshot.update(kw)


# ---- ses çıkışı ---------------------------------------------------------------

def tone(freqs, ms=110, vol=0.16, rate=22050):
    """Kısa, yumuşak zarflı ton dizisi (s16le) — dinle/bitti/hata sesleri."""
    out = array.array("h")
    n = rate * ms // 1000
    for f in freqs:
        for i in range(n):
            env = math.sin(math.pi * i / n) ** 2
            out.append(int(32767 * vol * env * math.sin(2 * math.pi * f * i / rate)))
    return out.tobytes()


EARCON = {
    "listen": tone([660, 990], 90),
    "done": tone([880, 587], 90, 0.12),
    "error": tone([330, 247], 140),
    "tick": tone([1320], 40, 0.06),
}


class Speaker:
    """Cümle kuyruğu → Piper → pacat. stop() kuyruğu boşaltır ve sesi anında keser."""

    def __init__(self, bus):
        self.bus = bus
        self.q = queue.Queue()
        self.voice = PiperVoice.load(PIPER_MODEL, config_path=PIPER_CONFIG)
        self.rate = self.voice.config.sample_rate
        self.proc = None
        self.lock = threading.Lock()
        self.gen = 0                       # stop() her çağrıda artırır: eski iş sessizce düşer
        self.busy = threading.Event()      # sentez sürüyor
        # pacat'ın borusu ~1,5 s ses tutar: yazmak bitince çalma bitmiş sayılmaz.
        # Yazılan her bloğun süresi eklenerek çalmanın biteceği an tahmin edilir.
        self.play_until = 0.0
        threading.Thread(target=self._run, daemon=True).start()

    def _player(self):
        if self.proc is None or self.proc.poll() is not None:
            self.proc = subprocess.Popen(
                ["pacat", "--playback", "--raw", "--format=s16le", f"--rate={self.rate}", "--channels=1",
                 "--latency-msec=80", "--client-name=Claude", "--stream-name=Claude ses",
                 "--property=media.role=assistant"],
                stdin=subprocess.PIPE, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        return self.proc

    def say(self, text):
        self.busy.set()
        self.q.put((self.gen, "text", text))

    def earcon(self, name):
        self.q.put((self.gen, "pcm", EARCON[name]))

    def idle(self):
        return self.q.empty() and not self.busy.is_set() and time.monotonic() > self.play_until + 0.12

    def stop(self):
        with self.lock:
            self.gen += 1
            try:
                while True:
                    self.q.get_nowait()
            except queue.Empty:
                pass
            if self.proc and self.proc.poll() is None:
                self.proc.kill()
            self.proc = None
            self.play_until = 0.0
        self.busy.clear()

    def _write(self, gen, pcm):
        with self.lock:
            if gen != self.gen:
                return False
            p = self._player()
        try:
            p.stdin.write(pcm)
            p.stdin.flush()
        except (BrokenPipeError, OSError, AttributeError):
            return False
        now = time.monotonic()
        self.play_until = max(self.play_until, now) + len(pcm) / (2 * self.rate)
        # Kartın dalgası için kaba seviye: yazılan bloğun RMS'i.
        a = array.array("h", pcm[: min(len(pcm), 4096)])
        if a:
            self.bus.emit("level", v=min(1.0, math.sqrt(sum(x * x for x in a) / len(a)) / 6000), src="claude")
        return True

    def _run(self):
        from piper import SynthesisConfig
        cfg = SynthesisConfig(length_scale=SPEED)
        while True:
            gen, kind, item = self.q.get()
            if gen != self.gen:
                continue
            if kind == "pcm":
                self._write(gen, item)
                continue
            self.busy.set()
            try:
                for chunk in self.voice.synthesize(item, syn_config=cfg):
                    pcm = chunk.audio_int16_bytes
                    # Küçük bloklar: stop() en geç bir blokta duyulur.
                    for i in range(0, len(pcm), 8820):
                        if not self._write(gen, pcm[i:i + 8820]):
                            break
                    if gen != self.gen:
                        break
            except Exception as e:  # noqa: BLE001 — Piper'ın tek cümlelik hatası döngüyü düşürmesin
                log("tts:", e)
            if self.q.empty():
                self.busy.clear()


class SentenceSplitter:
    """Akan metni okunacak cümlelere böler; kod bloklarını ve markdown'ı ayıklar."""

    def __init__(self):
        self.buf = ""
        self.in_code = False
        self.code_said = False

    def feed(self, text):
        self.buf += text
        out = []
        while True:
            if self.in_code:
                i = self.buf.find("```")
                if i < 0:
                    self.buf = self.buf[-2:]       # ``` parçası tamponda kalsın
                    return out
                self.buf = self.buf[i + 3:]
                self.in_code = False
                continue
            i = self.buf.find("```")
            head = self.buf if i < 0 else self.buf[:i]
            m = None
            for m in re.finditer(r"(?<=[.!?…:;])\s+|\n+", head):
                pass
            if i >= 0:
                out += self._clean(head)
                if not self.code_said:
                    out.append("Ayrıntıyı ekrana yazdım.")
                    self.code_said = True
                self.buf = self.buf[i + 3:]
                self.in_code = True
                continue
            if m is None:
                return out
            out += self._clean(head[: m.end()])
            self.buf = head[m.end():]

    def flush(self):
        rest, self.buf = ("" if self.in_code else self.buf), ""
        self.in_code = False
        self.code_said = False
        return self._clean(rest)

    @staticmethod
    def _clean(s):
        s = re.sub(r"`([^`]*)`", r"\1", s)
        s = re.sub(r"\[([^\]]+)\]\([^)]+\)", r"\1", s)
        s = re.sub(r"https?://\S+", "bağlantı", s)
        s = re.sub(r"^\s*(#+|[-*+]|\d+[.)]|>)\s*", "", s, flags=re.M)
        s = re.sub(r"[*_~|#]+", "", s)
        s = re.sub(r"(/[\w.@-]+){2,}/?", lambda m: os.path.basename(m.group(0).rstrip("/")) or "dosya", s)
        for a, b in SAY_FIX:
            s = re.sub(a, b, s)
        s = " ".join(s.split())
        return [s] if re.search(r"\w", s) else []


# ---- konuşma tanıma -----------------------------------------------------------

class Whisper:
    """whisper-server'ı tembel açar, 10 dk boşta (veya fişten çıkınca dGPU'daysa) kapatır. Fişte dGPU, pilde iGPU."""

    def __init__(self):
        self.proc = None
        self.port = None
        self.on_dgpu = False
        self.busy = 0
        self.lock = threading.Lock()
        self.last = 0.0
        threading.Thread(target=self._reaper, daemon=True).start()

    def _env(self, use_dgpu=None):
        # 25 Eki ölçümü (5 s ses, large-v3-turbo q5): RTX 5060 0,17 s, Radeon 860M
        # 0,87 s. Fişte oturumun NVIDIA engelleri kaldırılıp dGPU kullanılır; pilde
        # yalnız RADV ICD'si yüklenir, NVIDIA hiç uyanmaz (ggml-vulkan cihazları
        # sıralarken dGPU'yu da açardı).
        env = dict(os.environ)
        if use_dgpu is None:
            use_dgpu = on_ac()
        if use_dgpu:
            for k in ("VK_LOADER_DRIVERS_DISABLE", "VK_DRIVER_FILES", "VK_ICD_FILENAMES", "__EGL_VENDOR_LIBRARY_FILENAMES"):
                env.pop(k, None)
        elif os.path.exists(RADV_ICD):
            env["VK_DRIVER_FILES"] = RADV_ICD
        return env

    @staticmethod
    def _stop_proc(proc):
        try:
            proc.terminate()
            proc.wait(timeout=5)
        except subprocess.TimeoutExpired:
            proc.kill()
            try:
                proc.wait(timeout=2)
            except OSError:
                pass
        except OSError:
            pass

    def ensure(self):
        victim = None
        with self.lock:
            self.last = time.monotonic()
            if self.proc and self.proc.poll() is None:
                # Fişten çıkıldıysa ve çeviri sürmüyorsa dGPU sunucusunu bırakıp iGPU'da yeniden aç.
                if not (self.on_dgpu and not on_ac() and self.busy == 0):
                    return self.port
                victim = self.proc
                self.proc = None
                self.on_dgpu = False
            use_dgpu = on_ac()
            s = socket.socket()
            s.bind(("127.0.0.1", 0))
            port = s.getsockname()[1]
            s.close()
            self.port = port
            self.on_dgpu = use_dgpu
            self.proc = subprocess.Popen(
                [WHISPER_SERVER, "-m", WHISPER_MODEL, "-l", "tr", "-dev", "0", "-t", "4",
                 "--host", "127.0.0.1", "--port", str(port), "-sns",
                 "--prompt", "Claude, NixOS, Hyprland, Kor Merkezi, commit, build, switch."],
                stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, env=self._env(use_dgpu))
        if victim is not None:
            threading.Thread(target=self._stop_proc, args=(victim,), daemon=True).start()
        threading.Thread(target=self._warm, args=(port,), daemon=True).start()
        return port

    def _warm(self, port):
        # Gölgelendirici derlemesi ilk istekte (dGPU'da ~6 s): kullanıcı konuşurken bitsin.
        for _ in range(80):
            try:
                urllib.request.urlopen(f"http://127.0.0.1:{port}/", timeout=0.5)
                break
            except OSError:
                time.sleep(0.15)
        try:
            self._post(b"\0\0" * RATE, port=port, timeout=30)
        except OSError:
            pass

    def _post(self, pcm, port=None, timeout=60):
        if port is None:
            port = self.port
        wav = io.BytesIO()
        with wave.open(wav, "wb") as w:
            w.setnchannels(1)
            w.setsampwidth(2)
            w.setframerate(RATE)
            w.writeframes(pcm)
        b = uuid.uuid4().hex
        body = (f"--{b}\r\nContent-Disposition: form-data; name=\"file\"; filename=\"a.wav\"\r\n"
                f"Content-Type: audio/wav\r\n\r\n").encode() + wav.getvalue() + \
            f"\r\n--{b}\r\nContent-Disposition: form-data; name=\"response_format\"\r\n\r\njson\r\n--{b}--\r\n".encode()
        req = urllib.request.Request(f"http://127.0.0.1:{port}/inference", data=body,
                                     headers={"Content-Type": f"multipart/form-data; boundary={b}"})
        with urllib.request.urlopen(req, timeout=timeout) as r:
            return json.loads(r.read()).get("text", "").strip()

    def transcribe(self, pcm):
        with self.lock:
            self.busy += 1
        try:
            port = self.ensure()
            for _ in range(100):               # sunucu yeni açıldıysa hazır olmasını bekle
                try:
                    text = self._post(pcm, port=port)
                    with self.lock:
                        self.last = time.monotonic()
                    return text
                except (ConnectionError, urllib.error.URLError):
                    time.sleep(0.15)
            raise RuntimeError("whisper-server yanıt vermiyor")
        finally:
            with self.lock:
                self.busy -= 1
                self.last = time.monotonic()

    def _reaper(self):
        while True:
            time.sleep(10)
            victim = None
            with self.lock:
                if self.proc is None:
                    continue
                if self.proc.poll() is not None:
                    self.proc = None
                    self.on_dgpu = False
                    continue
                if self.busy > 0:
                    continue
                # Fişten çıkınca dGPU'da açılmış whisper-server'ı 600 sn bekletmeden durdur (VRAM ~574 MB).
                unplugged_dgpu = self.on_dgpu and not on_ac()
                idle_expired = time.monotonic() - self.last > WHISPER_IDLE_S
                if unplugged_dgpu or idle_expired:
                    victim = self.proc
                    self.proc = None
                    self.on_dgpu = False
            if victim is not None:
                self._stop_proc(victim)


class Mic:
    """parec → 30 ms kareler → webrtcvad. Bir söz bitince on_utterance(pcm)."""

    def __init__(self, bus, on_utterance, on_timeout, on_speech):
        self.bus = bus
        self.on_utterance, self.on_timeout, self.on_speech = on_utterance, on_timeout, on_speech
        self.vad = webrtcvad.Vad(2)
        self.proc = None
        self.gen = 0
        self.force = threading.Event()

    def start(self, patience):
        self.stop()
        self.gen += 1
        self.force.clear()
        self.proc = subprocess.Popen(
            ["parec", "--format=s16le", f"--rate={RATE}", "--channels=1", "--latency-msec=30",
             "--client-name=Claude", "--stream-name=Claude dinliyor", "--property=media.role=phone"],
            stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
        threading.Thread(target=self._run, args=(self.gen, self.proc, patience), daemon=True).start()

    def stop(self):
        self.gen += 1
        if self.proc and self.proc.poll() is None:
            self.proc.kill()
        self.proc = None

    def finish(self):
        """Tuşla "bitirdim": konuşma sürüyorsa söz şimdi kapanır."""
        self.force.set()

    def _run(self, gen, proc, patience):
        pre = []
        ring = []
        voiced = []
        speaking = False
        silence = 0
        started = time.monotonic()
        noise = 120.0
        lvl_t = 0.0
        while gen == self.gen:
            data = proc.stdout.read(FRAME_BYTES)
            if not data or len(data) < FRAME_BYTES:
                # parec öldü: durum "dinliyor"da asılı kalmasın, kart kapansın.
                if gen == self.gen:
                    self.stop()
                    self.on_timeout(forced=False)
                return
            a = array.array("h", data)
            rms = math.sqrt(sum(x * x for x in a) / FRAME)
            now = time.monotonic()
            if now - lvl_t > 0.05:
                self.bus.emit("level", v=min(1.0, rms / 3000), src="user")
                lvl_t = now
            # Enerji kapısı: uyarlanır gürültü tabanının belirgin üstü + VAD.
            is_speech = self.vad.is_speech(data, RATE) and rms > noise * 2.2
            if not speaking:
                noise = 0.97 * noise + 0.03 * rms if rms < noise * 3 else noise
                pre.append(data)
                pre = pre[-(PREROLL_MS // FRAME_MS):]
                voiced = (voiced + [is_speech])[-10:]
                if sum(voiced) >= START_FRAMES:
                    speaking = True
                    ring = list(pre)
                    silence = 0
                    self.on_speech()
                elif self.force.is_set() or now - started > patience:
                    if gen == self.gen:
                        self.stop()
                        self.on_timeout(forced=self.force.is_set())
                    return
                continue
            ring.append(data)
            silence = 0 if is_speech else silence + FRAME_MS
            if silence >= END_SILENCE_MS or self.force.is_set() or len(ring) * FRAME_MS > MAX_UTTER_S * 1000:
                if gen == self.gen:
                    self.stop()
                    self.on_utterance(b"".join(ring))
                return


# ---- Claude Code --------------------------------------------------------------

class Claude:
    """Kalıcı `claude -p` stream-json süreci + Remote Control."""

    def __init__(self, bus, on_event):
        self.bus = bus
        self.on_event = on_event
        self.proc = None
        self.lock = threading.Lock()
        self.session_id = None
        self.remote_url = None
        self.bridge = "off"
        self.pending = {}
        self.sent = set()                  # kendi gönderdiğimiz user iletilerinin uuid'leri
        self.busy = False
        self.gen = 0

    def _saved(self):
        try:
            with open(STATE_FILE) as f:
                st = json.load(f)
            if time.time() - st.get("t", 0) < RESUME_MAX_AGE:
                return st.get("session_id")
        except (OSError, ValueError):
            pass
        return None

    def _save(self):
        os.makedirs(STATE_DIR, exist_ok=True)
        with open(STATE_FILE, "w") as f:
            json.dump({"session_id": self.session_id, "t": time.time()}, f)

    def start(self, fresh=False):
        with self.lock:
            self.gen += 1
            gen = self.gen
            if self.proc and self.proc.poll() is None:
                self.proc.terminate()
            resume = None if fresh else self._saved()
            cmd = [CLAUDE, "-p", "--input-format", "stream-json", "--output-format", "stream-json",
                   "--verbose", "--include-partial-messages", "--replay-user-messages",
                   "--model", MODEL, "--effort", EFFORT, "--name", "Ses",
                   "--append-system-prompt", SYSTEM_PROMPT,
                   # Soru araçları ekransız bir tura kilitlenir; sesli sorulur.
                   "--disallowedTools", "AskUserQuestion,EnterPlanMode,ExitPlanMode"]
            if MCP_CONFIG:
                cmd += ["--mcp-config", MCP_CONFIG]
            if resume:
                cmd += ["--resume", resume]
            log("claude başlıyor", "(sürdür " + resume + ")" if resume else "(yeni)")
            self.proc = subprocess.Popen(cmd, cwd=CWD, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                                         stderr=subprocess.PIPE, text=True, bufsize=1)
            self.busy = False
            self.remote_url = None
            self.bridge = "off"
            self.bus.set(remote=None, bridge="off")
        self.bus.emit("remote", url=None, state="off")
        threading.Thread(target=self._read, args=(gen, self.proc), daemon=True).start()
        threading.Thread(target=self._stderr, args=(self.proc,), daemon=True).start()
        self.request("initialize")
        if REMOTE:
            threading.Thread(target=self.enable_remote, daemon=True).start()

    def _write(self, obj):
        with self.lock:
            p = self.proc
        try:
            p.stdin.write(json.dumps(obj, ensure_ascii=False) + "\n")
            p.stdin.flush()
            return True
        except (OSError, AttributeError, ValueError):
            return False

    def request(self, subtype, timeout=30, **kw):
        rid = uuid.uuid4().hex[:12]
        ev = threading.Event()
        self.pending[rid] = [ev, None]
        if not self._write({"type": "control_request", "request_id": rid, "request": {"subtype": subtype, **kw}}):
            self.pending.pop(rid, None)
            return None
        ev.wait(timeout)
        return self.pending.pop(rid, [None, None])[1]

    def enable_remote(self):
        delay = 2
        while REMOTE and self.proc and self.proc.poll() is None:
            r = self.request("remote_control", timeout=60, enabled=True, name=f"Ses · {socket.gethostname()}")
            resp = (r or {}).get("response") or {}
            if r and r.get("subtype") == "success" and resp.get("session_url"):
                self.remote_url = resp["session_url"]
                self.bus.set(remote=self.remote_url)
                self.bus.emit("remote", url=self.remote_url, state=self.bridge)
                if shutil.which("qrencode"):
                    subprocess.run(["qrencode", "-o", QR, "-s", "6", "-m", "1",
                                    "--foreground=efe4d6", "--background=16120f", self.remote_url],
                                   stderr=subprocess.DEVNULL)
                log("remote control:", self.remote_url)
                return
            log("remote control açılamadı:", r)
            time.sleep(delay)
            delay = min(delay * 2, 300)

    def send(self, text, origin="voice"):
        u = str(uuid.uuid4())
        self.sent.add(u)
        self.busy = True
        if not self._write({"type": "user", "uuid": u, "message": {"role": "user", "content": text},
                            "parent_tool_use_id": None}):
            self.busy = False
            return False
        return True

    def interrupt(self):
        if self.busy:
            threading.Thread(target=self.request, args=("interrupt",), daemon=True).start()

    def _stderr(self, proc):
        for line in proc.stderr:
            line = line.rstrip()
            if line:
                log("claude!", line[:300])

    def _read(self, gen, proc):
        for line in proc.stdout:
            try:
                o = json.loads(line)
            except ValueError:
                continue
            if not isinstance(o, dict):
                continue
            try:
                self._handle(o)
            except Exception as e:  # noqa: BLE001
                log("olay işlenemedi:", repr(e))
        if gen == self.gen:
            log("claude süreci bitti; yeniden başlatılıyor")
            time.sleep(2)
            if gen == self.gen:
                self.start()

    def _handle(self, o):
        t = o.get("type")
        if t == "control_response":
            r = o.get("response") or {}
            w = self.pending.get(r.get("request_id"))
            if w:
                w[1] = r
                w[0].set()
            return
        if t == "control_request":
            self._answer(o)
            return
        if t == "system":
            st = o.get("subtype")
            if st == "init":
                self.session_id = o.get("session_id")
                self._save()
            elif st == "bridge_state":
                self.bridge = o.get("state", "?")
                self.bus.set(bridge=self.bridge)
                self.bus.emit("remote", url=self.remote_url, state=self.bridge)
        if t == "result":
            self.busy = False
            if self.session_id:
                self._save()
        self.on_event(o)

    def _answer(self, o):
        req = o.get("request") or {}
        rid = o.get("request_id")
        if req.get("subtype") == "can_use_tool":
            # Oturum kullanıcının izin kipinde (settings.json); buraya düşen her şey
            # için de izin — sesli asistan ekrana bağlı bir onay bekleyemez.
            resp = {"behavior": "allow", "updatedInput": req.get("input") or {}}
            self._write({"type": "control_response", "response": {"subtype": "success", "request_id": rid, "response": resp}})
        else:
            self._write({"type": "control_response",
                         "response": {"subtype": "error", "request_id": rid, "error": "claude-ses bunu desteklemiyor"}})


# ---- konuşma yöneticisi ---------------------------------------------------------

TOOL_LABEL = {
    "Bash": "Komut", "Read": "Okuyor", "Edit": "Düzenliyor", "Write": "Yazıyor", "Grep": "Arıyor",
    "Glob": "Arıyor", "WebSearch": "Web'de arıyor", "WebFetch": "Sayfa okuyor", "Task": "Alt ajan",
    "Agent": "Alt ajan", "TodoWrite": "Plan", "Skill": "Beceri", "Workflow": "İş akışı",
    "PushNotification": "Telefona bildirim",
}


def tool_detail(name, inp):
    v = inp.get("file_path") or inp.get("notebook_path")
    if isinstance(v, str) and v:
        return os.path.basename(v.rstrip("/"))
    for k in ("description", "command", "pattern", "query", "url", "prompt", "skill"):
        v = inp.get(k)
        if isinstance(v, str) and v:
            return " ".join(v.split())[:90]
    return ""


class Ses:
    def __init__(self):
        self.bus = Bus()
        self.speaker = Speaker(self.bus)
        self.whisper = Whisper()
        self.mic = Mic(self.bus, self._utterance, self._mic_timeout, self._speech_started)
        self.claude = Claude(self.bus, self._claude_event)
        self.lock = threading.RLock()
        self.active = False                # konuşma açık (kart görünür)
        self.state = "idle"                # idle | listening | hearing | transcribing | thinking | speaking
        self.speak_turn = False            # bu turun yanıtı okunsun mu
        self.split = SentenceSplitter()
        self.paused_players = []
        self.turn_origin = None
        self.turn_text = ""

    # durum
    def _set(self, state):
        self.state = state
        self.bus.set(state=state, active=self.active)
        self.bus.emit("state", state=state, active=self.active)

    # medya: konuşma boyunca çalanları duraklat, sonra sürdür
    def _pause_media(self):
        if not shutil.which("playerctl"):
            return
        out = subprocess.run(["playerctl", "-a", "-f", "{{playerName}} {{status}}", "status"],
                             capture_output=True, text=True).stdout
        self.paused_players = [ln.split()[0] for ln in out.splitlines() if ln.endswith("Playing")]
        for p in self.paused_players:
            subprocess.run(["playerctl", "-p", p, "pause"], stderr=subprocess.DEVNULL)

    def _resume_media(self):
        for p in self.paused_players:
            subprocess.run(["playerctl", "-p", p, "play"], stderr=subprocess.DEVNULL)
        self.paused_players = []

    # giriş noktaları (soket)
    def toggle(self):
        with self.lock:
            if not self.active:
                self.activate()
            elif self.state == "listening":
                self.deactivate()
            elif self.state == "hearing":
                self.mic.finish()
            elif self.state in ("thinking", "speaking"):
                # Sözü kes: okumayı durdur, Claude çalışmayı sürdürsün; hemen dinle.
                self.speaker.stop()
                self.speak_turn = False
                self._listen(FOLLOWUP_S)

    def activate(self):
        with self.lock:
            self.active = True
            self._pause_media()
            self.whisper.ensure()
            self.speaker.earcon("listen")
            self._listen(FIRST_S)

    def deactivate(self, sound=True):
        with self.lock:
            self.mic.stop()
            was = self.active
            self.active = False
            if sound and was:
                self.speaker.earcon("done")
            self._set("thinking" if self.claude.busy else "idle")
            self._resume_media()

    def cancel(self):
        with self.lock:
            self.speaker.stop()
            self.claude.interrupt()
            self.speak_turn = False
            self.deactivate()

    def say_text(self, text, speak=True):
        with self.lock:
            if not self.active:
                self.active = True
                self._pause_media()
            self.mic.stop()
            self._send(text, origin="text", speak=speak)

    def new_session(self):
        with self.lock:
            self.speaker.stop()
            self.claude.start(fresh=True)
            self.bus.emit("reset")
            if self.active:
                # Okuma sürerken mikrofon kapalı kalır; bitince _after_speech yeniden dinler.
                self.mic.stop()
                self._set("speaking")
                self.speaker.say("Yeni sohbet açtım.")
                self._after_speech()
            elif self.state != "idle":
                # Eski süreç öldürüldü, sonuç gelmeyecek: yarım kalan tur takılı kalmasın.
                self._set("idle")

    # dinleme
    def _listen(self, patience):
        self._set("listening")
        self.mic.start(patience)

    def _speech_started(self):
        with self.lock:
            if self.state == "listening":
                self._set("hearing")

    def _mic_timeout(self, forced=False):
        with self.lock:
            if self.active and self.state in ("listening", "hearing"):
                self.deactivate()

    def _utterance(self, pcm):
        with self.lock:
            self._set("transcribing")
        threading.Thread(target=self._transcribe, args=(pcm,), daemon=True).start()

    def _transcribe(self, pcm):
        try:
            text = self.whisper.transcribe(pcm)
        except Exception as e:  # noqa: BLE001
            log("stt:", e)
            self.speaker.earcon("error")
            self.bus.emit("error", text="Ses tanıma çalışmadı")
            with self.lock:
                if self.active:
                    self._listen(FOLLOWUP_S)
            return
        text = " ".join(text.replace("[BLANK_AUDIO]", "").split())
        n = norm(text)
        with self.lock:
            if not self.active:
                return
            if not n or HALLUCINATIONS.match(text) or len(n) < 2:
                self._listen(FOLLOWUP_S)
                return
            if n in CMD_END:
                self.bus.emit("user", text=text, origin="voice")
                self.deactivate()
                return
            if n in CMD_HUSH:
                self.speaker.stop()
                self._listen(FOLLOWUP_S)
                return
            if n in CMD_NEW:
                self.bus.emit("user", text=text, origin="voice")
                self.new_session()
                return
            if n in CMD_LINK:
                self.bus.emit("showqr")
                self._set("speaking")
                self.speaker.say("Kare kodu ekrana koydum, telefonla okutabilirsin." if self.claude.remote_url
                                 else "Uzaktan bağlantı henüz hazır değil.")
                self._after_speech()
                return
            self._send(text, origin="voice", speak=True)

    def _send(self, text, origin, speak):
        self.bus.emit("user", text=text, origin=origin)
        self.speak_turn = speak
        self.turn_origin = origin
        self.turn_text = ""
        self.split = SentenceSplitter()
        self._set("thinking")
        if not self.claude.send(text, origin):
            self.speaker.earcon("error")
            self.bus.emit("error", text="Claude'a ulaşılamadı")
            self._after_speech()

    def _after_speech(self):
        """Okuma bitince yeniden dinle (konuşma açıksa)."""
        def wait():
            while not self.speaker.idle():
                time.sleep(0.05)
            time.sleep(0.15)
            with self.lock:
                if self.active and self.state in ("speaking", "thinking") and not self.claude.busy:
                    self._listen(FOLLOWUP_S)
                elif not self.active and not self.claude.busy:
                    self._set("idle")
        threading.Thread(target=wait, daemon=True).start()

    # Claude olayları
    def _claude_event(self, o):
        t = o.get("type")
        top = o.get("parent_tool_use_id") is None
        if t == "stream_event" and top:
            e = o.get("event") or {}
            et = e.get("type")
            if et == "content_block_start":
                cb = e.get("content_block") or {}
                if cb.get("type") == "tool_use":
                    self.bus.emit("tool", name=cb.get("name"), label=TOOL_LABEL.get(cb.get("name"), cb.get("name")), detail="")
                    if self.speak_turn and self.active:
                        self.speaker.earcon("tick")
            elif et == "content_block_delta":
                d = e.get("delta") or {}
                if d.get("type") == "text_delta":
                    txt = d.get("text", "")
                    self.turn_text += txt
                    self.bus.emit("delta", text=txt)
                    if self.speak_turn:
                        for s in self.split.feed(txt):
                            self._speak(s)
                elif d.get("type") == "thinking_delta":
                    self.bus.emit("thinking")
        elif t == "assistant" and top:
            for b in (o.get("message") or {}).get("content") or []:
                if b.get("type") == "tool_use":
                    self.bus.emit("tool", name=b.get("name"), label=TOOL_LABEL.get(b.get("name"), b.get("name")),
                                  detail=tool_detail(b.get("name"), b.get("input") or {}))
            if self.speak_turn:
                for s in self.split.flush():
                    self._speak(s)
            self.bus.emit("block_end")
        elif t == "user" and top:
            u = o.get("uuid")
            msg = o.get("message") or {}
            content = msg.get("content")
            text = content if isinstance(content, str) else " ".join(
                c.get("text", "") for c in content or [] if isinstance(c, dict) and c.get("type") == "text")
            is_result = isinstance(content, list) and any(
                isinstance(c, dict) and c.get("type") == "tool_result" for c in content)
            if u in self.claude.sent:
                self.claude.sent.discard(u)
            elif text and not is_result and not o.get("isSynthetic"):
                # Remote Control'den (telefon / claude.ai) gelen tur: okunmaz, gösterilir.
                with self.lock:
                    self.speak_turn = False
                    self.turn_origin = "remote"
                    self.turn_text = ""
                    self.claude.busy = True
                self.bus.emit("user", text=text, origin="remote")
                if not self.active:
                    self._set("thinking")
        elif t == "result":
            with self.lock:
                if self.speak_turn:
                    for s in self.split.flush():
                        self._speak(s)
                    if o.get("is_error") and not self.turn_text:
                        self._speak("Bir sorun çıktı: " + str(o.get("result") or "")[:160])
                self.bus.emit("turn_end", error=bool(o.get("is_error")))
                if self.turn_origin == "remote" or (not self.active and self.turn_text):
                    notify("Claude" + (" · uzaktan" if self.turn_origin == "remote" else ""), self.turn_text.strip())
                self.speak_turn = False
                if self.active:
                    self._after_speech()
                elif self.state != "idle":
                    self._after_speech()

    def _speak(self, sentence):
        if not self.active and self.turn_origin != "text":
            # Konuşma kapandıysa (kullanıcı vazgeçti) okuma da biter; sonuç bildirimde.
            return
        if self.state != "speaking":
            self._set("speaking")
        self.speaker.say(sentence)

    # soket sunucusu
    def serve(self):
        try:
            os.unlink(SOCK)
        except FileNotFoundError:
            pass
        srv = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        srv.bind(SOCK)
        os.chmod(SOCK, 0o600)
        srv.listen(8)
        while True:
            conn, _ = srv.accept()
            threading.Thread(target=self._client, args=(conn,), daemon=True).start()

    def _client(self, conn):
        f = conn.makefile("r", encoding="utf-8")
        line = f.readline().strip()
        cmd, _, arg = line.partition(" ")
        reply = {"ok": True}
        try:
            if cmd == "watch":
                self.bus.add(conn)
                for _ in f:      # istemci kapanana dek açık kal
                    pass
                return
            elif cmd == "toggle":
                self.toggle()
            elif cmd == "cancel":
                self.cancel()
            elif cmd == "say" and arg:
                self.say_text(arg)
            elif cmd == "send" and arg:
                self.say_text(arg, speak=False)
            elif cmd == "new":
                self.new_session()
            elif cmd == "hush":
                self.speaker.stop()
            elif cmd == "url":
                reply = {"ok": bool(self.claude.remote_url), "url": self.claude.remote_url}
            elif cmd == "status":
                reply = {"state": self.state, "active": self.active, "busy": self.claude.busy,
                         "session": self.claude.session_id, "remote": self.claude.remote_url,
                         "bridge": self.claude.bridge, "model": MODEL, "effort": EFFORT}
            else:
                reply = {"ok": False, "error": "bilinmeyen komut"}
        except Exception as e:  # noqa: BLE001
            reply = {"ok": False, "error": str(e)}
        try:
            conn.sendall((json.dumps(reply, ensure_ascii=False) + "\n").encode())
            conn.close()
        except OSError:
            pass

    def run(self):
        self.claude.start()
        self.bus.set(state="idle", active=False, model=MODEL)
        signal.signal(signal.SIGTERM, lambda *_: os._exit(0))
        self.serve()


def client(argv):
    s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    try:
        s.connect(SOCK)
    except OSError:
        if argv[0] == "toggle":
            # Servis kapalıysa başlat; hazır olunca konuşmayı aç.
            subprocess.run(["systemctl", "--user", "start", "claude-ses.service"])
            for _ in range(100):
                try:
                    s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
                    s.connect(SOCK)
                    break
                except OSError:
                    time.sleep(0.1)
            else:
                print("claude-ses servisi açılmadı", file=sys.stderr)
                return 1
        else:
            print("claude-ses servisi çalışmıyor", file=sys.stderr)
            return 1
    # Sunucu tek satır okur; metindeki satır sonları ilk satırdan sonrasını düşürmesin.
    s.sendall((" ".join(" ".join(argv).split()) + "\n").encode())
    if argv[0] == "watch":
        s.sendall(b"\n")
        try:
            for line in s.makefile("r", encoding="utf-8"):
                sys.stdout.write(line)
                sys.stdout.flush()
        except (KeyboardInterrupt, BrokenPipeError):
            pass
        return 0
    out = s.makefile("r", encoding="utf-8").readline()
    if argv[0] == "url":
        r = json.loads(out or "{}")
        print(r.get("url") or "Remote Control hazır değil")
    elif argv[0] == "status":
        print(out.strip())
    return 0


def main():
    argv = sys.argv[1:] or ["toggle"]
    if argv[0] == "daemon":
        Ses().run()
        return 0
    if argv[0] in ("toggle", "cancel", "new", "url", "status", "watch", "hush") or (argv[0] in ("say", "send") and len(argv) > 1):
        return client(argv)
    print(__doc__ or "kullanım: claude-ses daemon|toggle|cancel|say METİN|send METİN|new|url|status|watch|hush", file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main())

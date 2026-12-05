# Copilot tuşunun sesli Claude'u (25 Eki 2026) — eski claude-voice'un (claude.ai
# sesli modunu Chromium'da CDP ile süren hap) yerine, sıfırdan. Ayrıntı:
# claude-ses/ses.py başlığı.
#
#   claude-ses.service        daemon: kalıcı `claude -p` (stream-json) + Remote Control,
#                             mikrofon/VAD, whisper-server, Piper. Oturumla açılır.
#   claude-ses-card.service   Kor kartı (quickshell, claude-ses/shell.qml).
#
# Modeller store'da (fetchurl): whisper large-v3-turbo q5_0 (Türkçe, 574 MB VRAM) ve
# Piper tr_TR-dfki-medium (tek Türkçe ses). Kor Merkezi → Uygulamalar → Claude sesli
# asistan: aç/kapa, model, çaba, Remote Control.
{ config, lib, pkgs, osConfig ? { }, ... }:

let
  kor = (import ../../../lib/kor { inherit pkgs; }).v;
  enabled = (osConfig.desktop.hyprland.enable or false) && kor.apps.claudeVoice;
  target = config.wayland.systemd.target;

  whisperModel = pkgs.fetchurl {
    url = "https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-large-v3-turbo-q5_0.bin";
    hash = "sha256-OUIhcJzVrR9AxG5gMcphvOiJMebgiMGIKUxtWlX/p+I=";
  };
  piperModel = pkgs.fetchurl {
    url = "https://huggingface.co/rhasspy/piper-voices/resolve/main/tr/tr_TR/dfki/medium/tr_TR-dfki-medium.onnx";
    hash = "sha256-KERxf1JKuWXT/obmBWLLtgHT5FaDbvzCGWzDoUESqPs=";
  };
  piperConfig = pkgs.fetchurl {
    url = "https://huggingface.co/rhasspy/piper-voices/resolve/main/tr/tr_TR/dfki/medium/tr_TR-dfki-medium.onnx.json";
    hash = "sha256-E+vXgQ8bYbUCdYPPMTGgojO26oHDjyIA68T/QcPMoDk=";
  };

  claudeSes = pkgs.writers.writePython3Bin "claude-ses"
    {
      # Piper uygulama olarak paketli; daemon sesi bellekte sıcak tutsun diye kütüphane olarak.
      libraries = [ (pkgs.python3Packages.toPythonModule pkgs.piper-tts) pkgs.python3Packages.webrtcvad ];
      flakeIgnore = [ "E501" ];
    }
    (builtins.replaceStrings
      [ "@whisper_server@" "@whisper_model@" "@piper_model@" "@piper_config@" "@system_prompt@" ]
      [ "${pkgs.whisper-cpp-vulkan}/bin/whisper-server" "${whisperModel}" "${piperModel}" "${piperConfig}"
        (builtins.toJSON (builtins.readFile ./claude-ses/prompt.md)) ]
      (builtins.readFile ./claude-ses/ses.py));

  # Claude'un bilgisayarı kullanması: tarayıcı, YouTube, ekran, tık/yazı (masaustu.py).
  masaustu = pkgs.writers.writePython3Bin "claude-masaustu" { flakeIgnore = [ "E501" ]; }
    (builtins.readFile ./claude-ses/masaustu.py);
  mcpConfig = pkgs.writeText "claude-ses-mcp.json" (builtins.toJSON {
    mcpServers.masaustu = {
      type = "stdio";
      command = "${masaustu}/bin/claude-masaustu";
    };
  });

  # Claude'un Bash aracı kullanıcının tüm araçlarını görsün (servis PATH'i dar).
  path = lib.makeBinPath (with pkgs; [
    claudeSes pulseaudio playerctl qrencode libnotify grim slurp wl-clipboard wtype wlrctl yt-dlp
  ]) + ":${config.home.profileDirectory}/bin:/etc/profiles/per-user/${config.home.username}/bin"
     + ":/run/current-system/sw/bin:/run/wrappers/bin";
in
lib.mkIf enabled {
  home.packages = [ claudeSes masaustu ];

  systemd.user.services.claude-ses = {
    Unit = {
      Description = "Claude sesli asistan (Copilot tuşu): Claude Code + Remote Control";
      PartOf = [ target ];
      After = [ target "pipewire-pulse.service" ];
      ConditionEnvironment = "WAYLAND_DISPLAY";
    };
    Service = {
      ExecStart = "${claudeSes}/bin/claude-ses daemon";
      Restart = "always";
      RestartSec = 3;
      Environment = [
        "PATH=${path}"
        "CLAUDE_SES_MODEL=${kor.apps.claudeVoiceModel}"
        "CLAUDE_SES_EFFORT=${kor.apps.claudeVoiceEffort}"
        "CLAUDE_SES_REMOTE=${if kor.apps.claudeVoiceRemote then "1" else "0"}"
        "CLAUDE_SES_CWD=${config.home.homeDirectory}/nixos-zixar"
        "CLAUDE_SES_MCP=${mcpConfig}"
      ];
    };
    Install.WantedBy = [ target ];
  };

  systemd.user.services.claude-ses-card = {
    Unit = {
      Description = "Claude sesli asistan kartı (quickshell)";
      PartOf = [ target ];
      After = [ target "claude-ses.service" ];
      ConditionEnvironment = "WAYLAND_DISPLAY";
    };
    Service = {
      ExecStart = "${lib.getExe pkgs.quickshell} -p ${./claude-ses}/shell.qml";
      Restart = "on-failure";
      RestartSec = 2;
      Environment = [ "PATH=${path}" ];
    };
    Install.WantedBy = [ target ];
  };
}

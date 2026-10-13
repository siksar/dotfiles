# gamerun PATH'te: mc-run ve emu-run buna dayanır. Seçenekleri lib/gamerun.nix başında;
# oyun başına kalıcı ayar: ~/.config/gamerun/<SteamAppId>.env (KEY=değer satırları).
# Heroic (Epic/GOG/Amazon): oyun ayarı → "Wrapper command" = gamerun; Proton olarak
# Steam'in compatibilitytools.d'deki GE/CachyOS seçilebilir.
{ pkgs, ... }:

{
  home.packages = [
    (import ../../lib/gamerun.nix { inherit pkgs; })
    pkgs.heroic
  ];

  # gamerun her oyuna yükler, GİZLİ başlar. Renk/yazı Stylix'ten (stylix.targets.mangohud).
  programs.mangohud = {
    enable = true;
    settings = {
      no_display = true;
      toggle_hud = "Shift_R+F12";
      toggle_hud_position = "Shift_R+F10";
      toggle_fps_limit = "Shift_R+F11";        # sırayla: sınırsız → 60 → 82 (165/2) → 120 → 165
      fps_limit = "0,60,82,120,165";
      fps_limit_method = "late";               # düşük gecikme
      toggle_logging = "Shift_L+F2";
      output_folder = "/home/zixar/.local/share/mangohud";

      pci_dev = "0000:64:00.0";                # yalnız dGPU istatistiği
      position = "top-left";
      round_corners = 10;
      table_columns = 3;

      fps = true;
      frametime = true;
      frame_timing = true;
      gpu_stats = true;
      gpu_temp = true;
      gpu_power = true;
      gpu_core_clock = true;
      vram = true;
      throttling_status = true;
      cpu_stats = true;
      cpu_temp = true;
      cpu_power = true;
      cpu_mhz = true;
      ram = true;
      battery = true;
      battery_watt = true;
      gpu_name = true;
      vulkan_driver = true;
      wine = true;
      engine_version = true;
      fsr = true;                              # gamescope FSR durumu
    };
  };
}

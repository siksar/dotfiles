# Renk Stylix'ten / Ryoku paletinden. Yazı ve imleç Ryoku'nun kitty'sinden (13 Eki 2026):
# ince çubuk imleç, imleç izi (cursor_trail → cursor-trail.glsl).
{ config, lib, ... }:

{
  # Kapı (21 Eki 2026): kitty varsayılan terminal; ghostty imleç izi emeği için silinmedi,
  # varsayılan açık (mevcut davranış). Kapatmak: zixar.ghostty.enable = false.
  # hyprland/theme-sync'in programs.ghostty.settings eklemeleri kapalıyken etkisizdir.
  options.zixar.ghostty.enable = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = "ghostty terminalini (imleç izi gölgelendiricisiyle) kur.";
  };

  config.programs.ghostty = lib.mkIf config.zixar.ghostty.enable {
    enable = true;
    settings = {
      # Lexend (orantılı) tek aralıklı ızgarada harfleri seyrek diziyordu → JetBrainsMono.
      font-family = lib.mkForce [ "JetBrainsMono Nerd Font" "Noto Color Emoji" ];
      font-size = lib.mkForce 11;
      window-padding-x = 8;
      window-padding-y = 8;
      confirm-close-surface = false;
      resize-overlay = "never";
      cursor-style = "bar";
      # Shell entegrasyonunun "cursor" özelliği imleci yanıp söndürüyor → kapalı.
      cursor-style-blink = false;
      shell-integration-features = "no-cursor";
      custom-shader = "${./ghostty/cursor-trail.glsl}";
      custom-shader-animation = true;
      working-directory = "${config.home.homeDirectory}/nixos-zixar";
    };
  };
}

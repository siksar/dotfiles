# Renk Stylix'ten / Ryoku paletinden. Yazı ve imleç Ryoku'nun kitty'sinden (13 Eki 2026):
# ince çubuk imleç, imleç izi (cursor_trail → cursor-trail.glsl).
{ lib, ... }:

{
  programs.ghostty = {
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
      working-directory = "/home/zixar/nixos-zixar";
    };
  };
}

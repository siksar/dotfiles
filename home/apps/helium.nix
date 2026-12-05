# Helium (Chromium, .deb'den). Wayland: sarmalayıcı NIXOS_OZONE_WL'i okur, ek bayrak gerekmez.
{ inputs, ... }:

{
  imports = [ inputs.helium-browser.homeModules.default ];

  programs.helium = {
    enable = true;
    # Policy'ler burada değil: ikili yalnız /etc/chromium/policies okur, kullanıcı dizinini
    # görmez (system/desktop/theme.nix).
  };
}

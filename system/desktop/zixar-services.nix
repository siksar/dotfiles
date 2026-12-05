# zixar'a özel Stage 2 servisleri — boot'ta (multi-user.target) değil, yalnız zixar'ın
# grafik oturumu açıldığında başlar; oturum kapanınca durur. Böylece hem açılış hızlanır
# hem abla oturumunda bu servislerin hiçbiri RAM/CPU tüketmez.
#
# Tetikleyici: home/desktop/hyprland/session.nix (zixar-system-services.service →
# `systemctl start/stop --no-block zixar-session.target`). Aşağıdaki polkit kuralı
# yalnız zixar kullanıcısına bu tek hedef üzerinde parolasız start/stop yetkisi verir.
{ config, lib, ... }:

let
  bind = {
    wantedBy = lib.mkForce [ "zixar-session.target" ];
    partOf = [ "zixar-session.target" ];
  };
in
{
  systemd.targets.zixar-session = {
    description = "zixar grafik oturumuna bağlı sistem servisleri";
  };

  systemd.services = {
    open-webui = lib.mkIf config.services.open-webui.enable bind;
    n8n = lib.mkIf config.services.n8n.enable bind;
    n8n-sandbox-init = lib.mkIf config.services.n8n.enable bind;
    podman-sandbox-api = lib.mkIf config.services.n8n.enable bind;
    podman-sandbox-runner-1 = lib.mkIf config.services.n8n.enable bind;
    nvidia-container-toolkit-cdi-generator = lib.mkIf config.hardware.nvidia-container-toolkit.enable bind;
  };

  # Yalnız zixar kullanıcısı, yalnız zixar-session.target üzerinde start/stop yapabilir.
  security.polkit.extraConfig = ''
    polkit.addRule(function(action, subject) {
      if (action.id == "org.freedesktop.systemd1.manage-units" &&
          subject.user == "zixar" &&
          action.lookup("unit") == "zixar-session.target") {
        return polkit.Result.YES;
      }
    });
  '';
}

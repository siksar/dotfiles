{ ... }:

{
  # polkitPolicyOwners boşsa sistem-auth kilidi ve tarayıcı köprüsü izin hatası verir.
  programs._1password-gui = {
    enable = true;
    polkitPolicyOwners = [ "zixar" ];
  };

  # `op` setgid sarmalayıcı olarak kurulur; düz paketi systemPackages'a atmak GUI eşleşmesini kırar.
  programs._1password.enable = true;

  # 1Password-BrowserSupport süreç adını sabit listeyle karşılaştırır; Zen yok → listeye ekle.
  # comm 15 karaktere kesilir (.zen-beta-wrapp); exe taban adı ise zen.
  environment.etc."1password/custom_allowed_browsers" = {
    text = ''
      zen
      zen-beta
      .zen-beta-wrapped
      .zen-beta-wrapp
      brave-origin
    '';
    mode = "0644";
  };
}

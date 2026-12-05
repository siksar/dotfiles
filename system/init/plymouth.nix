# Plymouth — Stage 1/2 açılışında macOS tarzı animasyon (siyah zemin, beyaz elma logosu,
# ince yuvarlak köşeli ilerleme çubuğu). Stylix'in plymouth hedefi theme.nix'te kapalı.
# Erken KMS (boot.initrd.kernelModules = [ "amdgpu" ], power.nix) + quiet/loglevel=0 ile
# Limine'den SDDM'e kesintisiz geçiş.
{ pkgs, ... }:

let
  # Minimalist beyaz elma logosu (Apple / macOS açılış oranı; 2560x1600 HiDPI için 160x196 px).
  logoSvg = pkgs.writeText "macos-plymouth-logo.svg" ''
    <svg xmlns="http://www.w3.org/2000/svg" width="160" height="196" viewBox="0 0 170 208">
      <path fill="#ffffff" d="M150.37 130.25c-2.45 5.66-5.35 10.87-8.71 15.66-4.58 6.53-8.33 11.05-11.22 13.56-4.48 4.12-9.28 6.23-14.42 6.35-3.69 0-8.14-1.05-13.32-3.18-5.19-2.12-9.97-3.17-14.34-3.17-4.58 0-9.49 1.05-14.75 3.17-5.26 2.13-9.5 3.24-12.74 3.35-4.35.13-9.13-1.9-14.34-6.08-3.69-3.03-7.61-7.82-11.77-14.37-5.93-9.22-10.72-19.93-14.38-32.13-3.66-12.2-5.49-23.81-5.49-34.84 0-12.92 3.24-23.71 9.72-32.36 6.48-8.65 14.66-13.11 24.53-13.38 4.8 0 10.42 1.49 16.86 4.46 6.44 2.97 10.58 4.49 12.42 4.55 1.45 0 5.99-1.74 13.63-5.21 7.64-3.48 14.08-4.93 19.33-4.38 14.3 1.15 25.04 6.79 32.22 16.92-12.79 7.75-19.1 18.61-18.92 32.57.16 10.86 4.1 19.91 11.83 27.14 3.51 3.31 7.51 5.87 12.01 7.69-.96 2.98-1.99 5.87-3.08 8.67zM119.22 31.01c0 8.49-3.1 16.41-9.29 23.73-7.47 8.71-16.5 13.74-26.29 12.95-.13-1.01-.2-2.08-.2-3.22 0-8.15 3.55-16.86 10.64-24.89 3.39-3.88 7.7-7.11 12.93-9.68 5.23-2.55 10.17-3.96 14.82-4.23.13 1.8.2 3.59.2 5.34z"/>
    </svg>
  '';

  # İlerleme çubuğu rayı (360x8, yuvarlak köşe, koyu gri) ve dolgu parçası (beyaz).
  trackSvg = pkgs.writeText "macos-plymouth-track.svg" ''
    <svg xmlns="http://www.w3.org/2000/svg" width="360" height="8" viewBox="0 0 360 8">
      <rect x="0" y="0" width="360" height="8" rx="4" ry="4" fill="#333333"/>
    </svg>
  '';

  fillSvg = pkgs.writeText "macos-plymouth-fill.svg" ''
    <svg xmlns="http://www.w3.org/2000/svg" width="360" height="8" viewBox="0 0 360 8">
      <rect x="0" y="0" width="360" height="8" rx="4" ry="4" fill="#ffffff"/>
    </svg>
  '';

  macosPlymouth = pkgs.runCommand "plymouth-theme-macos" { nativeBuildInputs = [ pkgs.resvg ]; } ''
    dir=$out/share/plymouth/themes/macos
    mkdir -p "$dir"
    resvg ${logoSvg} "$dir/logo.png"
    resvg ${trackSvg} "$dir/track.png"
    resvg ${fillSvg} "$dir/fill.png"

    cat > "$dir/macos.plymouth" <<EOF
    [Plymouth Theme]
    Name=macOS
    Description=Minimalist macOS boot animasyonu
    ModuleName=script

    [script]
    ImageDir=$dir
    ScriptFile=$dir/macos.script
    EOF

    cat > "$dir/macos.script" <<'EOF'
    Window.SetBackgroundTopColor(0.0, 0.0, 0.0);
    Window.SetBackgroundBottomColor(0.0, 0.0, 0.0);

    logo.img = Image("logo.png");
    logo.sprite = Sprite(logo.img);
    logo.sprite.SetX(Window.GetWidth() / 2 - logo.img.GetWidth() / 2);
    logo.sprite.SetY(Window.GetHeight() / 2 - logo.img.GetHeight() / 2 - 48);

    track.img = Image("track.png");
    track.sprite = Sprite(track.img);
    bar_x = Window.GetWidth() / 2 - track.img.GetWidth() / 2;
    bar_y = Window.GetHeight() / 2 + logo.img.GetHeight() / 2 + 28;
    track.sprite.SetX(bar_x);
    track.sprite.SetY(bar_y);

    fill.orig = Image("fill.png");
    fill.sprite = Sprite();
    fill.sprite.SetX(bar_x);
    fill.sprite.SetY(bar_y);

    global.shown = 0.02;
    global.target = 0.05;

    fun update_bar(p) {
      if (p < 0.02) p = 0.02;
      if (p > 1.0) p = 1.0;
      w = Math.Int(track.img.GetWidth() * p);
      if (w < 8) w = 8;
      fill.sprite.SetImage(fill.orig.Crop(0, 0, w, fill.orig.GetHeight()));
    }

    fun progress_cb(duration, progress) {
      if (progress > global.target) global.target = progress;
    }

    fun refresh_cb() {
      # Boot ilerlemesi sıçrasa bile çubuk pürüzsüz kayar; progress gelmezse yavaşça ilerler.
      if (global.target < 0.92) global.target += 0.0025;
      diff = global.target - global.shown;
      if (diff > 0.001) global.shown += diff * 0.12;
      update_bar(global.shown);
    }

    Plymouth.SetBootProgressFunction(progress_cb);
    Plymouth.SetRefreshFunction(refresh_cb);
    update_bar(global.shown);
    EOF
  '';
in
{
  boot.plymouth = {
    enable = true;
    theme = "macos";
    themePackages = [ macosPlymouth ];
  };

  boot.kernelParams = [ "splash" ];
}

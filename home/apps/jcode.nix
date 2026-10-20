# jcode (1jehuang/jcode): nixpkgs'te yok, upstream flake'i yalnız devShell veriyor →
# resmi release binary'si autoPatchelf ile sarılır. Sürüm güncellemesi: version + hash
# (hash: nix hash file --sri <tar.gz>). Sarmalayıcı betik (LD_LIBRARY_PATH) gereksiz.
{ pkgs, ... }:

let
  jcode = pkgs.stdenv.mkDerivation rec {
    pname = "jcode";
    version = "0.98.1";

    src = pkgs.fetchurl {
      url = "https://github.com/1jehuang/jcode/releases/download/v${version}/jcode-linux-x86_64.tar.gz";
      hash = "sha256-RJqO1QqprHXmr+m46RaBQXL/fMY5E8euH5q9WxvFMjw=";
    };

    sourceRoot = ".";
    nativeBuildInputs = [ pkgs.autoPatchelfHook ];
    buildInputs = [ pkgs.stdenv.cc.cc.lib ];

    # 160 MB'lık hazır binary: strip gereksiz ve risk.
    dontStrip = true;

    installPhase = ''
      runHook preInstall
      install -Dm755 jcode-linux-x86_64.bin $out/bin/jcode
      runHook postInstall
    '';

    meta = {
      description = "Rust tabanlı coding agent harness";
      homepage = "https://github.com/1jehuang/jcode";
      mainProgram = "jcode";
      platforms = [ "x86_64-linux" ];
    };
  };
in
{
  home.packages = [ jcode ];
}

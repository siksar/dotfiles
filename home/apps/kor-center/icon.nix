# Kor Merkezi simgesi: turuncu NixOS kar tanesi (18 Eki 2026, kullanıcı isteği).
# Kaynak nixos-icons'un nix-snowflake.svg'si (NixOS logosu, CC-BY 4.0; nixos-artwork).
# İki lambda grubunun degradeleri kimliğiyle bulunup sabit Kor turuncularına boyanır: gelen
# renkler (Stylix paleti) ne olursa olsun simge hep turuncu, resmî logodaki iki ton derinliği
# korunur. hicolor temasına "kor-center" adıyla: SVG + 16–512 px PNG.
{ pkgs }:

let
  recolor = pkgs.writeText "kor-icon-recolor.py" ''
    import re, sys
    src, dst = sys.argv[1], sys.argv[2]
    s = open(src).read()
    groups = {
        "linearGradient5053": ["#c96f2c", "#d9823f", "#e8995c"],  # parlak lambdalar
        "linearGradient5562": ["#8a4519", "#9e521f", "#b05f27"],  # koyu lambdalar
    }
    for gid, cols in groups.items():
        m = re.search(r'<linearGradient[^>]*id="%s"[^>]*>.*?</linearGradient>' % gid, s, re.S)
        if not m:
            sys.exit("degrade bulunamadı: " + gid)
        it = iter(cols)
        block = re.sub(r"stop-color:#[0-9a-fA-F]{6}", lambda _: "stop-color:" + next(it), m.group(0))
        s = s.replace(m.group(0), block)
    s = re.sub(r"<!-- The original NixOS logo.*?-->",
               "<!-- NixOS logosu (nixos-artwork, CC-BY 4.0), Kor Merkezi için turuncuya boyandı. -->", s, flags=re.S)
    open(dst, "w").write(s)
  '';
  src = "${pkgs.nixos-icons}/share/icons/hicolor/scalable/apps/nix-snowflake.svg";
in
pkgs.runCommand "kor-center-icon" { nativeBuildInputs = [ pkgs.python3 pkgs.resvg ]; } ''
  d=$out/share/icons/hicolor
  mkdir -p $d/scalable/apps
  python3 ${recolor} ${src} $d/scalable/apps/kor-center.svg
  grep -q 'stop-color:#d9823f' $d/scalable/apps/kor-center.svg   # degrade yapısı değişirse derleme dursun
  for s in 16 24 32 48 64 128 256 512; do
    mkdir -p $d/''${s}x''${s}/apps
    resvg -w $s -h $s $d/scalable/apps/kor-center.svg $d/''${s}x''${s}/apps/kor-center.png
  done
''

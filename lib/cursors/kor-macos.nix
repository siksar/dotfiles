# Kor-macOS: macOS imleçlerinin (nixpkgs `apple-cursor`, ful1e5/apple_cursor 2.0.1)
# Kor paletine boyanmış hâli. Kaynak hazır ikili Xcursor dosyaları olduğu için
# her kareyi piksel piksel yeniden renklendiririz; dosya düzeni, boyutlar (16-96),
# hotspot'lar, animasyonlu bekleme imleci ve takma adlar (symlink) aynen kalır.
#
# Eşleme (macOS: siyah dolgu, beyaz kontur):
#   dolgu   -> #d9823f  (Kor turuncu-parlak)
#   kontur  -> #16120f  (Kor zemin, koyu kenar)
#   ara tonlar doğrusal karışır; alfa değişmez (premultiplied ARGB korunur).
#   Açık ince kontur istenirse aşağıdaki EDGE = #efe4d6 yapılabilir.
#
# Lisans: apple-cursor paketi nixpkgs'te unfree işaretli (GPL-3 + "Apple tasarımına
# türev olabilir"). Yalnız kişisel masaüstü kullanımı için.
{ pkgs }:

let
  apple = pkgs.apple-cursor;

  recolor = pkgs.writeText "kor-recolor.py" ''
    import os
    import struct
    import sys

    SRC, DST = sys.argv[1], sys.argv[2]

    # Bayt sırası BGR (Xcursor ARGB32, little-endian).
    FILL_BGR = (0x3F, 0x82, 0xD9)  # #d9823f
    EDGE_BGR = (0x0F, 0x12, 0x16)  # #16120f

    XCUR_MAGIC = b"Xcur"
    IMAGE_TYPE = 0xFFFD0002

    # macOS'ta bunlar ters: açık dolgu, koyu kontur (el, tutma, yasak). Eşleme çevrilmezse
    # koyu dolguyla boyanıp koyu zeminde kayboluyorlardı (25 Eki 2026, imleç sayfası
    # dökümünde görüldü). Piksel sayımıyla karar denendi: ince I-ışın ve ? ters döndü → adla.
    INVERTED = {"hand1", "hand2", "move", "crossed_circle", "dnd_no_drop"}

    def tint(d, inv):
        ntoc = struct.unpack_from("<I", d, 12)[0]
        for i in range(ntoc):
            typ, _sub, pos = struct.unpack_from("<III", d, 16 + 12 * i)
            if typ != IMAGE_TYPE:
                continue
            w, h = struct.unpack_from("<II", d, pos + 16)
            start = pos + 36
            for j in range(start, start + w * h * 4, 4):
                a = d[j + 3]
                if a == 0:
                    continue
                # Premultiplied -> düz renk; parlaklıktan karışım oranı t (0=dolgu, 1=kontur).
                b = d[j] * 255.0 / a
                g = d[j + 1] * 255.0 / a
                r = d[j + 2] * 255.0 / a
                t = (0.0722 * b + 0.7152 * g + 0.2126 * r) / 255.0
                if inv:
                    t = 1.0 - t
                for k in range(3):
                    f, e = FILL_BGR[k], EDGE_BGR[k]
                    d[j + k] = int(round((f + (e - f) * t) * a / 255.0))

    os.makedirs(DST, exist_ok=True)
    for name in sorted(os.listdir(SRC)):
        s = os.path.join(SRC, name)
        t = os.path.join(DST, name)
        if os.path.islink(s):
            os.symlink(os.readlink(s), t)
            continue
        with open(s, "rb") as fh:
            d = bytearray(fh.read())
        if d[:4] == XCUR_MAGIC:
            tint(d, name in INVERTED)
        with open(t, "wb") as fh:
            fh.write(d)
  '';
in
pkgs.stdenvNoCC.mkDerivation {
  pname = "kor-macos-cursors";
  version = "2.0.1-kor2";

  dontUnpack = true;
  nativeBuildInputs = [ pkgs.python3 ];

  installPhase = ''
    runHook preInstall

    theme=$out/share/icons/Kor-macOS
    mkdir -p "$theme"
    python3 ${recolor} ${apple}/share/icons/macOS/cursors "$theme/cursors"

    cat > "$theme/index.theme" <<EOF
    [Icon Theme]
    Name=Kor-macOS
    Comment=macOS imleçleri, Kor paleti (turuncu dolgu, koyu kontur)
    Inherits=hicolor
    EOF
    cp "$theme/index.theme" "$theme/cursor.theme"

    runHook postInstall
  '';

  meta = {
    description = "macOS imleçleri, Kor paletiyle yeniden renklendirilmiş";
    homepage = "https://github.com/ful1e5/apple_cursor";
    platforms = pkgs.lib.platforms.linux;
  };
}

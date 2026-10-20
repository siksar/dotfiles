# Kor Merkezi ayarları — tek kaynak (17-18 Eki 2026). GUI (home/apps/kor-center) ve korctl
# settings.json'a YALNIZ varsayılandan farklı değerleri yazar (düz anahtar → değer);
# tip, aralık ve varsayılan schema.json'da. NixOS ve HM aynı fonksiyonu çağırır.
#
#   kor = import ./lib/kor { inherit pkgs; };
#   kor = import ./lib/kor { inherit lib; };   # imports'ta: pkgs'e dokunmaz (özyineleme olmaz)
#   kor.v.hypr.gaps_in      # iç içe değerler
#   kor.get "bar.height"    # düz erişim
#   kor.stamp               # değer kümesinin özeti; canlı katman (live.lua/json) buna bağlı
#
# Tipi tutmayan değer derlemeyi DURDURMAZ: uyarıyla varsayılana düşer (GUI zaten doğrular).
{ pkgs ? null, lib ? pkgs.lib }:

let
  schema = lib.importJSON ./schema.json;
  overrides = lib.importJSON ./settings.json;

  fields = lib.concatMap (p: lib.concatMap (g: g.fields) (p.groups or [ ])) schema.pages;
  byKey = lib.listToAttrs (map (f: lib.nameValuePair f.key f) fields);

  isNum = x: builtins.isInt x || builtins.isFloat x;
  okType = f: x:
    {
      bool = builtins.isBool x;
      int = builtins.isInt x;
      float = isNum x;
      string = builtins.isString x;
      color = builtins.isString x && builtins.match "#[0-9a-fA-F]{6}([0-9a-fA-F]{2})?" x != null;
      time = builtins.isString x && builtins.match "([01][0-9]|2[0-3]):[0-5][0-9]" x != null;
      # Yalnız lib/wallpapers içindeki dosya adı; olmayan dosya inşayı durdurmasın (varsayılana düşer).
      wallpaper = builtins.isString x && (x == ""
        || (builtins.match "[A-Za-z0-9][A-Za-z0-9._-]*" x != null && builtins.pathExists (../wallpapers + "/${x}")));
      monitorMode = builtins.isString x;
      enum = lib.any (o: o.value == x) f.options;
      modules = builtins.isList x && lib.all (m: lib.any (o: o.value == m) f.options) x;
      list = builtins.isList x && lib.all builtins.isString x;
      packages = builtins.isList x && lib.all builtins.isString x;
      binds = builtins.isList x && lib.all builtins.isAttrs x;
      rules = builtins.isList x && lib.all builtins.isAttrs x;
    }.${f.type} or false;

  # Aralık dışı sayı sınıra kırpılır (elle düzenlenmiş settings.json'a karşı).
  clamp = f: x:
    if isNum x && f ? min && f ? max then lib.max f.min (lib.min f.max x) else x;

  pick = k: f:
    if overrides ? ${k} then
      let x = overrides.${k}; in
      if okType f x then clamp f x
      else lib.warn "kor: '${k}' değeri şemaya uymuyor (${f.type}), varsayılan kullanıldı" f.default
    else f.default;

  flat = lib.mapAttrs pick byKey;

  unknown = lib.filter (k: !(byKey ? ${k})) (lib.attrNames overrides);

  v = lib.foldl' (acc: k: lib.recursiveUpdate acc (lib.setAttrByPath (lib.splitString "." k) flat.${k}))
    { } (lib.attrNames flat);

  stamp = builtins.substring 0 16 (builtins.hashString "sha256" (builtins.toJSON v));

  built = { inherit stamp; values = v; };
in
lib.warnIf (unknown != [ ]) "kor: settings.json'da şemada olmayan anahtarlar yok sayıldı: ${toString unknown}" {
  inherit v flat stamp schema fields;
  get = k: flat.${k};

  # ~/.config/kor/built.json — korctl canlı katmanı buna damgalar, GUI "bekleyen" farkı buradan çıkarır.
  builtJson = pkgs.writeText "kor-built.json" (builtins.toJSON built);

  # Hyprland: require("korsettings") → iç içe değer tablosu. Canlı katman damgası tutarsa o kazanır.
  lua = ''
    -- Kor Merkezi üretti (lib/kor). Elle düzenleme: settings.json ya da GUI.
    local built = ${lib.generators.toLua { } built}
    local dir = os.getenv("XDG_STATE_HOME") or ((os.getenv("HOME") or "/home/zixar") .. "/.local/state")
    local ok, live = pcall(dofile, dir .. "/kor/live.lua")
    if ok and type(live) == "table" and live.stamp == built.stamp and type(live.values) == "table" then
      return live.values
    end
    return built.values
  '';
}

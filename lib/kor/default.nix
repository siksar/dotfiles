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
# Kurallar schema.json → validation'da; korctl aynılarını uygular. `overrides` yalnız testler
# içindir (tests/test_kor.py aynı girdiyi iki tarafa verip flat/rejected'i karşılaştırır).
{ pkgs ? null, lib ? pkgs.lib, overrides ? lib.importJSON ./settings.json }:

let
  schema = lib.importJSON ./schema.json;
  # Doğrulama kuralları şemada (schema.json → validation.types); korctl.py `check` aynı
  # bloğu okur. Kural değişikliği yalnız orada yapılır; tests/test_kor.py iki tarafı
  # aynı girdilerle karşılaştırır.
  T = schema.validation.types;

  fields = lib.concatMap (p: lib.concatMap (g: g.fields) (p.groups or [ ])) schema.pages;
  byKey = lib.listToAttrs (map (f: lib.nameValuePair f.key f) fields);

  isNum = x: builtins.isInt x || builtins.isFloat x;
  full = re: x: builtins.isString x && builtins.match re x != null;

  # Aralık dışı sayı sınıra kırpılır (elle düzenlenmiş settings.json'a karşı).
  clamp = f: x:
    if f ? min && f ? max then lib.max f.min (lib.min f.max x) else x;

  okRecord = spec: x:
    builtins.isAttrs x
    && lib.all (k: x ? ${k}) spec.required
    && lib.all (k:
      let s = spec.fields.${k} or null; v = x.${k}; in
      s != null && (
        if s.type == "bool" then builtins.isBool v
        else if s.type == "enum" then !(builtins.isBool v) && builtins.elem v s.values
        else full s.pattern v)) (builtins.attrNames x);

  # Duvar kağıdı: yalnız lib/wallpapers içindeki düz dosya (dizin ya da bağ değil).
  wallpaperFile = x:
    let p = ../wallpapers + "/${x}"; in
    builtins.pathExists p && builtins.readFileType p == "regular";

  # { ok; value; } — korctl.py check() ile birebir (enum seçeneğin kendi değerini,
  # int tam değerli float'ın tam sayısını döndürür; sayılar kırpılır).
  check = f: x:
    let
      t = f.type;
      R = T.${t} or { };
      yes = v: { ok = true; value = v; };
      no = { ok = false; value = null; };
      when = c: v: if c then yes v else no;
      opt = lib.findFirst (o: builtins.isBool o.value == builtins.isBool x && o.value == x) null (f.options or [ ]);
    in
    if t == "bool" then when (builtins.isBool x) x
    else if t == "int" then
      (if builtins.isInt x then yes (clamp f x)
       else if builtins.isFloat x && x == builtins.floor x then yes (clamp f (builtins.floor x))
       else no)
    else if t == "float" then when (isNum x) (clamp f x)
    else if lib.elem t [ "string" "monitorMode" "color" "time" ] then when (full (f.pattern or R.pattern) x) x
    else if t == "wallpaper" then when (full R.pattern x && (x == "" || wallpaperFile x)) x
    else if t == "enum" then (if opt != null then yes opt.value else no)
    else if t == "modules" then
      when (builtins.isList x && lib.all (m: lib.any (o: o.value == m) f.options) x && lib.unique x == x) x
    else if t == "list" || t == "packages" then
      when (builtins.isList x && lib.all (full (f.itemPattern or R.item)) x) x
    else if t == "binds" || t == "rules" then
      when (builtins.isList x && lib.all (okRecord R) x) x
    else no;

  results = lib.mapAttrs (k: f: check f overrides.${k}) (lib.filterAttrs (k: _: overrides ? ${k}) byKey);

  pick = k: f:
    if results ? ${k} then
      (if results.${k}.ok then results.${k}.value
       else lib.warn "kor: '${k}' değeri şemaya uymuyor (${f.type}), varsayılan kullanıldı" f.default)
    else f.default;

  rejected = lib.attrNames (lib.filterAttrs (_: r: !r.ok) results);

  flat = lib.mapAttrs pick byKey;

  unknown = lib.filter (k: !(byKey ? ${k})) (lib.attrNames overrides);

  v = lib.foldl' (acc: k: lib.recursiveUpdate acc (lib.setAttrByPath (lib.splitString "." k) flat.${k}))
    { } (lib.attrNames flat);

  stamp = builtins.substring 0 16 (builtins.hashString "sha256" (builtins.toJSON v));

  built = { inherit stamp; values = v; };
in
lib.warnIf (unknown != [ ]) "kor: settings.json'da şemada olmayan anahtarlar yok sayıldı: ${toString unknown}" {
  inherit v flat stamp schema fields check rejected;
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

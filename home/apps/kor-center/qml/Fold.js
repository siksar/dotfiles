.pragma library

// Arama katlaması — Kor Merkezi'nin tek fold'u (Sidebar, KeybindsPage). Kairos lib.js'teki
// sürümle aynı sıra: Türkçe harfler toLowerCase'TEN ÖNCE ASCII'ye iner. Ters sırada
// "İ".toLowerCase() = "i̇" (i + U+0307) olur ve "İmleç" "imlec" sorgusuyla bulunmaz.

var TR = { "ı": "i", "İ": "i", "ş": "s", "Ş": "s", "ç": "c", "Ç": "c",
           "ğ": "g", "Ğ": "g", "ö": "o", "Ö": "o", "ü": "u", "Ü": "u" };

// Küçük harf, Türkçe harfler ASCII'ye, aksanlar atılır: "Gör" ~ "gor".
function fold(s) {
    s = String(s || "").replace(/[ıİşŞçÇğĞöÖüÜ]/g, function (c) { return TR[c]; });
    return s.toLowerCase().normalize("NFKD").replace(/[̀-ͯ]/g, "");
}

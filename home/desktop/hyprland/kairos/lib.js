.pragma library

// Başlatıcının arama mantığı: eski hypr-launcher'ın (launcher.py, 21 Eki silindi) fold/match/
// calculate'inin JS hâli. Sıralama ve hesap sonuçları birebir aynı kalsın diye
// sabitler değiştirilmedi.

var TR = { "ı": "i", "İ": "i", "ş": "s", "Ş": "s", "ç": "c", "Ç": "c",
           "ğ": "g", "Ğ": "g", "ö": "o", "Ö": "o", "ü": "u", "Ü": "u" };

// Küçük harf, Türkçe harfler ASCII'ye, aksanlar atılır: "Gör" ~ "gor".
function fold(s) {
    s = String(s || "").replace(/[ıİşŞçÇğĞöÖüÜ]/g, function (c) { return TR[c]; });
    return s.toLowerCase().normalize("NFKD").replace(/[̀-ͯ]/g, "");
}

function alnum(c) { return /[a-z0-9]/.test(c); }

// 0 = eşleşmedi. Tam > baştan > kelime başı > içinde > dağınık (fzf benzeri).
function match(q, text) {
    if (!text)
        return 0;
    var i = text.indexOf(q);
    if (i === 0)
        return text.length === q.length ? 100 : 92 - Math.min(text.length, 40) * 0.1;
    if (i > 0)
        return !alnum(text[i - 1]) ? 80 : 62 - Math.min(i, 20) * 0.3;
    if (q.length < 2)
        return 0;
    var pos = 0, first = -1, bonus = 0, streak = 0;
    for (var k = 0; k < q.length; k++) {
        var j = text.indexOf(q[k], pos);
        if (j < 0)
            return 0;
        if (first < 0)
            first = j;
        streak = (j === pos && pos > 0) ? streak + 1 : 0;
        bonus += streak * 1.5;
        if (j === 0 || !alnum(text[j - 1]))
            bonus += 3;
        pos = j + 1;
    }
    return Math.min(48, 18 + 22 * q.length / (pos - first) + bonus);
}

// ── hesap makinesi: özyinelemeli iniş, eval yok ─────────────────────────────

function factorial(n) {
    if (n < 0 || n !== Math.floor(n) || n > 170)
        throw "fact";
    var r = 1;
    for (var i = 2; i <= n; i++) r *= i;
    return r;
}

var FUNCS = {
    sqrt: Math.sqrt, kok: Math.sqrt, sin: Math.sin, cos: Math.cos, tan: Math.tan,
    asin: Math.asin, acos: Math.acos, atan: Math.atan, log: Math.log, log2: Math.log2,
    log10: Math.log10, exp: Math.exp, floor: Math.floor, ceil: Math.ceil, abs: Math.abs,
    round: Math.round, radians: function (x) { return x * Math.PI / 180; },
    degrees: function (x) { return x * 180 / Math.PI; }, factorial: factorial
};
var CONSTS = { pi: Math.PI, e: Math.E, tau: 2 * Math.PI };

function parse(src) {
    var toks = src.match(/\d+(?:\.\d+)?|\*\*|\/\/|[a-z_]+|[-+*/%()]/g) || [];
    if (toks.join("") !== src.replace(/\s+/g, ""))
        throw "tok";
    var p = 0;
    function peek() { return toks[p]; }
    function eat(t) { if (toks[p] !== t) throw "exp " + t; p++; }

    function expr() {
        var v = term();
        while (peek() === "+" || peek() === "-")
            v = toks[p++] === "+" ? v + term() : v - term();
        return v;
    }
    function term() {
        var v = unary();
        while (["*", "/", "//", "%"].indexOf(peek()) >= 0) {
            var op = toks[p++], r = unary();
            if (op === "*") v *= r;
            else if (op === "/") v /= r;
            else if (op === "//") v = Math.floor(v / r);
            else v = v - r * Math.floor(v / r);
        }
        return v;
    }
    function unary() {
        if (peek() === "-") { p++; return -unary(); }
        if (peek() === "+") { p++; return unary(); }
        return power();
    }
    // Sağdan birleşir; Python'daki gibi -2**2 = -4.
    function power() {
        var b = atom();
        if (peek() === "**") { p++; return Math.pow(b, unary()); }
        return b;
    }
    function atom() {
        var t = toks[p++];
        if (t === undefined) throw "eof";
        if (t === "(") { var v = expr(); eat(")"); return v; }
        if (/^\d/.test(t)) return parseFloat(t);
        if (FUNCS.hasOwnProperty(t)) { eat("("); var a = expr(); eat(")"); return FUNCS[t](a); }
        if (CONSTS.hasOwnProperty(t)) return CONSTS[t];
        throw "atom " + t;
    }
    var out = expr();
    if (p !== toks.length)
        throw "trail";
    return out;
}

// İfade gibi görünüyorsa { value, shown } döner, yoksa null.
function calculate(text) {
    var s = String(text || "").trim();
    var forced = s.indexOf("=") === 0;
    s = s.replace(/^=+/, "").trim();
    if (!s || !/\d|pi|tau/.test(s))
        return null;
    if (!forced && !/[-+*/^%×÷()]|sqrt|kok|sin|cos|tan|log|exp/.test(s))
        return null;
    if (!/^[\d\s.,+\-*/^%×÷()a-z_]+$/.test(s))
        return null;
    var comma = s.indexOf(",") >= 0 && s.indexOf(".") < 0; // Türkçe ondalık: 3,5*2
    s = s.replace(/×/g, "*").replace(/÷/g, "/").replace(/\^/g, "**");
    if (comma)
        s = s.replace(/,/g, ".");
    var v;
    try { v = parse(s); } catch (e) { return null; }
    if (typeof v !== "number" || !isFinite(v))
        return null;
    var out = (Number.isInteger(v) && Math.abs(v) < 1e15) ? String(v) : String(Number(v.toPrecision(12)));
    return { value: out, shown: comma ? out.replace(".", ",") : out };
}

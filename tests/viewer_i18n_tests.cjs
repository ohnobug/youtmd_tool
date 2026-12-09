"use strict";
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const vm = require("node:vm");
const helperPath = path.join(__dirname, "../web/viewer-i18n.js");
const source = fs.readFileSync(helperPath, "utf8");
let checks = 0;
function equal(actual, expected, message) { assert.deepEqual(actual, expected, message); checks++; }
function ok(value, message) { assert.ok(value, message); checks++; }
class Element {
  constructor(tagName, attributes = {}, children = []) {
    this.tagName = tagName; this.attributes = {...attributes}; this.children = children;
    this.textContent = "original text"; this.value = "用户文字 D:\\資料\\📄.txt key=AbC HRESULT=0x80070005";
    Object.defineProperty(this, "innerHTML", {set() {throw Error("HTML injection sink used");}});
  }
  hasAttribute(name) { return Object.hasOwn(this.attributes, name); }
  getAttribute(name) { return this.attributes[name] ?? null; }
  setAttribute(name, value) { assert.notEqual(name, "value"); this.attributes[name] = value; }
  matches(selector) { return selector.split(",").some(part => this.hasAttribute(part.slice(1, -1))); }
  querySelectorAll(selector) { return this.children.flatMap(child => [...(child.matches(selector) ? [child] : []), ...child.querySelectorAll(selector)]); }
}
function load({lang, language = "zh-CN", document, withWindow = true} = {}) {
  const surface = {navigator: {language}, location: {search: lang === undefined ? "" : `?lang=${encodeURIComponent(lang)}`}, document};
  const context = vm.createContext({...surface, URLSearchParams, module: {exports: {}}, ...(withWindow ? {window: surface} : {})});
  const before = new Set(Object.keys(withWindow ? surface : context));
  vm.runInContext(source, context, {filename: helperPath});
  const global = withWindow ? surface : context;
  equal(Object.keys(global).filter(key => !before.has(key)), ["DesktopViewerI18n"], "one public global only");
  equal(context.module.exports, global.DesktopViewerI18n, "CommonJS and browser API agree");
  equal(Object.keys(global.DesktopViewerI18n).sort(), ["applyStatic", "direction", "locale", "t"], "small public API");
  return global.DesktopViewerI18n;
}
const expected = {
  "zh-CN": ["桌面直播", "文件传输失败，请重试"],
  "zh-TW": ["桌面直播", "檔案傳輸失敗，請重試"],
  en: ["Desktop live", "File transfer failed. Please try again"],
  ru: ["Трансляция рабочего стола", "Не удалось передать файл. Повторите попытку"],
  es: ["Escritorio en directo", "Error al transferir el archivo. Inténtalo de nuevo"],
  ja: ["デスクトップ配信", "ファイル転送に失敗しました。もう一度お試しください"],
  ar: ["بث سطح المكتب", "فشل نقل الملف. حاول مجددًا"]
};
const rows = source.split(/\r?\n/).filter(line => /^\s+\["/.test(line)).map(line => JSON.parse(line.trim().replace(/,$/, "")));
equal(new Set(rows.map(row => row[0])).size, rows.length, "no duplicate fixed source messages");
ok(rows.length >= 70, "viewer labels and all current errors covered");
const placeholderKeys = text => [...text.matchAll(/\{([A-Za-z_][A-Za-z0-9_]*)\}/g)].map(match => match[1]).sort();
for (const row of rows) {
  equal(row.length, 7, `seven locale columns for ${row[0]}`);
  for (const text of row) {
    ok(typeof text === "string" && text.length > 0, `nonempty translation for ${row[0]}`);
    equal(placeholderKeys(text), placeholderKeys(row[0]), `same data placeholders for ${row[0]}`);
  }
}
for (const [lang, texts] of Object.entries(expected)) {
  const doc = {nodeType: 9, documentElement: {}, querySelectorAll: () => []};
  const api = load({lang, language: "ru-RU", document: doc});
  equal(api.locale, lang, "URL locale overrides browser language");
  equal(api.direction, lang === "ar" ? "rtl" : "ltr", "Arabic direction only");
  equal(doc.documentElement, {lang, dir: api.direction}, "document language is applied at load");
  equal(api.t("桌面直播"), texts[0], `title in ${lang}`);
  equal(api.t("文件传输失败，请重试"), texts[1], `error in ${lang}`);
  for (const row of rows) equal(api.t(row[0]), row[Object.keys(expected).indexOf(lang)], `${lang}: ${row[0]}`);
  const name = "文件{target}<img onerror=alert(1)>$&📁.txt", target = "D:\\桌面\\資料 key=ABC HRESULT=0x80070005";
  const values = Object.freeze({name, target, percent: 0});
  const saved = api.t("已保存到 {target}：{name}", values);
  ok(saved.includes(name) && saved.includes(target), "opaque filename/path/key/HRESULT preserved exactly");
  equal(api.t("{name} · {percent}% → {target}", values), `${name} · 0% → ${target}`, "zero and Unicode in progress survive");
  equal(api.t("{name} · {percent}% → {target}", {name}), `${name} · {percent}% → {target}`, "absent data stays as explicit placeholder");
  equal(api.t("未知错误 0x80070005 D:\\文件\\name.txt?key=ABC"), "未知错误 0x80070005 D:\\文件\\name.txt?key=ABC", "unknown diagnostics are not partially translated");
  equal(api.t("{name}", Object.create({name: "inherited"})), "{name}", "inherited data is not interpolated");
  equal(api.t("{name}", {name: "{name}"}), "{name}", "interpolation is one pass");
  equal(api.t("{name}", null), "{name}", "null placeholder object is safe");
  const field = new Element("TEXTAREA", {"data-i18n-text": "发送", "data-i18n-placeholder": "输入或长按粘贴文字", "data-i18n-aria-label": "发送到远程电脑的文字"});
  const input = new Element("INPUT", {"data-i18n-text": "取消", "data-i18n-placeholder": "输入或长按粘贴文字"});
  const raw = new Element("SPAN", {}, []); raw.textContent = name;
  const label = new Element("SPAN", {"data-i18n-text": "桌面直播", "data-i18n-title": "文件传输失败，请重试", "data-i18n-aria-label": "控制桌面"});
  const hostile = new Element("SPAN", {"data-i18n-text": "<img src=x onerror=alert(1)>"});
  const root = new Element("DIV", {"data-i18n-title": "直播工具"}, [field, input, raw, label, hostile]);
  root.ownerDocument = doc;
  const fieldBefore = [field.value, field.textContent, input.value, input.textContent];
  api.applyStatic(root);
  equal([field.value, field.textContent, input.value, input.textContent], fieldBefore, "input values and textarea content stay untouched");
  equal(field.getAttribute("placeholder"), api.t("输入或长按粘贴文字"), "safe textarea placeholder");
  equal(field.getAttribute("aria-label"), api.t("发送到远程电脑的文字"), "safe textarea accessible name");
  equal(label.textContent, texts[0], "static text is localized");
  equal(label.getAttribute("title"), texts[1], "static title is localized");
  equal(root.getAttribute("title"), api.t("直播工具"), "subtree root attributes are included");
  equal(raw.textContent, name, "unmarked dynamic content is untouched");
  equal(hostile.textContent, "<img src=x onerror=alert(1)>", "HTML-looking source becomes plain text");
  api.applyStatic(root);
  equal(label.textContent, texts[0], "static application is idempotent");
  equal(label.getAttribute("data-i18n-text"), "桌面直播", "CN source marker is retained");
  doc.querySelectorAll = selector => root.querySelectorAll(selector);
  api.applyStatic();
  equal(label.textContent, texts[0], "default document root works");
}
for (const [language, expectedLocale] of Object.entries({"zh-CN": "zh-CN", "zh-Hans-SG": "zh-CN", zh: "zh-CN", "zh-TW": "zh-TW", "zh-Hant": "zh-TW", "zh-HK": "zh-TW", "en-US": "en", "ru-RU": "ru", "es-MX": "es", "ja-JP": "ja", "ar-EG": "ar", "fr-FR": "en", "zh-XX": "en"})) equal(load({language}).locale, expectedLocale, `navigator ${language}`);
equal(load({lang: "ZH-tw"}).locale, "zh-TW", "case-insensitive supported URL code");
for (const lang of ["fr", "en-US", "", "<script>", "../../ar"]) equal(load({lang, language: "zh-TW"}).locale, "en", `unsupported explicit locale ${lang} falls back to en`);
const nodeAPI = load({withWindow: false, language: undefined});
equal(nodeAPI.t("{name}", {name: "data"}), "data", "Node without browser window works");
nodeAPI.applyStatic(null); checks++;
const commonJS = require(helperPath);
equal(typeof commonJS.t, "function", "normal Node require export");
// Source coverage is independent of the dictionary: every current CN string in the
// viewer's user-facing HTML/JS must have a translation, except the two old template
// expressions which the caller replaces with explicit data placeholders.
const known = new Set(rows.map(row => row[0]));
for (const name of ["viewer.html", "control.js", "viewer-dock.js", "reader.js", "newviewer-canvas.js"]) {
  const text = fs.readFileSync(path.join(__dirname, "../web", name), "utf8");
  // Tokenize every quoted string first, including those without Han characters,
  // so a closing quote cannot be mistaken for the start of the next string.
  for (const match of text.matchAll(/"((?:\\.|[^"\\\r\n])*)"/gu)) {
    const value = JSON.parse(match[0]);
    if (/\p{Script=Han}/u.test(value)) ok(known.has(value), `${name} untranslated fixed source: ${value}`);
  }
  const markup = text.replace(/<(script|style)\b[^>]*>[\s\S]*?<\/\1>/gi, "");
  if (name.endsWith(".html")) for (const match of markup.matchAll(/>([^<>]*)</g)) {
    const value = match[1].trim();
    if (/\p{Script=Han}/u.test(value)) ok(known.has(value), `${name} untranslated static text: ${value}`);
  }
}
console.log(`PASS ${checks} viewer i18n locale/direction/coverage/placeholder/safe DOM/data-preservation checks (${rows.length} fixed sources, 7 languages)`);

// Run with: node --test tests/clock.test.js
const test = require("node:test");
const assert = require("node:assert");
const fs = require("node:fs");
const path = require("node:path");
const clock = require("../clock.js");

const root = path.join(__dirname, "..");
const html = fs.readFileSync(path.join(root, "index.html"), "utf8");

test("page says Hello world", () => {
  assert.match(html, /<h1[^>]*>\s*Hello world\s*<\/h1>/);
});

test("page loads the clock script with a relative link", () => {
  assert.match(html, /<script src="\.\/clock\.js"/);
});

test("page has a message for visitors without JavaScript", () => {
  assert.match(html, /<noscript>[\s\S]*JavaScript[\s\S]*<\/noscript>/);
});

test("formatTime uses the visitor's locale and time zone, with seconds", () => {
  const d = new Date(2026, 11, 7, 9, 5, 7);
  assert.strictEqual(
    clock.formatTime(d),
    d.toLocaleTimeString(undefined, { hour: "2-digit", minute: "2-digit", second: "2-digit" })
  );
  assert.match(clock.formatTime(d), /07/);
});

test("render writes the time text and a machine-readable datetime", () => {
  const el = { textContent: "", attrs: {}, setAttribute(k, v) { this.attrs[k] = v; } };
  const d = new Date(2026, 11, 7, 9, 5, 7);
  clock.render(el, d);
  assert.strictEqual(el.textContent, clock.formatTime(d));
  assert.strictEqual(el.attrs.datetime, d.toISOString());
});

test("start renders immediately and then every second", () => {
  const el = { textContent: "", setAttribute() {} };
  let interval, fn;
  const fakeSetInterval = (f, ms) => { fn = f; interval = ms; return 1; };
  let now = new Date(2026, 11, 7, 9, 5, 7);
  clock.start(el, () => now, fakeSetInterval);
  const first = el.textContent;
  assert.strictEqual(first, clock.formatTime(now));
  assert.strictEqual(interval, 1000);
  now = new Date(2026, 11, 7, 9, 5, 8);
  fn();
  assert.notStrictEqual(el.textContent, first);
  assert.strictEqual(el.textContent, clock.formatTime(now));
});

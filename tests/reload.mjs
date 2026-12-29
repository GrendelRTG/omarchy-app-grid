// node tests/reload.mjs
// Omarchy's Quickshell rewrites a bare `import QtQuick` as it loads a file and
// then serves that copy until the shell restarts, so a plugin update would
// change nothing. A version number keeps a file out of that.
import { readFileSync, readdirSync } from "node:fs"
import assert from "node:assert/strict"

const repo = new URL("../", import.meta.url)
const files = ["", "wm/"].flatMap(dir => readdirSync(new URL(dir || ".", repo))
  .filter(name => name.endsWith(".qml")).map(name => dir + name))
assert.ok(files.includes("LauncherView.qml") && files.includes("wm/HyprlandWm.qml"))
for (const file of files) {
  const text = readFileSync(new URL(file, repo), "utf8")
  assert.match(text, /^import QtQuick 6\.0$/m, file)
  assert.doesNotMatch(text, /^[ \t]*import[ \t]+QtQuick(?=[ \t]*(?:as[ \t]|;|\/\/|\/\*|$))/m, file)
}
console.log("ok reload")

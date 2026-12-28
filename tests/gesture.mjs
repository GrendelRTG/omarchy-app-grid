// node tests/gesture.mjs   (needs lua)
// Runs the real hypr/launcher-gesture.lua against a fake `hl` that applies
// Hyprland 0.57's rules (TrackpadGestures.cpp): a taken slot rejects the new
// gesture, and unsetting a missing one is an error as well.
import { execFileSync } from "node:child_process"
import { mkdtempSync, mkdirSync, writeFileSync, rmSync } from "node:fs"
import { tmpdir } from "node:os"
import { join } from "node:path"
import { fileURLToPath } from "node:url"
import assert from "node:assert/strict"

const snippet = fileURLToPath(new URL("../hypr/launcher-gesture.lua", import.meta.url))
const harness = `
local set, errors = {}, 0
hl = { dsp = {}, dispatch = function() end }
function hl.gesture(g)
  if g.action == "unset" then
    if set[g.direction] then set[g.direction] = nil else errors = errors + 1 end
  elseif set[g.direction] or set.vertical then errors = errors + 1
  else set[g.direction] = type(g.action) == "table" and "grid" or g.action end
end
if arg[1] == "defaults" then
  package.loaded["default.hypr.gestures"] = true
  hl.gesture({ direction = "up", action = "special" })
  hl.gesture({ direction = "down", action = "menu" })
end
dofile(arg[2])
dofile(arg[3])
print((set.up or "-") .. " " .. (set.down or "-") .. " " .. errors)
`
const home = mkdtempSync(join(tmpdir(), "app-grid-gesture-"))
try {
  mkdirSync(join(home, ".config/hypr"), { recursive: true })
  const input = join(home, ".config/hypr/input.lua")
  const main = join(home, "harness.lua")
  writeFileSync(main, harness)
  const run = (defaults, user = "") => {
    writeFileSync(input, user)
    return execFileSync("lua", [main, defaults ? "defaults" : "none", input, snippet],
      { encoding: "utf8", env: { PATH: process.env.PATH, HOME: home } }).trim()
  }
  const unset = d => `hl.gesture({ direction = "${d}", action = "unset" })\n`

  assert.equal(run(false), "grid grid 0", "Omarchy 4.5 and older, or defaults turned off")
  assert.equal(run(true), "grid grid 0", "Omarchy 4.6 defaults")
  assert.equal(run(true, "-- " + unset("up") + "-- " + unset("down")), "grid grid 0", "commented-out example")
  assert.equal(run(true, unset("up") + unset("down")), "grid grid 0", "user already unset both")
  assert.equal(run(true, `for _, d in ipairs({ "up", "down" }) do hl.gesture({ direction = d, action = "unset" }) end`),
    "grid grid 0", "user already unset both in a loop")
  assert.equal(run(true, unset("up")), "grid grid 0", "user unset only one")
  assert.equal(run(true, unset("up") + `hl.gesture({ direction = "up", action = "mine" })`),
    "mine grid 1", "a swipe the user bound is kept")
  assert.equal(run(true, unset("up") + unset("down") + `hl.gesture({ direction = "vertical", action = "workspace" })`),
    "- - 2", "a vertical swipe the user bound is kept")
} finally {
  rmSync(home, { recursive: true, force: true })
}
console.log("ok")

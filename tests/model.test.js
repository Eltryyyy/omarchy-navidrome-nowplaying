// node tests/model.test.js
const fs = require("fs"), path = require("path"), assert = require("assert")
const src = fs.readFileSync(path.join(__dirname, "..", "Model.js"), "utf8").replace(/^\.pragma library\s*/, "")
const m = { exports: {} }; new Function("module", src)(m); const M = m.exports

const tracker = '<img src="https://example.invalid/tracker">'
const raw = JSON.stringify({ me: "ameona", entries: [
  { title: tracker, artist: "<b>x</b>", album: "A", coverArt: "al-1", username: "ameona", playerName: "Symfonium", minutesAgo: 2 },
  { title: "Other", artist: "Y", coverArt: "../../etc", username: "guest", playerName: "web", minutesAgo: 0 },
  { title: "x".repeat(5000), username: "guest", minutesAgo: "NaN" },
  "junk", null
]})

let r = M.parse(raw, true)
assert.strictEqual(r.state, "ok")
assert.strictEqual(r.current.title, tracker, "markup stays as literal text (QML sinks are PlainText)")
assert.strictEqual(r.current.username, "ameona")
assert.strictEqual(r.others.length, 0)

r = M.parse(raw, false)
assert.strictEqual(r.current.title, "Other", "most recent first when showing everyone")
assert.strictEqual(r.current.coverArt, "", "path-shaped cover ids rejected")
assert.ok(r.others.every(e => e.title.length <= 200), "titles capped")
assert.ok(r.others.every(e => Number.isFinite(e.minutesAgo)))

assert.strictEqual(M.parse('{"error":"noconfig"}', true).state, "noconfig")
assert.strictEqual(M.parse('{"error":"<script>"}', true).state, "badresponse")
assert.strictEqual(M.parse('{"error":"server","message":"' + "m".repeat(999) + '"}', true).message.length, 160)
assert.strictEqual(M.parse("not json", true).state, "badresponse")
assert.strictEqual(M.parse('{"me":"ameona","entries":[]}', true).state, "idle")
assert.strictEqual(M.clip("a\u0000b\nc", 10), "a b c", "control chars stripped")
console.log("model tests: ok")

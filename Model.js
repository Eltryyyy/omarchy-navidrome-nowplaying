.pragma library

// Pure helpers for the Navidrome widget, kept free of QML so tests can run
// them under node. Everything here treats helper output as untrusted.

function clip(value, max) {
  if (value === undefined || value === null) return ""
  var s = String(value).replace(/[\u0000-\u001f\u007f]/g, " ").trim()
  return s.length > max ? s.slice(0, max) : s
}

function cleanEntry(e) {
  if (!e || typeof e !== "object") return null
  var mins = Number(e.minutesAgo)
  var cover = clip(e.coverArt, 80)
  return {
    title: clip(e.title, 200),
    artist: clip(e.artist, 200),
    album: clip(e.album, 200),
    coverArt: /^[A-Za-z0-9_-]{1,80}$/.test(cover) ? cover : "",
    username: clip(e.username, 64),
    playerName: clip(e.playerName, 64),
    minutesAgo: isFinite(mins) && mins >= 0 ? Math.floor(Math.min(mins, 100000)) : 0
  }
}

// Parse the helper's stdout. Returns { state, error, message, current, others }.
// state: "ok" | "idle" | "noconfig" | "unreachable" | "server" | "badresponse"
function parse(raw, onlyMe) {
  var data
  try {
    data = JSON.parse(String(raw || "").slice(0, 262144))
  } catch (e) {
    return { state: "badresponse", message: "", current: null, others: [] }
  }
  if (!data || typeof data !== "object")
    return { state: "badresponse", message: "", current: null, others: [] }

  if (data.error) {
    var known = ["noconfig", "unreachable", "server", "badresponse"]
    var state = known.indexOf(data.error) >= 0 ? data.error : "badresponse"
    return { state: state, message: clip(data.message, 160), current: null, others: [] }
  }

  var me = clip(data.me, 64)
  var list = Array.isArray(data.entries) ? data.entries.slice(0, 10) : []
  var entries = []
  for (var i = 0; i < list.length; i++) {
    var c = cleanEntry(list[i])
    if (c && (c.title || c.artist)) entries.push(c)
  }
  entries.sort(function(a, b) { return a.minutesAgo - b.minutesAgo })

  var mine = entries.filter(function(e) { return e.username === me })
  var current = onlyMe ? (mine[0] || null) : (entries[0] || null)
  var others = onlyMe ? [] : entries.filter(function(e) { return e !== current }).slice(0, 4)

  return { state: current ? "ok" : "idle", message: "", current: current, others: others }
}

function barLabel(entry) {
  if (!entry) return ""
  return entry.title + (entry.artist ? "  ·  " + entry.artist : "")
}

if (typeof module !== "undefined") module.exports = { clip: clip, cleanEntry: cleanEntry, parse: parse, barLabel: barLabel }

#!/usr/bin/env bash
# bash tests/fetch.test.sh — runs fetch.sh against a throwaway fake Subsonic server.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd); helper="$here/../fetch.sh"
tmp=$(mktemp -d); trap 'kill $srv 2>/dev/null; rm -rf "$tmp"' EXIT
mkdir -p "$tmp/conf/omarchy" "$tmp/www/rest"
cat > "$tmp/www/rest/getNowPlaying.view" <<'J'
{"subsonic-response":{"status":"ok","nowPlaying":{"entry":{"title":"<img src=\"https://example.invalid/t\">","artist":"A","album":"B","coverArt":"al-9","username":"me","playerName":"web","minutesAgo":1}}}}
J
port=$((20000 + RANDOM % 20000))
python3 -m http.server -b 127.0.0.1 -d "$tmp/www" "$port" >/dev/null 2>&1 & srv=$!
sleep 0.7
export XDG_CONFIG_HOME="$tmp/conf" XDG_CACHE_HOME="$tmp/cache"

out=$("$helper"); [[ $(jq -r .error <<<"$out") == noconfig ]] || { echo "FAIL noconfig: $out"; exit 1; }

printf 'NAVIDROME_URL=http://127.0.0.1:%s/\nNAVIDROME_USER="me"\nNAVIDROME_PASS=p$(touch %s/pwned)\n' "$port" "$tmp" > "$tmp/conf/omarchy/navidrome.env"
out=$("$helper")
[[ ! -e $tmp/pwned ]] || { echo "FAIL: config was executed"; exit 1; }
[[ $(jq -r '.entries[0].title' <<<"$out") == '<img src="https://example.invalid/t">' ]] || { echo "FAIL parse: $out"; exit 1; }
[[ $(jq -r '.entries | type' <<<"$out") == array ]] || { echo "FAIL single entry not normalised"; exit 1; }
"$helper" cover '../../etc/passwd' && { echo "FAIL: bad cover id accepted"; exit 1; }

# Covers: a trailing slash on XDG_CACHE_HOME must still give the path the widget expects.
# A real 1x1 PNG, so `file` sees an image.
base64 -d > "$tmp/www/rest/getCoverArt.view" <<<'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAAAAAA6fptVAAAACklEQVR4nGMAAgAABQABZwbLgQAAAABJRU5ErkJggg=='
cp "$helper" "$tmp/noexec.sh"; chmod -x "$tmp/noexec.sh"
got=$(XDG_CACHE_HOME="$tmp/cache/" bash "$tmp/noexec.sh" cover al-9) || { echo "FAIL: non-executable helper via bash"; exit 1; }
[[ $got == "$tmp/cache/omarchy-navidrome/cover-al-9.img" && -s $got ]] || { echo "FAIL cover path: $got"; exit 1; }
printf 'not an image' > "$tmp/www/rest/getCoverArt.view"
"$helper" cover al-bad >/dev/null && { echo "FAIL: non-image cover kept"; exit 1; }

printf 'NAVIDROME_URL=http://127.0.0.1:1\nNAVIDROME_USER=me\nNAVIDROME_PASS=p\n' > "$tmp/conf/omarchy/navidrome.env"
[[ $(jq -r .error <<<"$("$helper")") == unreachable ]] || { echo "FAIL unreachable"; exit 1; }
echo "fetch tests: ok"

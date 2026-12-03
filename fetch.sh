#!/usr/bin/env bash
# Navidrome helper for the ameona.navidrome bar widget.
#
#   fetch.sh            print now-playing as compact JSON
#   fetch.sh cover ID   cache that cover art (128px) and print its file path
#
# Credentials live in ~/.config/omarchy/navidrome.env (mode 600):
#   NAVIDROME_URL=https://music.example.com
#   NAVIDROME_USER=me
#   NAVIDROME_PASS=secret
# The file is parsed, never sourced. Auth uses the Subsonic salted token, and
# the request URL goes to curl on stdin (-K -) so the token never shows up in
# the process list.
set -uo pipefail

conf="${XDG_CONFIG_HOME:-$HOME/.config}/omarchy/navidrome.env"
cache_root="${XDG_CACHE_HOME:-$HOME/.cache}"
cache="${cache_root%/}/omarchy-navidrome"

out_error() { jq -cn --arg e "$1" '{error: $e}'; exit 0; }

[[ -r $conf ]] || out_error noconfig

url="" user="" pass=""
while IFS= read -r line || [[ -n $line ]]; do
  line="${line%$'\r'}"
  [[ $line =~ ^[[:space:]]*# || $line != *=* ]] && continue
  key="${line%%=*}" val="${line#*=}"
  key="${key//[[:space:]]/}"
  # Allow optional surrounding quotes.
  if [[ $val =~ ^\"(.*)\"$ || $val =~ ^\'(.*)\'$ ]]; then val="${BASH_REMATCH[1]}"; fi
  case $key in
    NAVIDROME_URL) url="$val" ;;
    NAVIDROME_USER) user="$val" ;;
    NAVIDROME_PASS) pass="$val" ;;
  esac
done < "$conf"

url="${url%/}"
[[ -n $url && -n $user && -n $pass ]] || out_error noconfig
[[ $url =~ ^https?://[^[:space:]\"\\]+$ ]] || out_error noconfig

enc() { jq -rn --arg v "$1" '$v|@uri'; }

salt=$(head -c 12 /dev/urandom | od -An -tx1 | tr -d ' \n')
token=$(printf '%s%s' "$pass" "$salt" | md5sum | cut -d' ' -f1)
auth="u=$(enc "$user")&t=$token&s=$salt&v=1.16.1&c=omarchy-bar"

# curl with the URL on stdin; extra args pass straight through.
fetch() {
  local endpoint="$1" query="$2"; shift 2
  printf 'url = "%s/rest/%s?%s&%s"\n' "$url" "$endpoint" "$auth" "$query" |
    curl -K - -fsS --max-time 8 --proto '=http,https' "$@"
}

if [[ ${1:-} == cover ]]; then
  id="${2:-}"
  [[ $id =~ ^[A-Za-z0-9_-]{1,80}$ ]] || exit 1
  mkdir -p "$cache" && chmod 700 "$cache"
  dest="$cache/cover-$id.img"
  if [[ ! -s $dest ]]; then
    tmp=$(mktemp "$cache/.dl.XXXXXX") || exit 1
    if fetch getCoverArt.view "id=$id&size=128" --max-filesize 2097152 -o "$tmp" &&
       [[ $(file -b --mime-type "$tmp") == image/* ]]; then
      mv -f "$tmp" "$dest"
    else
      rm -f "$tmp"; exit 1
    fi
    # Keep the cache small: newest 60 covers.
    ls -1t "$cache"/cover-*.img 2>/dev/null | tail -n +61 | xargs -r rm -f
  fi
  printf '%s\n' "$dest"
  exit 0
fi

body=$(fetch getNowPlaying.view "f=json" --max-filesize 262144) || out_error unreachable

# Reduce to the fields the widget shows, trimmed and typed.
jq -c --arg me "$user" '
  def s($n): (. // "") | tostring | .[0:$n];
  .["subsonic-response"] as $r
  | if ($r | type) != "object" then {error: "badresponse"}
    elif $r.status != "ok" then {error: "server", message: ($r.error.message | s(160))}
    else {
      me: $me,
      entries: [
        ($r.nowPlaying.entry // [])
        | (if type == "array" then .[] else . end)
        | select(type == "object")
        | {
            title: (.title | s(200)),
            artist: (.artist | s(200)),
            album: (.album | s(200)),
            coverArt: (.coverArt | s(80)),
            username: (.username | s(64)),
            playerName: (.playerName | s(64)),
            minutesAgo: ((.minutesAgo // 0) | tonumber? // 0)
          }
      ] | sort_by(.minutesAgo) | .[0:10]
    } end
' <<<"$body" 2>/dev/null || out_error badresponse

# Navidrome Now Playing

An Omarchy shell bar widget that shows what's playing on your
[Navidrome](https://www.navidrome.org/) server, from any device: your phone,
the web UI, or a desktop client.

- **Bar:** a music note plus "Title · Artist". Long titles scroll like a ticker.
- **Left click:** a popup with the cover art, album, the player it's on, and how long ago the song started.
- **Middle click:** checks the server right away.
- If a media player is running on this computer (Feishin, a browser tab, etc.), the popup also shows previous, play/pause and next buttons for it. Navidrome's API can't control playback on other devices.

## Requirements

- Omarchy with the Quickshell-based `omarchy-shell`
- `bash`, `curl`, `jq`, `file`, `md5sum` (all included in a standard Omarchy install)
- A Navidrome account that can log in with a username and password. Servers behind
  a forward-auth proxy (Authelia, Authentik, etc.) on `/rest/` won't work.

## Install

1. Install the plugin:

   ```sh
   omarchy plugin add https://github.com/Eltryyyy/omarchy-navidrome-nowplaying --enable
   ```

   This clones it into `~/.config/omarchy/plugins/ameona.navidrome/` and puts it on
   the bar next to the clock (`centerEnd`). Update later with
   `omarchy plugin update ameona.navidrome`.

2. Create `~/.config/omarchy/navidrome.env` with your server details:

   ```sh
   NAVIDROME_URL=https://music.example.com
   NAVIDROME_USER=yourname
   NAVIDROME_PASS=yourpassword
   ```

   ```sh
   chmod 600 ~/.config/omarchy/navidrome.env
   ```

3. Move it if you like, e.g. `omarchy bar move ameona.navidrome --section right`.
   If you installed without `--enable`, add it with `omarchy plugin enable ameona.navidrome`.

4. Check that it can reach your server:

   ```sh
   bash ~/.config/omarchy/plugins/ameona.navidrome/fetch.sh
   ```

   - `{"me":"yourname","entries":[...]}`: working (`entries` is empty when nothing is playing).
   - `{"error":"noconfig"}`: the env file is missing, or one of its three values is empty or invalid.
   - `{"error":"unreachable"}`: wrong URL, the server is down, or a proxy is blocking `/rest/`.
   - `{"error":"server","message":"..."}`: Navidrome rejected the request, usually because of a wrong username or password.

The widget stays hidden while nothing is playing. Start a song and it shows up
within one poll interval (15 seconds by default).

## Settings

Set these on the widget's entry in `~/.config/omarchy/shell.json`, for example
`{ "id": "ameona.navidrome", "interval": 30 }`:

| Key             | Default | What it does                                                   |
|-----------------|---------|----------------------------------------------------------------|
| `poll`          | `true`  | Check the server in the background. Off = middle-click only.   |
| `interval`      | `15`    | Seconds between checks (5–300).                                |
| `onlyMe`        | `true`  | Only show your own listening. Off = also list other users.     |
| `hideWhenIdle`  | `true`  | Hide the widget when nothing is playing.                       |
| `scroll`        | `true`  | Scroll titles that don't fit like a ticker.                    |
| `maxLabelWidth` | `220`   | Width of the title on the bar, in pixels (80–400).             |

## Privacy and security

- **Network use:** the widget only talks to the server in your env file. While
  `poll` is on, it checks every `interval` seconds, and it never contacts anything else.
- **Your password:** it stays in the env file. The file is read as plain
  `KEY=value` lines and is never run as a script. Each request uses Navidrome's salted
  token instead of the password, and the request goes to `curl` through stdin, so the
  token never appears in the process list.
- **Use `https://`.** Plain `http://` is fine on a home network, but over the
  internet the login token would travel unencrypted.
- **Server data is shown as text only.** Song titles and other details from the server
  never go into a shell command, and are cut to a maximum length. A title like
  `<img src=…>` appears as plain text and loads nothing.
- **Cover art cache:** covers are saved at 128px in
  `${XDG_CACHE_HOME:-~/.cache}/omarchy-navidrome/`, which keeps the newest 60.
  A cover is only kept if it's a real image under 2 MB.

## License

MIT. See [LICENSE](LICENSE).

## Development

```sh
node tests/model.test.js     # parsing and validation, including HTML-like titles
bash tests/fetch.test.sh     # the helper, against a temporary fake Subsonic server
```

After you edit a `.qml` file, run `omarchy restart shell`. The shell's automatic
reload keeps running the old version of the QML.

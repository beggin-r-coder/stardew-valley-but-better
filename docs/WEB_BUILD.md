# Web build (GitHub Pages)

The browser build is for **testing**, not release. It lets anyone try the
current build from a link on a desktop or phone, without installing anything.

URL once Pages is enabled: `https://beggin-r-coder.github.io/stardew-valley-but-better/`

| Loader | Desktop | Phone (landscape) |
|---|---|---|
| ![](screenshots/web_01_loader.png) | ![](screenshots/web_02_desktop_playing.png) | ![](screenshots/web_03_phone_landscape.png) |

## One-time setup

1. On GitHub open **Settings → Pages**.
2. Under *Build and deployment*, set **Source** to **GitHub Actions**.
3. Push a commit, or run the **Web build (GitHub Pages)** workflow from the Actions tab.

The repository is public, so the page is public too.

## How it works

| Piece | File |
|---|---|
| Export preset "Web": single-threaded, so GitHub Pages needs no COOP/COEP headers; VRAM compression for desktop and mobile | `export_presets.cfg` |
| HTML shell: branded loader, Play button, fullscreen, controls/help dialog, issue link, rotate hint | `web/shell.html` |
| Static files copied next to `index.html` (backdrop, icons) | `web/static/` |
| CI: install Godot 4.7, fetch only the web template, export, deploy | `.github/workflows/pages.yml` |
| Range-download a single template out of the 1.2 GB `.tpz` | `tools/build/fetch_web_template.py` |

`web/` holds a `.gdignore`, so Godot does not import those files and the
export does not pack them.

### Shell behaviour

- **Loading.** The ~40 MB engine (`index.wasm`) and the ~3 MB game pack start
  downloading as soon as the page opens, with a progress bar. When both are
  ready the **Play** button appears. The engine only starts on that click,
  because browsers block audio until the player interacts with the page.
- **Canvas.** The canvas is 16:9 inside the page on desktop. On short
  (landscape phone) screens it fills the whole screen, and small help and
  fullscreen buttons float at the top centre. The canvas resolution follows
  the element size × devicePixelRatio, capped at 2560×1440 pixels
  (`canvasResizePolicy: 0`).
- **Fullscreen** applies to the game stage. On Android it also tries to lock
  landscape orientation.
- **Help dialog** (*Controls* button, or **H** before starting) has four tabs:
  keyboard, controller, touch and testing tips. The testing tab includes
  **Delete local save & settings**, which deletes the `/userfs` IndexedDB
  database.
- **Report issue** opens a new GitHub issue pre-filled with the build, the
  browser user agent and the screen size. If startup fails, the error message
  is attached as well.
- **Build info.** CI writes `build-info.js` with the version, commit and date.
  These show in the top bar.

### Game-side web behaviour

- `Settings.is_web()` / `is_web_mobile()` / `can_quit()` in `scripts/core/settings.gd`.
- **Quality.** Browsers default to the **Medium** preset.
- **Quit** is hidden on the main menu.
- **Saving.** Progress is saved and the game pauses when the tab is hidden or
  closed (`visibilitychange`/`pagehide`, through `JavaScriptBridge` in
  `game.gd`) and when the window loses focus. `user://` is stored in
  IndexedDB, so saves survive a reload.
- **Touch controls** appear on phone/tablet browsers. Mouse events that are
  synthesised from touches are ignored, so a finger is not counted twice.
- **`?debug`** in the URL enables the F3 debug panel in this release export.

## Exporting locally

```bash
# once: fetch the template (~10 MB) into Godot's template folder
python3 tools/build/fetch_web_template.py 4.7 web_nothreads_release.zip \
  ~/.local/share/godot/export_templates/4.7.stable/web_nothreads_release.zip
```

```bash
mkdir -p build/web && touch build/.gdignore
godot --headless --path . --export-release "Web" build/web/index.html
cp web/static/* build/web/
```

```bash
cd build/web && python3 -m http.server 8000   # then open http://localhost:8000
```

(Exporting from the editor works too: *Project → Export → Web*.)

## What was verified, and what was not

Verified here with headless Chromium (Playwright) against a local HTTP server
serving the exported files:

- The loader, Play button and help dialog work.
- On desktop: start a new game, move, open the pause menu.
- Hiding the tab saved the game, and after a reload the menu offered
  **Continue**.
- On an emulated Pixel 7: the landscape layout shows touch controls; portrait
  shows the rotate prompt.
- No page errors.

Not verified:

- **Frame rate on real hardware.** The test browser used SwiftShader
  (a software GPU) and ran at about 7 FPS. That number says nothing about
  real GPUs.
- **Real phones, Safari/iOS and Firefox.**
- **The GitHub Pages deployment itself.** Pages could not be enabled from
  this environment.

Known limitations:

- The first load downloads about 40 MB. GitHub Pages compresses it in transit.
- Single-threaded audio can crackle on slow devices.
- iPhone Safari does not allow element fullscreen; use *Add to Home Screen*
  or landscape view instead.

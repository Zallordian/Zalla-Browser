# Zalla for Windows

The desktop browser lives in this folder. The iPhone app stays at the root of the repo and is not part of this build.

Zalla for Windows is an Electron app. Each page is a `WebContentsView`. The tabs, address bar, and settings are a separate sandboxed window. Web pages do not get Node.js.

## Daily use

Kurt installs it from the Desktop Windows check on the pull request. The check uploads one file, `Zalla-Setup-0.1.0.exe`. Running that installer puts Zalla in its own folder for the current user, and adds a Start menu shortcut and a desktop shortcut.

The build is not code signed yet. Windows may say the publisher is unknown. Choose More info, then Run anyway.

## Develop

```bash
cd desktop
npm install
npm run icons
npm run dev
```

`npm run check` typechecks, lints, and runs the unit tests. `npm run dist:win` builds the installer on Windows.

## What this version includes

Tabs, session restore, the address bar with the same search engines as the iPhone app, bookmarks, history, find in page, zoom, downloads, ad and tracker blocking, HTTPS-Only, a private window, settings, a short first-run screen, and loading unpacked or CRX extensions.

Extensions are partial. Settings lists what works and what does not. Private windows do not run extensions. Zalla is not set as the default browser.

A custom installer animation and a new tab design are left for later. The tab strip is one component, `TabStrip`, so it can be replaced without changing how tabs are stored.

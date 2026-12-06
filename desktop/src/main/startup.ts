import { app, BrowserWindow, screen } from 'electron'
import fs from 'node:fs'
import path from 'node:path'

export function startupLogPath(): string {
  return path.join(app.getPath('userData'), 'startup.log')
}

export function logStartup(message: string): void {
  const line = `${new Date().toISOString()} ${message}\n`
  try {
    const file = startupLogPath()
    fs.mkdirSync(path.dirname(file), { recursive: true })
    fs.appendFileSync(file, line)
  } catch (error) {
    console.error('Could not write startup.log', error)
  }
  console.error(line.trim())
}

export function prepareDataFolders(): void {
  const root = app.getPath('userData')
  fs.mkdirSync(root, { recursive: true })
  fs.mkdirSync(path.join(root, 'Cache'), { recursive: true })
  fs.mkdirSync(path.join(root, 'Session Data'), { recursive: true })
}

export function ensureOnScreen(win: BrowserWindow): void {
  if (win.isDestroyed()) return
  const bounds = win.getBounds()
  const area = screen.getDisplayMatching(bounds).workArea
  const visible =
    bounds.x < area.x + area.width - 80 &&
    bounds.y < area.y + area.height - 80 &&
    bounds.x + bounds.width > area.x + 80 &&
    bounds.y + bounds.height > area.y + 80
  if (visible) return
  const width = Math.min(bounds.width, area.width)
  const height = Math.min(bounds.height, area.height)
  win.setBounds({
    x: area.x + Math.max(0, Math.round((area.width - width) / 2)),
    y: area.y + Math.max(0, Math.round((area.height - height) / 2)),
    width,
    height
  })
}

/** A Zalla-colored window. Used when the normal chrome cannot load, and for permission questions. */
export function showBrandedWindow(options: {
  title: string
  message: string
  detail?: string
  confirm?: string
  cancel?: string
}): Promise<boolean> {
  return new Promise((resolve) => {
    let settled = false
    const finish = (value: boolean) => {
      if (settled) return
      settled = true
      resolve(value)
      if (!win.isDestroyed()) win.close()
    }
    const win = new BrowserWindow({
      width: 520,
      height: 360,
      show: true,
      title: 'Zalla',
      backgroundColor: '#1c1216',
      autoHideMenuBar: true,
      resizable: false,
      minimizable: false,
      maximizable: false,
      webPreferences: {
        sandbox: true,
        contextIsolation: true,
        nodeIntegration: false
      }
    })
    win.on('closed', () => finish(false))
    win.webContents.on('will-navigate', (event, url) => {
      if (url.startsWith('https://zalla.choice/')) {
        event.preventDefault()
        finish(url.endsWith('/allow'))
      }
    })
    win.webContents.setWindowOpenHandler(() => ({ action: 'deny' }))
    const confirm = options.confirm ?? 'OK'
    const cancel = options.cancel
    const html = `<!doctype html><html><head><meta charset="utf-8"><title>Zalla</title></head>
<body style="margin:0;background:#1c1216;color:#f6f3f4;font-family:Segoe UI,sans-serif;display:flex;align-items:center;justify-content:center;min-height:100vh">
<main style="width:min(440px,92vw)">
<p style="margin:0 0 8px;color:#e33b4f;font-weight:700;letter-spacing:.04em">ZALLA</p>
<h1 style="font-size:26px;font-weight:650;margin:0 0 10px">${escapeHtml(options.title)}</h1>
<p style="line-height:1.45;margin:0 0 8px">${escapeHtml(options.message)}</p>
${options.detail ? `<p style="color:#c3b7bb;line-height:1.45">${escapeHtml(options.detail)}</p>` : ''}
<p style="display:flex;gap:10px;margin-top:22px">
${cancel ? `<a href="https://zalla.choice/deny" style="flex:1;text-align:center;text-decoration:none;color:#f6f3f4;border:1px solid rgba(255,255,255,.2);border-radius:12px;padding:12px">${escapeHtml(cancel)}</a>` : ''}
<a href="https://zalla.choice/allow" style="flex:1;text-align:center;text-decoration:none;color:white;background:linear-gradient(135deg,#e33b4f,#d83b72);border-radius:12px;padding:12px">${escapeHtml(confirm)}</a>
</p>
</main></body></html>`
    void win.loadURL(`data:text/html;charset=utf-8,${encodeURIComponent(html)}`).catch(() => finish(false))
    ensureOnScreen(win)
  })
}

export function escapeHtml(value: string): string {
  return value
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
}

export function chromeFile(): string {
  return path.join(app.getAppPath(), 'out', 'renderer', 'index.html')
}

export function preloadFile(): string | undefined {
  const names = ['index.js', 'index.mjs']
  const dirs = [
    path.join(process.resourcesPath, 'app.asar.unpacked', 'out', 'preload'),
    path.join(app.getAppPath(), 'out', 'preload')
  ]
  for (const dir of dirs) {
    for (const name of names) {
      const file = path.join(dir, name)
      try {
        if (fs.existsSync(file)) return file
      } catch {
        /* Keep looking. */
      }
    }
  }
  logStartup(`No preload script under ${dirs.join(' or ')}`)
  return undefined
}

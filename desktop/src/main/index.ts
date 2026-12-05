import { app, BrowserWindow, ipcMain, nativeTheme, session } from 'electron'
import { ElectronChromeExtensions } from 'electron-chrome-extensions'
import path from 'node:path'
import { emptyLibrary, sanitizeLibrary } from '@shared/bookmarks'
import { normalizeSession, type SavedSession } from '@shared/session'
import { defaultSettings, sanitizeSettings } from '@shared/settings'
import type { Command } from '@shared/types'
import { WEB_PARTITION } from '@shared/constants'
import { Blocker } from './blocker'
import { DownloadManager } from './downloads'
import { ExtensionHost } from './extensions'
import { installMenu } from './menu'
import { hardenSession } from './permissions'
import { runtime, setRuntime, type Runtime } from './runtime'
import { JsonStore } from './store'
import { ShellWindow } from './window'

if (process.platform === 'win32') app.setAppUserModelId('com.zalla.browser.desktop')

if (!app.requestSingleInstanceLock()) {
  app.quit()
} else {
  app.on('second-instance', () => {
    const shell = runtime?.windows.values().next().value
    if (!shell) return
    if (shell.win.isMinimized()) shell.win.restore()
    shell.win.focus()
  })

  app.whenReady().then(() => {
    app.userAgentFallback = app.userAgentFallback.replace(/\sElectron\/\S+/, '')
    const settings = new JsonStore('settings.json', defaultSettings, sanitizeSettings)
    const bookmarks = new JsonStore('bookmarks.json', emptyLibrary(), sanitizeLibrary)
    const history = new JsonStore('history.json', [], (raw) =>
      Array.isArray(raw)
        ? raw.filter((entry) => entry && typeof entry.id === 'string' && typeof entry.url === 'string')
        : []
    )
    const zooms = new JsonStore('zoom.json', {} as Record<string, number>, (raw) =>
      raw && typeof raw === 'object' ? (raw as Record<string, number>) : {}
    )
    const sessions = new JsonStore<SavedSession>('session.json', { windows: [] }, normalizeSession)
    settings.load()
    bookmarks.load()
    history.load()
    zooms.load()
    sessions.load()

    const web = session.fromPartition(WEB_PARTITION)
    hardenSession(web)
    web.setUserAgent(app.userAgentFallback)
    ElectronChromeExtensions.handleCRXProtocol(session.defaultSession)

    const downloads = new DownloadManager()
    const blocker = new Blocker(() => {
      if (runtime) runtime.publishAll()
    })
    blocker.hook(web)
    downloads.hook(web, (contents) => ownerId(contents))

    const extensions = new ExtensionHost(web, path.join(app.getPath('userData'), 'extensions.json'))
    const windows = new Map<number, ShellWindow>()

    const runtime: Runtime = {
      settings,
      bookmarks,
      history,
      zooms,
      extensions,
      downloads,
      blocker,
      windows,
      webPartition: WEB_PARTITION,
      openWindow: (options) => {
        const isPrivate = Boolean(options?.isPrivate)
        const shell = new ShellWindow({
          isPrivate,
          ses: isPrivate ? session.fromPartition(`zalla-private-${Date.now()}`) : web,
          urls: options?.urls ?? [''],
          active: options?.active
        })
        windows.set(shell.win.id, shell)
        return shell
      },
      saveSession: () => {
        const saved = [...windows.values()]
          .filter((shell) => !shell.isPrivate && !shell.win.isDestroyed())
          .map((shell) => ({
            tabs: shell.tabs.map((tab) => ({
              url: tab.kind === 'newtab' ? '' : tab.url,
              title: tab.title
            })),
            active: Math.max(0, shell.tabs.findIndex((tab) => tab.id === shell.activeId))
          }))
        sessions.data = normalizeSession({ windows: saved })
        sessions.save()
      },
      readSession: () => sessions.data,
      publishAll: () => {
        for (const shell of windows.values()) shell.publish()
      }
    }
    setRuntime(runtime)
    nativeTheme.themeSource = settings.data.appearance
    installMenu()
    extensions.loadSaved()
    blocker.setEnabled(settings.data.blockAdsAndTrackers)

    const restored = settings.data.restoreSession ? sessions.data.windows : []
    if (restored.length) {
      for (const saved of restored) {
        runtime.openWindow({
          urls: saved.tabs.map((tab) => tab.url),
          active: saved.active
        })
      }
    } else {
      runtime.openWindow({ urls: [''] })
    }

    nativeTheme.on('updated', () => {
      for (const shell of windows.values()) {
        shell.paint()
        shell.publish()
      }
    })
  })

  app.on('window-all-closed', () => app.quit())
  app.on('before-quit', () => {
    if (!runtime) return
    runtime.saveSession()
    runtime.settings.save()
    runtime.bookmarks.save()
    runtime.history.save()
    runtime.zooms.save()
  })
}

function ownerId(contents: Electron.WebContents | null): number | null {
  if (!contents || !runtime) return null
  const owner = BrowserWindow.fromWebContents(contents)
  if (owner && runtime.windows.has(owner.id)) return owner.id
  const parent = owner?.getParentWindow()
  if (parent && runtime.windows.has(parent.id)) return parent.id
  for (const shell of runtime.windows.values()) {
    if (shell.owns(contents)) return shell.win.id
  }
  return null
}

ipcMain.handle('zalla:info', (event) => {
  assertChrome(event)
  return { platform: process.platform, overlay: process.platform === 'win32', version: app.getVersion() }
})

ipcMain.handle('zalla:get-state', (event) => {
  assertChrome(event)
  return shellFor(event.sender)?.snapshot() ?? null
})

ipcMain.handle('zalla:command', (event, command: Command) => {
  assertChrome(event)
  const shell = shellFor(event.sender)
  if (!shell || !command || typeof command !== 'object' || typeof command.type !== 'string') return null
  return shell.handle(command)
})

function shellFor(contents: Electron.WebContents): ShellWindow | null {
  const win = BrowserWindow.fromWebContents(contents)
  if (!runtime || !win) return null
  return runtime.windows.get(win.id) ?? null
}

function assertChrome(event: Electron.IpcMainInvokeEvent): void {
  if (event.senderFrame !== event.sender.mainFrame) throw new Error('Denied')
  const url = event.senderFrame.url
  const dev = process.env.ELECTRON_RENDERER_URL
  if (dev && url.startsWith(dev)) return
  if (url.startsWith('file:') && url.includes('/renderer/index.html')) return
  throw new Error('Denied')
}

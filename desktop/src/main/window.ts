import { app, BrowserWindow, dialog, nativeTheme, shell, type WebContentsView } from 'electron'
import fs from 'node:fs'
import path from 'node:path'
import { fileURLToPath } from 'node:url'
import { randomUUID } from 'node:crypto'
import { findBookmarkByUrl, findBookmark, addBookmark, removeBookmark, renameBookmark, moveBookmark, bookmarkBarItems, type BookmarkNode } from '@shared/bookmarks'
import { searchHistory } from '@shared/history'
import { resolveAddress, engineById } from '@shared/search'
import { upgradedHttpsUrl } from '@shared/https'
import { sanitizeSettings, type Settings } from '@shared/settings'
import { stepZoom } from '@shared/zoom'
import { buildSuggestions, type Suggestion } from '@shared/suggestions'
import { isWebUrl } from '@shared/search'
import { createSayingDeck, nextSaying } from '@shared/sayings'
import { parseBookmarkHtml } from '@shared/bookmark-html'
import type { BookmarkBarItem, BrowserSnapshot, Command, PageError, UiMessage } from '@shared/types'
import { runtime } from './runtime'
import { attachPage, createPageView } from './page'
import { hardenSession } from './permissions'
import { chromeFile, ensureOnScreen, logStartup, preloadFile } from './startup'
import { detectInstalledBrowsers, importInstalledBrowser } from './import-browsers'

export interface Tab {
  id: string
  view: WebContentsView
  title: string
  url: string
  favicon: string | null
  loading: boolean
  progress: number
  kind: 'page' | 'newtab' | 'error'
  error: PageError | null
  zoom: number
  httpsUpgradeFrom: string | null
  upgradeAttempts: number
}

interface Layout {
  top: number
  bottom: number
  hidePage: boolean
}

export class ShellWindow {
  readonly win: BrowserWindow
  readonly isPrivate: boolean
  readonly ses: Electron.Session
  readonly httpExceptions = new Set<string>()
  tabs: Tab[] = []
  activeId = ''
  private readonly closed: { url: string; title: string }[] = []
  private layout: Layout = { top: 96, bottom: 0, hidePage: true }
  private publishTimer: NodeJS.Timeout | null = null
  private readonly saying = nextSaying(createSayingDeck())

  constructor(options: { isPrivate: boolean; ses: Electron.Session; urls: string[]; active?: number }) {
    this.isPrivate = options.isPrivate
    this.ses = options.ses
    const dark = isDark(runtime.settings.data.appearance)
    const preload = preloadFile()
    this.win = new BrowserWindow({
      width: 1280,
      height: 840,
      minWidth: 760,
      minHeight: 520,
      show: true,
      backgroundColor: dark ? '#16161a' : '#f3eef0',
      autoHideMenuBar: true,
      title: 'Zalla',
      titleBarStyle: process.platform === 'win32' ? 'hidden' : 'default',
      titleBarOverlay: process.platform === 'win32'
        ? { color: dark ? '#16161a' : '#f3eef0', symbolColor: dark ? '#f6f3f4' : '#1c1416', height: 40 }
        : undefined,
      webPreferences: {
        ...(preload ? { preload } : {}),
        sandbox: true,
        contextIsolation: true,
        nodeIntegration: false,
        nodeIntegrationInSubFrames: false,
        webSecurity: true,
        webviewTag: false
      }
    })
    this.win.on('resize', () => this.applyLayout())
    this.win.on('close', () => runtime.saveSession())
    this.win.on('closed', () => runtime.windows.delete(this.win.id))
    this.win.webContents.on('will-navigate', (event, url) => {
      const own = process.env.ELECTRON_RENDERER_URL
      if (own && url.startsWith(own)) return
      if (url.startsWith('file:') && url.includes('/renderer/index.html')) return
      event.preventDefault()
    })
    this.win.webContents.setWindowOpenHandler(({ url }) => {
      if (isWebUrl(url)) void shell.openExternal(url)
      return { action: 'deny' }
    })
    this.win.webContents.on('before-input-event', (event, input) => {
      if (this.handleKey(input)) event.preventDefault()
    })
    this.ses.setUserAgent(app.userAgentFallback)
    try {
      this.ses.setSpellCheckerLanguages(['en-US'])
    } catch {
      /* A missing dictionary should not stop the window. */
    }
    const icon = iconFile()
    if (icon) this.win.setIcon(icon)

    const urls = options.urls.length ? options.urls : [this.homepageUrl()]
    urls.forEach((url) => this.newTab(url, { activate: false, record: false }))
    const index = Math.min(this.tabs.length - 1, Math.max(0, options.active ?? this.tabs.length - 1))
    if (this.tabs[index]) this.activate(this.tabs[index].id)
    if (this.isPrivate) {
      hardenSession(this.ses)
      runtime.blocker.hook(this.ses)
      runtime.downloads.hook(this.ses, (contents) => (contents && this.owns(contents) ? this.win.id : null))
    }
    this.win.once('ready-to-show', () => this.reveal())
    this.win.webContents.on('did-fail-load', (_event, code, description, url, isMainFrame) => {
      if (!isMainFrame || code === -3) return
      logStartup(`Chrome failed to load (${code} ${description}) ${url}`)
      this.reveal()
    })
    this.win.webContents.on('render-process-gone', (_event, details) => {
      logStartup(`Chrome renderer stopped: ${details.reason}`)
      this.reveal()
    })
    this.loadChrome()
    setTimeout(() => this.reveal(), 1500)
  }

  /** Puts the window on a visible display. Safe to call more than once. */
  reveal(): void {
    if (this.win.isDestroyed()) return
    ensureOnScreen(this.win)
    if (this.win.isMinimized()) this.win.restore()
    if (!this.win.isVisible()) this.win.show()
    this.win.focus()
    logStartup('window-visible')
  }

  private loadChrome(): void {
    const devUrl = process.env.ELECTRON_RENDERER_URL
    const loading = devUrl ? this.win.loadURL(devUrl) : this.win.loadFile(chromeFile())
    void loading.catch((error: unknown) => {
      const message = error instanceof Error ? error.message : String(error)
      logStartup(`Could not open the Zalla window: ${message}`)
      const html = `<!doctype html><html><body style="margin:0;background:#1c1216;color:#f6f3f4;font-family:Segoe UI,sans-serif;display:grid;place-items:center;min-height:100vh"><main style="max-width:460px"><p style="color:#e33b4f;font-weight:700">ZALLA</p><h1>Zalla could not open its window.</h1><p>${message}</p><p>Details were saved to startup.log in Zalla's app data folder.</p></main></body></html>`
      void this.win.loadURL(`data:text/html;charset=utf-8,${encodeURIComponent(html)}`).finally(() => this.reveal())
    })
  }

  owns(contents: Electron.WebContents): boolean {
    if (this.win.webContents === contents) return true
    if (this.tabs.some((tab) => tab.view.webContents === contents)) return true
    const owner = BrowserWindow.fromWebContents(contents)
    return owner?.id === this.win.id || owner?.getParentWindow()?.id === this.win.id
  }

  active(): Tab | undefined {
    return this.tabs.find((tab) => tab.id === this.activeId) ?? this.tabs[0]
  }

  homepageUrl(): string {
    const settings = runtime.settings.data
    if (settings.homepage !== 'custom') return ''
    const resolved = resolveAddress(settings.homepageUrl, settings.searchEngine, settings.customSearchTemplate)
    return resolved && isWebUrl(resolved) ? resolved : ''
  }

  newTab(url = '', options?: { activate?: boolean; record?: boolean }): Tab {
    const tab: Tab = {
      id: randomUUID(),
      view: createPageView(this.ses),
      title: 'New tab',
      url: '',
      favicon: null,
      loading: false,
      progress: 0,
      kind: 'newtab',
      error: null,
      zoom: 1,
      httpsUpgradeFrom: null,
      upgradeAttempts: 0
    }
    attachPage(tab, this)
    this.win.contentView.addChildView(tab.view)
    if (!this.isPrivate) runtime.extensions.chrome.addTab(tab.view.webContents, this.win)
    const current = this.tabs.findIndex((item) => item.id === this.activeId)
    this.tabs.splice(current >= 0 ? current + 1 : this.tabs.length, 0, tab)
    if (url) this.load(tab, url)
    if (options?.activate !== false) this.activate(tab.id)
    else this.publish()
    if (options?.record !== false) runtime.saveSession()
    return tab
  }

  closeTab(id: string): void {
    const index = this.tabs.findIndex((tab) => tab.id === id)
    if (index < 0) return
    const tab = this.tabs[index]
    if (isWebUrl(tab.url)) {
      this.closed.push({ url: tab.url, title: tab.title })
      if (this.closed.length > 25) this.closed.shift()
    }
    this.tabs.splice(index, 1)
    this.destroyTab(tab)
    if (!this.tabs.length) {
      this.win.close()
      return
    }
    if (this.activeId === id) {
      const next = this.tabs[Math.min(index, this.tabs.length - 1)]
      this.activate(next.id)
    } else {
      this.publish()
    }
    runtime.saveSession()
  }

  reopenClosed(): void {
    const last = this.closed.pop()
    if (last) this.newTab(last.url, { activate: true })
  }

  activate(id: string): void {
    if (!this.tabs.some((tab) => tab.id === id)) return
    this.activeId = id
    this.applyLayout()
    const tab = this.active()
    if (tab && !this.isPrivate) runtime.extensions.chrome.selectTab(tab.view.webContents)
    this.publish()
  }

  reorder(ids: string[]): void {
    const map = new Map(this.tabs.map((tab) => [tab.id, tab]))
    const next = ids.map((id) => map.get(id)).filter((tab): tab is Tab => Boolean(tab))
    if (next.length !== this.tabs.length) return
    this.tabs = next
    this.publish()
  }

  cycle(step: number): void {
    if (!this.tabs.length) return
    const index = this.tabs.findIndex((tab) => tab.id === this.activeId)
    const next = (index + step + this.tabs.length) % this.tabs.length
    this.activate(this.tabs[next].id)
  }

  load(tab: Tab, url: string): void {
    if (!isWebUrl(url) && !url.startsWith('chrome-extension://')) return
    const upgraded = this.settingsHttps(url)
    tab.upgradeAttempts = 0
    tab.httpsUpgradeFrom = upgraded ? url : null
    tab.kind = 'page'
    tab.error = null
    tab.loading = true
    tab.progress = 0.15
    tab.title = tab.title || 'Loading'
    void tab.view.webContents.loadURL(upgraded ?? url).catch(() => undefined)
    if (this.activeId === tab.id) this.applyLayout()
    this.publish()
  }

  showNewTab(tab: Tab): void {
    tab.kind = 'newtab'
    tab.error = null
    tab.loading = false
    tab.progress = 0
    tab.title = 'New tab'
    if (this.activeId === tab.id) this.applyLayout()
    this.publish()
  }

  back(id: string): void {
    const tab = this.tab(id)
    if (!tab) return
    if (tab.kind !== 'page' && isWebUrl(tab.url)) {
      tab.kind = 'page'
      tab.error = null
      this.applyLayout()
      this.publish()
      return
    }
    if (tab.view.webContents.navigationHistory.canGoBack()) tab.view.webContents.navigationHistory.goBack()
  }

  forward(id: string): void {
    const tab = this.tab(id)
    if (!tab) return
    if (tab.view.webContents.navigationHistory.canGoForward()) tab.view.webContents.navigationHistory.goForward()
  }

  reload(id: string, bypassCache: boolean): void {
    const tab = this.tab(id)
    if (!tab || tab.kind === 'newtab') return
    tab.kind = 'page'
    tab.error = null
    if (bypassCache) tab.view.webContents.reloadIgnoringCache()
    else tab.view.webContents.reload()
    this.applyLayout()
  }

  stop(id: string): void {
    this.tab(id)?.view.webContents.stop()
  }

  zoom(id: string, direction: 'in' | 'out' | 'reset'): void {
    const tab = this.tab(id)
    if (!tab) return
    const next = stepZoom(tab.view.webContents.getZoomFactor(), direction)
    tab.zoom = next
    tab.view.webContents.setZoomFactor(next)
    try {
      const host = new URL(tab.url).hostname
      if (host) {
        if (next === 1) delete runtime.zooms.data[host]
        else runtime.zooms.data[host] = next
        runtime.zooms.saveSoon()
      }
    } catch {
      /* New tab pages have no host. */
    }
    this.publish()
  }

  toggleBookmark(id: string): void {
    const tab = this.tab(id)
    if (!tab || tab.kind !== 'page' || !isWebUrl(tab.url) || this.isPrivate) return
    const existing = findBookmarkByUrl(runtime.bookmarks.data, tab.url)
    runtime.bookmarks.data = existing
      ? removeBookmark(runtime.bookmarks.data, existing.id)
      : addBookmark(runtime.bookmarks.data, 'bar', {
          id: randomUUID(),
          title: tab.title || tab.url,
          url: tab.url
        })
    runtime.bookmarks.saveSoon()
    runtime.publishAll()
  }

  find(id: string, text: string, forward: boolean, again: boolean): void {
    const tab = this.tab(id)
    if (!tab) return
    if (!text) {
      tab.view.webContents.stopFindInPage('clearSelection')
      return
    }
    tab.view.webContents.findInPage(text, { forward, findNext: again })
  }

  stopFind(id: string): void {
    const tab = this.tab(id)
    tab?.view.webContents.stopFindInPage('clearSelection')
  }

  continueHttp(id: string): void {
    const tab = this.tab(id)
    if (!tab?.httpsUpgradeFrom) return
    try {
      const host = new URL(tab.httpsUpgradeFrom).hostname
      if (host) this.httpExceptions.add(host)
    } catch {
      return
    }
    const raw = tab.httpsUpgradeFrom
    tab.httpsUpgradeFrom = null
    this.load(tab, raw)
  }

  settingsHttps(url: string): string | null {
    if (!runtime.settings.data.httpsOnly) return null
    return upgradedHttpsUrl(url, this.httpExceptions)
  }

  applyLayout(): void {
    const tab = this.active()
    const [width, height] = this.win.getContentSize()
    for (const item of this.tabs) {
      const show = item === tab && item.kind === 'page' && !this.layout.hidePage
      if (!show) {
        item.view.setVisible(false)
        continue
      }
      item.view.setVisible(true)
      item.view.setBounds({
        x: 0,
        y: Math.max(0, Math.round(this.layout.top)),
        width: Math.max(0, width),
        height: Math.max(0, Math.round(height - this.layout.top - this.layout.bottom))
      })
    }
  }

  paint(): void {
    const dark = isDark(runtime.settings.data.appearance)
    const color = dark ? '#16161a' : '#f3eef0'
    this.win.setBackgroundColor(color)
    if (process.platform === 'win32') {
      this.win.setTitleBarOverlay({ color, symbolColor: dark ? '#f6f3f4' : '#1c1416', height: 40 })
    }
  }

  ui(message: UiMessage): void {
    if (!this.win.isDestroyed()) this.win.webContents.send('zalla:ui', message)
  }

  publish(): void {
    if (this.publishTimer) return
    this.publishTimer = setTimeout(() => {
      this.publishTimer = null
      if (this.win.isDestroyed()) return
      this.win.webContents.send('zalla:state', this.snapshot())
    }, 30)
  }

  snapshot(): BrowserSnapshot {
    const settings = runtime.settings.data
    const engine = engineById(settings.searchEngine)
    return {
      windowId: this.win.id,
      isPrivate: this.isPrivate,
      tabs: this.tabs.map((tab) => this.tabSnapshot(tab)),
      activeTabId: this.activeId,
      appearance: settings.appearance,
      themeId: settings.themeId,
      showBookmarkBar: settings.showBookmarkBar,
      bookmarkBar: barItems(),
      searchEngine: engine.id,
      searchEngineName: engine.name,
      downloads: runtime.downloads.list(this.win.id),
      blocker: settings.blockAdsAndTrackers ? runtime.blocker.status : 'off',
      onboardingComplete: settings.onboardingComplete || this.isPrivate,
      version: app.getVersion(),
      shortcuts: runtime.shortcuts.data,
      saying: this.saying,
      showSaying: settings.showSaying,
      showShortcuts: settings.showShortcuts,
      newTabBackground: settings.newTabBackground,
      newTabImageUrl: settings.newTabBackground === 'image' ? 'zalla-asset://background' : null,
      homepage: settings.homepage,
      homepageUrl: settings.homepageUrl
    }
  }

  handleKey(input: Electron.Input): boolean {
    if (input.type !== 'keyDown') return false
    const ctrl = input.control || input.meta
    if (ctrl && input.key === 'Tab') {
      this.cycle(input.shift ? -1 : 1)
      return true
    }
    if (ctrl && !input.shift && !input.alt && /^[1-9]$/.test(input.key)) {
      const index = input.key === '9' ? this.tabs.length - 1 : Number(input.key) - 1
      const tab = this.tabs[index]
      if (tab) this.activate(tab.id)
      return true
    }
    if (input.alt && input.key.toLowerCase() === 'd' && !ctrl && !input.shift) {
      this.ui({ type: 'focus-address' })
      return true
    }
    if (input.key === 'Escape') this.ui({ type: 'close-find' })
    return false
  }

  async handle(command: Command): Promise<unknown> {
    switch (command.type) {
      case 'tab:new':
        this.newTab(command.url || this.homepageUrl(), { activate: true })
        return null
      case 'tab:close':
        this.closeTab(command.id)
        return null
      case 'tab:activate':
        this.activate(command.id)
        return null
      case 'tab:reorder':
        this.reorder(command.ids)
        return null
      case 'tab:navigate': {
        const resolved = resolveAddress(command.input, runtime.settings.data.searchEngine, runtime.settings.data.customSearchTemplate)
        if (!resolved) return null
        if (command.newTab) this.newTab(resolved, { activate: true })
        else {
          const tab = this.tab(command.id) ?? this.active()
          if (tab) this.load(tab, resolved)
        }
        return null
      }
      case 'tab:back':
        this.back(command.id)
        return null
      case 'tab:forward':
        this.forward(command.id)
        return null
      case 'tab:reload':
        this.reload(command.id, Boolean(command.bypassCache))
        return null
      case 'tab:stop':
        this.stop(command.id)
        return null
      case 'tab:home': {
        const tab = this.tab(command.id)
        const home = this.homepageUrl()
        if (tab && home) this.load(tab, home)
        else if (tab) this.showNewTab(tab)
        return null
      }
      case 'tab:zoom':
        this.zoom(command.id, command.direction)
        return null
      case 'tab:find':
        this.find(command.id, command.text, command.forward, command.again)
        return null
      case 'tab:find-stop':
        this.stopFind(command.id)
        return null
      case 'tab:bookmark':
        this.toggleBookmark(command.id)
        return null
      case 'tab:continue-http':
        this.continueHttp(command.id)
        return null
      case 'layout':
        this.layout = {
          top: Number(command.top) || 0,
          bottom: Number(command.bottom) || 0,
          hidePage: Boolean(command.hidePage)
        }
        this.applyLayout()
        return null
      case 'suggest':
        return this.suggest(command.query)
      case 'settings:get':
        return runtime.settings.data
      case 'settings:update':
        this.updateSettings(command.patch)
        return runtime.settings.data
      case 'history:search':
        return this.isPrivate ? [] : searchHistory(runtime.history.data, command.query)
      case 'history:remove':
        if (!this.isPrivate) {
          runtime.history.data = runtime.history.data.filter((entry) => entry.id !== command.id)
          runtime.history.saveSoon()
        }
        return null
      case 'bookmarks:get':
        return runtime.bookmarks.data
      case 'bookmarks:add':
        runtime.bookmarks.data = addBookmark(runtime.bookmarks.data, command.parentId, {
          id: randomUUID(),
          title: command.title.trim() || command.url,
          url: command.url
        })
        runtime.bookmarks.saveSoon()
        runtime.publishAll()
        return runtime.bookmarks.data
      case 'bookmarks:add-folder':
        runtime.bookmarks.data = addBookmark(runtime.bookmarks.data, command.parentId, {
          id: randomUUID(),
          title: command.title.trim() || 'New folder',
          children: []
        })
        runtime.bookmarks.saveSoon()
        runtime.publishAll()
        return runtime.bookmarks.data
      case 'bookmarks:rename':
        runtime.bookmarks.data = renameBookmark(runtime.bookmarks.data, command.id, command.title)
        runtime.bookmarks.saveSoon()
        runtime.publishAll()
        return runtime.bookmarks.data
      case 'bookmarks:remove':
        runtime.bookmarks.data = removeBookmark(runtime.bookmarks.data, command.id)
        runtime.bookmarks.saveSoon()
        runtime.publishAll()
        return runtime.bookmarks.data
      case 'bookmarks:move':
        runtime.bookmarks.data = moveBookmark(runtime.bookmarks.data, command.id, command.direction)
        runtime.bookmarks.saveSoon()
        runtime.publishAll()
        return runtime.bookmarks.data
      case 'bookmarks:import':
        return this.importBookmarks()
      case 'shortcuts:add': {
        const resolved = resolveAddress(command.url, runtime.settings.data.searchEngine, runtime.settings.data.customSearchTemplate)
        if (!resolved || !isWebUrl(resolved)) return runtime.shortcuts.data
        runtime.shortcuts.data = [
          { id: randomUUID(), title: command.title.trim() || new URL(resolved).hostname, url: resolved },
          ...runtime.shortcuts.data.filter((item) => item.url !== resolved)
        ].slice(0, 24)
        runtime.shortcuts.saveSoon()
        runtime.publishAll()
        return runtime.shortcuts.data
      }
      case 'shortcuts:remove':
        runtime.shortcuts.data = runtime.shortcuts.data.filter((item) => item.id !== command.id)
        runtime.shortcuts.saveSoon()
        runtime.publishAll()
        return runtime.shortcuts.data
      case 'app:default-browser':
        await shell.openExternal('ms-settings:defaultapps')
        return null
      case 'bookmarks:open': {
        const node = findBookmark(runtime.bookmarks.data, command.id)
        if (node?.url) {
          if (command.newTab) this.newTab(node.url, { activate: true })
          else {
            const tab = this.active()
            if (tab) this.load(tab, node.url)
          }
        }
        return null
      }
      case 'downloads:open':
        runtime.downloads.open(command.id)
        return null
      case 'downloads:show':
        runtime.downloads.show(command.id)
        return null
      case 'downloads:cancel':
        runtime.downloads.cancel(command.id)
        return null
      case 'downloads:clear':
        runtime.downloads.clear(this.win.id)
        return null
      case 'data:clear':
        await this.clearData(command)
        return null
      case 'extensions:list':
        return runtime.extensions.list()
      case 'extensions:load-unpacked':
        return runtime.extensions.loadUnpacked(this)
      case 'extensions:load-crx':
        return runtime.extensions.loadCrx(this)
      case 'extensions:remove':
        runtime.extensions.remove(command.id)
        return runtime.extensions.list()
      case 'extensions:install-store':
        return runtime.extensions.installFromStore(command.id)
      case 'browsers:detect':
        return detectInstalledBrowsers()
      case 'browsers:import':
        return importInstalledBrowser(command.id)
      case 'newtab:image':
        return this.pickNewTabImage()
      case 'window:minimize':
        this.win.minimize()
        return null
      case 'window:maximize':
        if (this.win.isMaximized()) this.win.unmaximize()
        else this.win.maximize()
        return null
      case 'window:close':
        this.win.close()
        return null
      case 'window:new':
        runtime.openWindow({ isPrivate: command.private, urls: [''] })
        return null
      case 'window:devtools':
        this.active()?.view.webContents.toggleDevTools()
        return null
      case 'window:print':
        this.active()?.view.webContents.print()
        return null
      case 'app:quit':
        runtime.saveSession()
        app.quit()
        return null
      default:
        return null
    }
  }

  private async pickNewTabImage(): Promise<string> {
    const picked = await dialog.showOpenDialog(this.win, {
      title: 'New tab background',
      properties: ['openFile'],
      filters: [{ name: 'Pictures', extensions: ['png', 'jpg', 'jpeg', 'webp'] }]
    })
    if (picked.canceled || !picked.filePaths[0]) return ''
    const dest = path.join(app.getPath('userData'), 'newtab-background')
    fs.copyFileSync(picked.filePaths[0], dest)
    runtime.settings.data = { ...runtime.settings.data, newTabBackground: 'image' }
    runtime.settings.saveSoon()
    runtime.publishAll()
    return 'Saved your picture.'
  }

  private async importBookmarks(): Promise<string> {
    const picked = await dialog.showOpenDialog(this.win, {
      title: 'Import bookmarks',
      properties: ['openFile'],
      filters: [{ name: 'Bookmark HTML', extensions: ['html', 'htm'] }]
    })
    if (picked.canceled || !picked.filePaths[0]) return ''
    const html = fs.readFileSync(picked.filePaths[0], 'utf8')
    const pages = parseBookmarkHtml(html)
    let added = 0
    for (const page of pages) {
      if (findBookmarkByUrl(runtime.bookmarks.data, page.url)) continue
      runtime.bookmarks.data = addBookmark(runtime.bookmarks.data, 'other', {
        id: randomUUID(),
        title: page.title,
        url: page.url
      })
      added += 1
    }
    runtime.bookmarks.saveSoon()
    runtime.publishAll()
    return added === 0 ? 'No new bookmarks were found in that file.' : `Imported ${added} bookmark${added === 1 ? '' : 's'}.`
  }

  private async clearData(command: Extract<Command, { type: 'data:clear' }>): Promise<void> {
    if (command.history && !this.isPrivate) {
      runtime.history.data = []
      runtime.history.save()
    }
    if (command.cookies) await this.ses.clearStorageData()
    if (command.cache) await this.ses.clearCache()
    if (command.downloads) runtime.downloads.clear(this.win.id)
    this.publish()
  }

  private updateSettings(patch: Partial<Settings>): void {
    runtime.settings.data = sanitizeSettings({ ...runtime.settings.data, ...patch })
    runtime.settings.saveSoon()
    nativeTheme.themeSource = runtime.settings.data.appearance
    runtime.blocker.setEnabled(runtime.settings.data.blockAdsAndTrackers)
    for (const shell of runtime.windows.values()) shell.paint()
    runtime.publishAll()
  }

  private suggest(query: string): Suggestion[] {
    const settings = runtime.settings.data
    const engine = engineById(settings.searchEngine)
    const resolved = resolveAddress(query, settings.searchEngine, settings.customSearchTemplate)
    const bookmarks = flattenBookmarks().slice(0, 400)
    const history = this.isPrivate ? [] : runtime.history.data.slice(0, 400)
    return buildSuggestions(query, resolved, engine.name, bookmarks, history)
  }

  private tab(id: string): Tab | undefined {
    return this.tabs.find((tab) => tab.id === id)
  }

  private destroyTab(tab: Tab): void {
    try {
      if (!this.isPrivate) runtime.extensions.chrome.removeTab(tab.view.webContents)
    } catch {
      /* Already gone. */
    }
    this.win.contentView.removeChildView(tab.view)
    if (!tab.view.webContents.isDestroyed()) tab.view.webContents.close()
  }

  private tabSnapshot(tab: Tab): BrowserSnapshot['tabs'][number] {
    const contents = tab.view.webContents
    const historyBack = !contents.isDestroyed() && contents.navigationHistory.canGoBack()
    const historyForward = !contents.isDestroyed() && contents.navigationHistory.canGoForward()
    return {
      id: tab.id,
      title: tab.title || 'New tab',
      url: tab.url,
      displayUrl: tab.kind === 'newtab' ? '' : tab.url,
      favicon: tab.favicon,
      loading: tab.loading,
      progress: tab.progress,
      canGoBack: tab.kind !== 'page' ? isWebUrl(tab.url) || historyBack : historyBack,
      canGoForward: historyForward,
      zoom: tab.zoom,
      kind: tab.kind,
      error: tab.error,
      blockedCount: runtime.blocker.count(contents.isDestroyed() ? -1 : contents.id),
      bookmarked: tab.kind === 'page' && isWebUrl(tab.url) && Boolean(findBookmarkByUrl(runtime.bookmarks.data, tab.url)),
      webContentsId: contents.isDestroyed() ? -1 : contents.id
    }
  }
}

function barItems(): BookmarkBarItem[] {
  return bookmarkBarItems(runtime.bookmarks.data).map((node) => ({
    id: node.id,
    title: node.title,
    url: node.url,
    folder: !node.url,
    children: node.children
      ?.filter((child) => child.url)
      .map((child) => ({ id: child.id, title: child.title, url: child.url || '' }))
  }))
}

function flattenBookmarks(): { title: string; url: string }[] {
  const items: { title: string; url: string }[] = []
  const walk = (nodes: BookmarkNode[]) => {
    for (const node of nodes) {
      if (node.url) items.push({ title: node.title, url: node.url })
      if (node.children) walk(node.children)
    }
  }
  walk(runtime.bookmarks.data.bar.children ?? [])
  walk(runtime.bookmarks.data.other.children ?? [])
  return items
}

function iconFile(): string | undefined {
  const packed = path.join(process.resourcesPath, 'icon.png')
  const dev = fileURLToPath(new URL('../../resources/icon.png', import.meta.url))
  const candidate = app.isPackaged ? packed : dev
  return fs.existsSync(candidate) ? candidate : undefined
}

export function isDark(appearance: Settings['appearance']): boolean {
  if (appearance === 'dark') return true
  if (appearance === 'light') return false
  return nativeTheme.shouldUseDarkColors
}

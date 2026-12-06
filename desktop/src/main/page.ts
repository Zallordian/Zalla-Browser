import { clipboard, Menu, MenuItem, WebContentsView, type WebContents } from 'electron'
import { randomUUID } from 'node:crypto'
import { httpsNotice, normalizedHost } from '@shared/https'
import { isWebUrl } from '@shared/search'
import { recordVisit } from '@shared/history'
import type { PageError } from '@shared/types'
import { runtime } from './runtime'
import { isAllowedPageUrl, openExternalIfSafe } from './permissions'
import type { ShellWindow, Tab } from './window'

const HTTPS_FALLBACK = new Set([
  -100, -101, -102, -103, -104, -107, -109, -110, -118,
  -200, -201, -202, -203, -204, -205, -206, -207, -208, -210, -211, -212, -213
])

export function createPageView(ses: Electron.Session): WebContentsView {
  const view = new WebContentsView({
    webPreferences: {
      sandbox: true,
      contextIsolation: true,
      nodeIntegration: false,
      nodeIntegrationInSubFrames: false,
      webSecurity: true,
      allowRunningInsecureContent: false,
      webviewTag: false,
      spellcheck: true,
      session: ses,
      safeDialogs: true
    }
  })
  view.setVisible(false)
  return view
}

export function attachPage(tab: Tab, shell: ShellWindow): void {
  const contents = tab.view.webContents
  contents.setWindowOpenHandler((details) => {
    if (details.url && details.url !== 'about:blank' && !isAllowedPageUrl(details.url)) {
      openExternalIfSafe(details.url)
      return { action: 'deny' }
    }
    const popup = details.disposition === 'new-window' || Boolean(details.features)
    if (!popup) {
      shell.newTab(details.url === 'about:blank' ? '' : details.url, { activate: details.disposition !== 'background-tab' })
      return { action: 'deny' }
    }
    return {
      action: 'allow',
      overrideBrowserWindowOptions: {
        width: 480,
        height: 720,
        autoHideMenuBar: true,
        parent: shell.win,
        webPreferences: {
          sandbox: true,
          contextIsolation: true,
          nodeIntegration: false,
          nodeIntegrationInSubFrames: false,
          webSecurity: true,
          webviewTag: false,
          session: contents.session
        }
      }
    }
  })

  contents.on('did-create-window', (popup) => {
    attachLoose(popup.webContents, shell)
    if (!shell.isPrivate) runtime.extensions.chrome.addTab(popup.webContents, popup)
  })

  contents.on('will-navigate', (event, url) => {
    if (!allowOrUpgrade(tab, shell, url, event)) return
  })
  contents.on('will-redirect', (event, url) => {
    allowOrUpgrade(tab, shell, url, event)
  })

  contents.on('did-start-navigation', (_event, url, _inPlace, isMainFrame) => {
    if (!isMainFrame || url === 'about:blank' || !isWebUrl(url)) return
    tab.url = url
    tab.loading = true
    tab.progress = 0.18
    tab.kind = 'page'
    tab.error = null
    runtime.blocker.reset(contents.id)
    shell.publish()
  })

  contents.on('did-navigate', (_event, url) => {
    if (url === 'about:blank') return
    tab.url = url
    applyZoom(tab)
    shell.publish()
  })

  contents.on('page-title-updated', (_event, title) => {
    tab.title = title || tab.title
    remember(shell, tab)
    shell.publish()
  })

  contents.on('page-favicon-updated', (_event, favicons) => {
    tab.favicon = favicons.find((icon) => icon.startsWith('https:') || icon.startsWith('http:') || icon.startsWith('data:image/')) ?? null
    shell.publish()
  })

  contents.on('did-start-loading', () => {
    tab.loading = true
    tab.progress = Math.max(tab.progress, 0.12)
    shell.publish()
  })

  contents.on('dom-ready', () => {
    tab.progress = Math.max(tab.progress, 0.72)
    const css = runtime.blocker.cosmetics(contents.getURL())
    if (css) void contents.insertCSS(css, { cssOrigin: 'user' }).catch(() => undefined)
    shell.publish()
  })

  contents.on('did-stop-loading', () => {
    tab.loading = false
    tab.progress = 1
    remember(shell, tab)
    shell.publish()
    setTimeout(() => {
      if (!tab.loading) {
        tab.progress = 0
        shell.publish()
      }
    }, 240)
  })

  contents.on('did-fail-load', (_event, code, _description, url, isMainFrame) => {
    if (!isMainFrame || code === -3) return
    tab.loading = false
    tab.progress = 0
    tab.url = url || tab.url
    const httpsFallback = Boolean(tab.httpsUpgradeFrom && HTTPS_FALLBACK.has(code))
    tab.kind = 'error'
    tab.error = httpsFallback
      ? { title: httpsNotice.title, message: httpsNotice.message, httpsFallback: true }
      : describeFailure(code)
    shell.publish()
  })

  contents.on('render-process-gone', () => {
    tab.kind = 'error'
    tab.loading = false
    tab.error = {
      title: 'This tab stopped working',
      message: 'Reload it, or close it and open a new one.',
      httpsFallback: false
    }
    shell.publish()
  })

  contents.on('found-in-page', (_event, result) => {
    shell.ui({ type: 'find-result', active: result.activeMatchOrdinal, total: result.matches })
  })

  contents.on('update-target-url', (_event, url) => {
    shell.ui({ type: 'status', text: url })
  })

  contents.on('context-menu', (_event, params) => {
    buildMenu(tab, shell, params).popup({ window: shell.win })
  })

  contents.on('before-input-event', (event, input) => {
    if (shell.handleKey(input)) event.preventDefault()
  })
}

function attachLoose(contents: WebContents, shell: ShellWindow): void {
  contents.setWindowOpenHandler((details) => {
    if (details.url && !isAllowedPageUrl(details.url)) {
      openExternalIfSafe(details.url)
      return { action: 'deny' }
    }
    shell.newTab(details.url, { activate: true })
    return { action: 'deny' }
  })
  contents.on('will-navigate', (event, url) => {
    if (!isAllowedPageUrl(url)) {
      event.preventDefault()
      openExternalIfSafe(url)
      return
    }
    const upgraded = shell.settingsHttps(url)
    if (upgraded && upgraded !== url) {
      event.preventDefault()
      void contents.loadURL(upgraded)
    }
  })
  contents.on('before-input-event', (event, input) => {
    if (shell.handleKey(input)) event.preventDefault()
  })
}

function allowOrUpgrade(tab: Tab, shell: ShellWindow, url: string, event: Electron.Event): boolean {
  if (!isAllowedPageUrl(url)) {
    event.preventDefault()
    openExternalIfSafe(url)
    return false
  }
  const upgraded = shell.settingsHttps(url)
  if (upgraded && upgraded !== url) {
    event.preventDefault()
    tab.httpsUpgradeFrom = url
    tab.upgradeAttempts += 1
    if (tab.upgradeAttempts > 3) {
      tab.loading = false
      tab.kind = 'error'
      tab.error = {
        title: httpsNotice.title,
        message: httpsNotice.message,
        httpsFallback: true
      }
      shell.publish()
      return false
    }
    void tab.view.webContents.loadURL(upgraded).catch(() => undefined)
    return false
  }
  if (url.startsWith('http://')) {
    const host = normalizedHost(new URL(url).hostname)
    if (!host || !shell.httpExceptions.has(host)) tab.httpsUpgradeFrom = null
  }
  return true
}

function applyZoom(tab: Tab): void {
  try {
    const host = new URL(tab.url).hostname
    const factor = runtime.zooms.data[host] ?? 1
    tab.zoom = factor
    tab.view.webContents.setZoomFactor(factor)
  } catch {
    tab.zoom = 1
  }
}

function remember(shell: ShellWindow, tab: Tab): void {
  if (shell.isPrivate || !isWebUrl(tab.url)) return
  runtime.history.data = recordVisit(runtime.history.data, {
    id: randomUUID(),
    url: tab.url,
    title: tab.title,
    at: Date.now()
  })
  runtime.history.saveSoon()
}

function describeFailure(code: number): PageError {
  if (code === -105) {
    return { title: "Can't find that site", message: 'Check the address, or try again in a moment.', httpsFallback: false }
  }
  if (code === -106) {
    return { title: "You're offline", message: 'Zalla can try again when the connection is back.', httpsFallback: false }
  }
  if (code <= -200 && code > -220) {
    return {
      title: "Zalla doesn't trust this certificate",
      message: 'The site presented a certificate Zalla could not accept.',
      httpsFallback: false
    }
  }
  return { title: "This page didn't load", message: 'Something went wrong while opening this page.', httpsFallback: false }
}

function buildMenu(tab: Tab, shell: ShellWindow, params: Electron.ContextMenuParams): Menu {
  const contents = tab.view.webContents
  const menu = new Menu()
  const link = params.linkURL
  if (link && isAllowedPageUrl(link)) {
    menu.append(new MenuItem({ label: 'Open link', click: () => shell.load(tab, link) }))
    menu.append(new MenuItem({ label: 'Open link in a new tab', click: () => shell.newTab(link, { activate: false }) }))
    menu.append(new MenuItem({ label: 'Copy link', click: () => clipboard.writeText(link) }))
    menu.append(new MenuItem({ type: 'separator' }))
  }
  if (params.selectionText && !params.isEditable) {
    menu.append(new MenuItem({ label: 'Copy', click: () => contents.copy() }))
  }
  if (params.isEditable) {
    menu.append(new MenuItem({ label: 'Cut', click: () => contents.cut() }))
    menu.append(new MenuItem({ label: 'Copy', click: () => contents.copy() }))
    menu.append(new MenuItem({ label: 'Paste', click: () => contents.paste() }))
    menu.append(new MenuItem({ type: 'separator' }))
  }
  if (params.mediaType === 'image' && params.srcURL) {
    menu.append(new MenuItem({ label: 'Open image in a new tab', click: () => shell.newTab(params.srcURL, { activate: true }) }))
    menu.append(new MenuItem({ label: 'Save image', click: () => contents.downloadURL(params.srcURL) }))
  }
  menu.append(new MenuItem({ label: 'Back', enabled: contents.navigationHistory.canGoBack(), click: () => shell.back(tab.id) }))
  menu.append(new MenuItem({ label: 'Forward', enabled: contents.navigationHistory.canGoForward(), click: () => shell.forward(tab.id) }))
  menu.append(new MenuItem({ label: 'Reload', click: () => shell.reload(tab.id, false) }))
  menu.append(new MenuItem({ type: 'separator' }))
  menu.append(new MenuItem({ label: 'Select all', click: () => contents.selectAll() }))
  const extra = shell.isPrivate ? [] : runtime.extensions.chrome.getContextMenuItems(contents, params)
  if (extra.length) {
    menu.append(new MenuItem({ type: 'separator' }))
    extra.forEach((item) => menu.append(item))
  }
  return menu
}

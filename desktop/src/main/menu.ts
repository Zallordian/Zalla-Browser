import { BrowserWindow, Menu, app, shell } from 'electron'
import { runtime } from './runtime'
import type { ShellWindow } from './window'

export function installMenu(): void {
  const template: Electron.MenuItemConstructorOptions[] = [
    {
      label: 'File',
      submenu: [
        { label: 'New tab', accelerator: 'CommandOrControl+T', click: () => current()?.newTab('', { activate: true }) },
        { label: 'New window', accelerator: 'CommandOrControl+N', click: () => runtime.openWindow({ urls: [''] }) },
        { label: 'New private window', accelerator: 'CommandOrControl+Shift+N', click: () => runtime.openWindow({ isPrivate: true, urls: [''] }) },
        { label: 'Close tab', accelerator: 'CommandOrControl+W', click: () => withActive((shell, id) => shell.closeTab(id)) },
        { label: 'Reopen closed tab', accelerator: 'CommandOrControl+Shift+T', click: () => current()?.reopenClosed() },
        { type: 'separator' },
        { label: 'Print', accelerator: 'CommandOrControl+P', click: () => withActive((shell) => shell.handle({ type: 'window:print' })) },
        { label: 'Settings', accelerator: 'CommandOrControl+,', click: () => current()?.ui({ type: 'open', panel: 'settings' }) },
        { type: 'separator' },
        { label: 'Quit Zalla', accelerator: 'CommandOrControl+Shift+Q', click: () => app.quit() }
      ]
    },
    {
      label: 'Edit',
      submenu: [
        { role: 'undo' },
        { role: 'redo' },
        { type: 'separator' },
        { role: 'cut' },
        { role: 'copy' },
        { role: 'paste' },
        { role: 'selectAll' },
        { type: 'separator' },
        { label: 'Find in page', accelerator: 'CommandOrControl+F', click: () => current()?.ui({ type: 'find' }) }
      ]
    },
    {
      label: 'View',
      submenu: [
        { label: 'Reload', accelerator: 'CommandOrControl+R', click: () => withActive((shell, id) => shell.reload(id, false)) },
        { label: 'Reload', accelerator: 'F5', visible: false, click: () => withActive((shell, id) => shell.reload(id, false)) },
        { label: 'Reload without cache', accelerator: 'CommandOrControl+Shift+R', click: () => withActive((shell, id) => shell.reload(id, true)) },
        { label: 'Focus address bar', accelerator: 'CommandOrControl+L', click: () => current()?.ui({ type: 'focus-address' }) },
        { type: 'separator' },
        { label: 'Zoom in', accelerator: 'CommandOrControl+Plus', click: () => withActive((shell, id) => shell.zoom(id, 'in')) },
        { label: 'Zoom in', accelerator: 'CommandOrControl+=', visible: false, click: () => withActive((shell, id) => shell.zoom(id, 'in')) },
        { label: 'Zoom out', accelerator: 'CommandOrControl+-', click: () => withActive((shell, id) => shell.zoom(id, 'out')) },
        { label: 'Actual size', accelerator: 'CommandOrControl+0', click: () => withActive((shell, id) => shell.zoom(id, 'reset')) },
        { type: 'separator' },
        {
          label: 'Bookmark bar',
          accelerator: 'CommandOrControl+Shift+B',
          click: () => current()?.handle({ type: 'settings:update', patch: { showBookmarkBar: !runtime.settings.data.showBookmarkBar } })
        },
        { type: 'separator' },
        { role: 'togglefullscreen' },
        { label: 'Developer tools', accelerator: 'F12', click: () => withActive((shell) => shell.handle({ type: 'window:devtools' })) },
        { label: 'Developer tools', accelerator: 'CommandOrControl+Shift+I', visible: false, click: () => withActive((shell) => shell.handle({ type: 'window:devtools' })) }
      ]
    },
    {
      label: 'History',
      submenu: [
        { label: 'Back', accelerator: 'Alt+Left', click: () => withActive((shell, id) => shell.back(id)) },
        { label: 'Forward', accelerator: 'Alt+Right', click: () => withActive((shell, id) => shell.forward(id)) },
        { type: 'separator' },
        { label: 'Show all history', accelerator: 'CommandOrControl+H', click: () => current()?.ui({ type: 'open', panel: 'history' }) },
        { label: 'Clear browsing data', accelerator: 'CommandOrControl+Shift+Delete', click: () => current()?.ui({ type: 'open', panel: 'settings' }) }
      ]
    },
    {
      label: 'Bookmarks',
      submenu: [
        { label: 'Bookmark this page', accelerator: 'CommandOrControl+D', click: () => withActive((shell, id) => shell.toggleBookmark(id)) },
        { label: 'Manage bookmarks', accelerator: 'CommandOrControl+Shift+O', click: () => current()?.ui({ type: 'open', panel: 'bookmarks' }) }
      ]
    },
    {
      label: 'Window',
      submenu: [
        { label: 'Next tab', click: () => current()?.cycle(1) },
        { label: 'Previous tab', click: () => current()?.cycle(-1) },
        { label: 'Downloads', accelerator: 'CommandOrControl+J', click: () => current()?.ui({ type: 'downloads' }) },
        { type: 'separator' },
        { role: 'minimize' },
        { label: 'Close window', click: () => current()?.win.close() }
      ]
    },
    {
      label: 'Help',
      submenu: [
        { label: 'Keyboard shortcuts', click: () => current()?.ui({ type: 'open', panel: 'shortcuts' }) },
        { label: 'About Zalla', click: () => current()?.ui({ type: 'open', panel: 'settings' }) },
        {
          label: 'Zalla on GitHub',
          click: () => void shell.openExternal('https://github.com/Zallordian/Zalla-Browser')
        }
      ]
    }
  ]
  Menu.setApplicationMenu(Menu.buildFromTemplate(template))
}

function current(): ShellWindow | null {
  const focused = BrowserWindow.getFocusedWindow()
  if (focused && runtime.windows.has(focused.id)) return runtime.windows.get(focused.id) ?? null
  return runtime.windows.values().next().value ?? null
}

function withActive(action: (shell: ShellWindow, id: string) => void): void {
  const shell = current()
  const id = shell?.activeId
  if (shell && id) action(shell, id)
}

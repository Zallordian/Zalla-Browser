import { dialog } from 'electron'
import fs from 'node:fs'
import path from 'node:path'
import { unzipSync } from 'fflate'
import { ElectronChromeExtensions } from 'electron-chrome-extensions'
import { crxZipOffset, isZip, manifestRoot, safeZipPath } from '@shared/crx'
import type { ExtensionRecord } from '@shared/types'
import { runtime } from './runtime'
import type { ShellWindow } from './window'

export type { ExtensionRecord }

interface Manifest {
  name?: string
  version?: string
  description?: string
}

export class ExtensionHost {
  readonly chrome: ElectronChromeExtensions
  private records: ExtensionRecord[] = []

  constructor(
    private readonly ses: Electron.Session,
    private readonly file: string
  ) {
    this.chrome = new ElectronChromeExtensions({
      session: ses,
      createTab: async (details) => {
        const shell = this.regularWindow()
        const tab = shell.newTab(details.url || '', { activate: details.active !== false })
        return [tab.view.webContents, shell.win]
      },
      selectTab: (contents) => {
        for (const shell of runtime.windows.values()) {
          const tab = shell.tabs.find((item) => item.view.webContents.id === contents.id)
          if (tab) {
            shell.activate(tab.id)
            return
          }
        }
      },
      removeTab: (contents) => {
        for (const shell of runtime.windows.values()) {
          const tab = shell.tabs.find((item) => item.view.webContents.id === contents.id)
          if (tab) {
            shell.closeTab(tab.id)
            return
          }
        }
      },
      createWindow: async (details) => {
        const url = Array.isArray(details.url) ? details.url[0] : details.url
        const shell = runtime.openWindow({ isPrivate: false, urls: url ? [url] : [''] })
        return shell.win
      }
    })
  }

  loadSaved(): void {
    try {
      const parsed = JSON.parse(fs.readFileSync(this.file, 'utf8')) as ExtensionRecord[]
      if (Array.isArray(parsed)) this.records = parsed.filter((item) => item && typeof item.path === 'string')
    } catch {
      this.records = []
    }
    for (const record of this.records) {
      void this.loadPath(record)
    }
  }

  list(): ExtensionRecord[] {
    return this.records.map((record) => ({ ...record }))
  }

  async loadUnpacked(shell: ShellWindow): Promise<string> {
    const result = await dialog.showOpenDialog(shell.win, {
      title: 'Load unpacked extension',
      properties: ['openDirectory']
    })
    if (result.canceled || !result.filePaths[0]) return ''
    const folder = result.filePaths[0]
    if (!fs.existsSync(path.join(folder, 'manifest.json'))) {
      return 'That folder does not contain a manifest.json file.'
    }
    const loaded = await this.ses.extensions.loadExtension(folder, { allowFileAccess: false })
    this.remember({
      id: loaded.id,
      name: loaded.name,
      version: manifestVersion(loaded.path),
      description: manifestDescription(loaded.path),
      path: loaded.path,
      owned: false
    })
    return ''
  }

  async installFromStore(id: string): Promise<string> {
    const offered = storeExtensions.find((item) => item.id === id)
    if (!offered) return 'That extension is not one Zalla offers to install.'
    const url = `https://clients2.google.com/service/update2/crx?response=redirect&prodversion=131.0.6778.0&acceptformat=crx3&x=id%3D${id}%26uc`
    try {
      const response = await fetch(url)
      if (!response.ok) return `Zalla could not download ${offered.name}.`
      return await this.installCrxBytes(new Uint8Array(await response.arrayBuffer()), offered.name)
    } catch (error) {
      return error instanceof Error ? error.message : `Zalla could not download ${offered.name}.`
    }
  }

  async loadCrx(shell: ShellWindow): Promise<string> {
    const result = await dialog.showOpenDialog(shell.win, {
      title: 'Load a CRX file',
      properties: ['openFile'],
      filters: [{ name: 'Chrome extension', extensions: ['crx', 'zip'] }]
    })
    if (result.canceled || !result.filePaths[0]) return ''
    try {
      return await this.installCrxBytes(new Uint8Array(fs.readFileSync(result.filePaths[0])))
    } catch (error) {
      return error instanceof Error ? error.message : 'Zalla could not read that extension.'
    }
  }

  private async installCrxBytes(bytes: Uint8Array, fallbackName = ''): Promise<string> {
    try {
      const zip = isZip(bytes) ? bytes : bytes.subarray(crxZipOffset(bytes))
      const entries = unzipSync(zip)
      const names = Object.keys(entries).map((name) => safeZipPath(name)).filter((name): name is string => Boolean(name))
      const root = manifestRoot(names)
      if (root == null) return 'That package does not contain a manifest.json file.'
      const destination = path.join(path.dirname(this.file), 'extensions', `${Date.now()}`)
      for (const [name, data] of Object.entries(entries)) {
        const safe = safeZipPath(name)
        if (!safe) continue
        const relative = root && safe.startsWith(`${root}/`) ? safe.slice(root.length + 1) : safe
        if (!relative || (root && !safe.startsWith(`${root}/`) && safe !== 'manifest.json')) continue
        const target = path.join(destination, relative)
        fs.mkdirSync(path.dirname(target), { recursive: true })
        fs.writeFileSync(target, data)
      }
      const loaded = await this.ses.extensions.loadExtension(destination, { allowFileAccess: false })
      this.remember({
        id: loaded.id,
        name: loaded.name || fallbackName,
        version: manifestVersion(loaded.path),
        description: manifestDescription(loaded.path),
        path: loaded.path,
        owned: true
      })
      return fallbackName ? `${loaded.name || fallbackName} is on.` : ''
    } catch (error) {
      return error instanceof Error ? error.message : 'Zalla could not read that extension.'
    }
  }

  remove(id: string): void {
    const record = this.records.find((item) => item.id === id)
    try {
      this.ses.extensions.removeExtension(id)
    } catch (error) {
      console.error('Extension could not be unloaded', error)
    }
    if (record?.owned) {
      fs.rmSync(record.path, { recursive: true, force: true })
    }
    this.records = this.records.filter((item) => item.id !== id)
    this.persist()
  }

  private async loadPath(record: ExtensionRecord): Promise<void> {
    try {
      const loaded = await this.ses.extensions.loadExtension(record.path, { allowFileAccess: false })
      record.id = loaded.id
      record.name = loaded.name
      record.error = undefined
    } catch (error) {
      record.error = error instanceof Error ? error.message : 'This extension could not be loaded.'
    }
    this.persist()
  }

  private remember(record: ExtensionRecord): void {
    this.records = [record, ...this.records.filter((item) => item.id !== record.id)]
    this.persist()
  }

  private persist(): void {
    fs.mkdirSync(path.dirname(this.file), { recursive: true })
    fs.writeFileSync(this.file, JSON.stringify(this.records))
  }

  private regularWindow(): ShellWindow {
    const focused = [...runtime.windows.values()].find((shell) => shell.win.isFocused() && !shell.isPrivate)
    if (focused) return focused
    const regular = [...runtime.windows.values()].find((shell) => !shell.isPrivate)
    if (regular) return regular
    return runtime.openWindow({ isPrivate: false, urls: [''] })
  }
}

function readManifest(folder: string): Manifest {
  try {
    return JSON.parse(fs.readFileSync(path.join(folder, 'manifest.json'), 'utf8')) as Manifest
  } catch {
    return {}
  }
}

function manifestVersion(folder: string): string {
  return readManifest(folder).version || ''
}

function manifestDescription(folder: string): string {
  return readManifest(folder).description || ''
}

export const storeExtensions = [
  {
    id: 'ghmbeldphafepmbegfdlkpapadhbakde',
    name: 'Proton Pass',
    featured: true,
    note: 'A free password manager from Proton. Zalla recommends this one.'
  },
  {
    id: 'nngceckbapebfimnlniiiahkandclblb',
    name: 'Bitwarden',
    featured: false,
    note: 'An open password manager with a free account.'
  },
  {
    id: 'aeblfdkhhhdcdjpifhhbdiojplfjncoa',
    name: '1Password',
    featured: false,
    note: 'A paid password manager. You need your own 1Password account.'
  }
]

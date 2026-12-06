import { app } from 'electron'
import fs from 'node:fs'
import path from 'node:path'
import { ElectronBlocker, fromElectronDetails } from '@ghostery/adblocker-electron'

delete process.env.ELECTRON_DISABLE_SECURITY_WARNINGS

export type BlockerStatus = 'off' | 'loading' | 'on' | 'failed'

type Engine = ElectronBlocker

/**
 * Network blocking through Ghostery's engine. The helper that registers
 * cosmetic-filter IPC is limited to one session, so each session calls the
 * engine directly and can be turned on together.
 */
export class Blocker {
  status: BlockerStatus = 'off'
  private engine: Engine | null = null
  private enabled = true
  private readonly counts = new Map<number, number>()
  private readonly hooked = new WeakSet<Electron.Session>()

  constructor(private readonly onChange: () => void) {}

  setEnabled(enabled: boolean): void {
    this.enabled = enabled
    if (!enabled) {
      this.status = 'off'
      this.onChange()
      return
    }
    if (this.engine) {
      this.status = 'on'
      this.onChange()
      return
    }
    void this.start()
  }

  count(webContentsId: number): number {
    return this.counts.get(webContentsId) ?? 0
  }

  reset(webContentsId: number): void {
    this.counts.set(webContentsId, 0)
  }

  /** Generic cosmetic rules for a page. Scriptlets are left out on purpose. */
  cosmetics(url: string): string {
    if (!this.enabled || !this.engine) return ''
    try {
      const hostname = new URL(url).hostname
      if (!hostname) return ''
      const result = this.engine.getCosmeticsFilters({
        url,
        hostname,
        domain: hostname,
        getBaseRules: true,
        getInjectionRules: false,
        getExtendedRules: false,
        getRulesFromHostname: true,
        getRulesFromDOM: false
      })
      return result.styles || ''
    } catch {
      return ''
    }
  }

  hook(ses: Electron.Session): void {
    if (this.hooked.has(ses)) return
    this.hooked.add(ses)
    ses.webRequest.onBeforeRequest({ urls: ['<all_urls>'] }, (details, callback) => {
      if (!this.enabled || !this.engine || !details.url.startsWith('http')) {
        callback({})
        return
      }
      try {
        const request = fromElectronDetails(details)
        if (request.type === 'other') request.guessTypeOfRequest()
        if (request.isMainFrame()) {
          callback({})
          return
        }
        const result = this.engine.match(request)
        if (result.redirect?.dataUrl) {
          this.bump(details.webContentsId)
          callback({ redirectURL: result.redirect.dataUrl })
          return
        }
        if (result.match) {
          this.bump(details.webContentsId)
          callback({ cancel: true })
          return
        }
      } catch (error) {
        console.error('Ad blocker skipped a request', error)
      }
      callback({})
    })
  }

  async start(): Promise<void> {
    if (!this.enabled || this.engine || this.status === 'loading') return
    this.status = 'loading'
    this.onChange()
    try {
      const enginePath = path.join(app.getPath('userData'), 'adblock-engine.bin')
      this.engine = await ElectronBlocker.fromPrebuiltAdsAndTracking(fetch, {
        path: enginePath,
        read: async (file) => new Uint8Array(await fs.promises.readFile(file)),
        write: (file, buffer) => fs.promises.writeFile(file, buffer)
      })
      this.status = this.enabled ? 'on' : 'off'
    } catch (error) {
      console.error('Ad blocker lists could not be loaded', error)
      this.engine = null
      this.status = 'failed'
    }
    this.onChange()
  }

  private bump(webContentsId: number | undefined): void {
    if (!webContentsId) return
    this.counts.set(webContentsId, (this.counts.get(webContentsId) ?? 0) + 1)
  }
}

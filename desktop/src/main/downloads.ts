import { app, dialog, shell } from 'electron'
import fs from 'node:fs'
import path from 'node:path'
import type { DownloadSnapshot } from '@shared/types'
import { runtime } from './runtime'

interface ActiveDownload {
  id: string
  windowId: number
  filename: string
  received: number
  total: number
  state: DownloadSnapshot['state']
  savePath: string
  item: Electron.DownloadItem | null
}

export class DownloadManager {
  private readonly items: ActiveDownload[] = []
  private seq = 0

  hook(ses: Electron.Session, windowIdFor: (contents: Electron.WebContents | null) => number | null): void {
    ses.on('will-download', (_event, item, contents) => {
      const windowId = windowIdFor(contents)
      if (windowId == null) {
        item.cancel()
        return
      }
      const filename = safeName(item.getFilename())
      const directory = app.getPath('downloads')
      let savePath = uniquePath(directory, filename)
      if (runtime.settings.data.askWhereToSave) {
        const owner = runtime.windows.get(windowId)?.win
        const picked = owner
          ? dialog.showSaveDialogSync(owner, { defaultPath: savePath, title: 'Save file' })
          : dialog.showSaveDialogSync({ defaultPath: savePath, title: 'Save file' })
        if (!picked) {
          item.cancel()
          return
        }
        savePath = picked
      }
      item.setSavePath(savePath)
      const record: ActiveDownload = {
        id: `dl-${Date.now()}-${this.seq++}`,
        windowId,
        filename: path.basename(savePath),
        received: 0,
        total: item.getTotalBytes(),
        state: 'progressing',
        savePath,
        item
      }
      this.items.unshift(record)
      this.publish(windowId)
      item.on('updated', () => {
        record.received = item.getReceivedBytes()
        record.total = item.getTotalBytes()
        record.state = item.isPaused() ? 'interrupted' : 'progressing'
        this.publish(windowId)
      })
      item.once('done', (_done, state) => {
        record.item = null
        record.received = item.getReceivedBytes()
        record.total = item.getTotalBytes()
        record.state = state === 'completed' ? 'completed' : state === 'cancelled' ? 'cancelled' : 'interrupted'
        this.publish(windowId)
      })
    })
  }

  list(windowId: number): DownloadSnapshot[] {
    return this.items
      .filter((item) => item.windowId === windowId)
      .map((item) => ({
        id: item.id,
        filename: item.filename,
        received: item.received,
        total: item.total,
        state: item.state,
        path: item.savePath
      }))
  }

  open(id: string): void {
    const item = this.items.find((entry) => entry.id === id)
    if (item?.state === 'completed') void shell.openPath(item.savePath)
  }

  show(id: string): void {
    const item = this.items.find((entry) => entry.id === id)
    if (item) shell.showItemInFolder(item.savePath)
  }

  cancel(id: string): void {
    const item = this.items.find((entry) => entry.id === id)
    if (item?.state === 'progressing') item.item?.cancel()
  }

  clear(windowId: number): void {
    for (let i = this.items.length - 1; i >= 0; i -= 1) {
      const item = this.items[i]
      if (item.windowId === windowId && item.state !== 'progressing') this.items.splice(i, 1)
    }
    this.publish(windowId)
  }

  private publish(windowId: number): void {
    runtime.windows.get(windowId)?.publish()
  }
}

function safeName(name: string): string {
  const base = path.basename(name).replace(/[<>:"/\\|?*\u0000-\u001f]/g, '_').trim()
  return base || 'download'
}

function uniquePath(directory: string, name: string): string {
  const ext = path.extname(name)
  const stem = path.basename(name, ext)
  let candidate = path.join(directory, name)
  let index = 1
  while (fs.existsSync(candidate)) {
    candidate = path.join(directory, `${stem} (${index})${ext}`)
    index += 1
  }
  return candidate
}

import type { DownloadManager } from './downloads'
import type { ExtensionHost } from './extensions'
import type { Blocker } from './blocker'
import type { JsonStore } from './store'
import type { ShellWindow } from './window'
import type { Settings } from '@shared/settings'
import type { HomeShortcut } from '@shared/types'
import type { BookmarkLibrary } from '@shared/bookmarks'
import type { HistoryEntry } from '@shared/history'
import type { SavedSession } from '@shared/session'

export interface OpenOptions {
  isPrivate?: boolean
  urls?: string[]
  active?: number
}

export interface Runtime {
  settings: JsonStore<Settings>
  bookmarks: JsonStore<BookmarkLibrary>
  history: JsonStore<HistoryEntry[]>
  zooms: JsonStore<Record<string, number>>
  shortcuts: JsonStore<HomeShortcut[]>
  extensions: ExtensionHost
  downloads: DownloadManager
  blocker: Blocker
  windows: Map<number, ShellWindow>
  webPartition: string
  openWindow: (options?: OpenOptions) => ShellWindow
  saveSession: () => void
  readSession: () => SavedSession
  publishAll: () => void
}

export let runtime: Runtime

export function setRuntime(value: Runtime): void {
  runtime = value
}

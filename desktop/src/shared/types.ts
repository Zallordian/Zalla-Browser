import type { Settings } from './settings'

export interface TabSnapshot {
  id: string
  title: string
  url: string
  displayUrl: string
  favicon: string | null
  loading: boolean
  progress: number
  canGoBack: boolean
  canGoForward: boolean
  zoom: number
  kind: 'page' | 'newtab' | 'error'
  error: PageError | null
  blockedCount: number
  bookmarked: boolean
  webContentsId: number
}

export interface ExtensionRecord {
  id: string
  name: string
  version: string
  description: string
  path: string
  owned: boolean
  error?: string
}

export interface PageError {
  title: string
  message: string
  httpsFallback: boolean
}

export interface BookmarkBarItem {
  id: string
  title: string
  url?: string
  folder: boolean
  children?: { id: string; title: string; url: string }[]
}

export interface HomeShortcut {
  id: string
  title: string
  url: string
}

export type UiPanel = 'settings' | 'history' | 'bookmarks' | 'shortcuts' | 'tabs'

export type UiMessage =
  | { type: 'focus-address' }
  | { type: 'find' }
  | { type: 'close-find' }
  | { type: 'open'; panel: UiPanel }
  | { type: 'downloads' }
  | { type: 'status'; text: string }
  | { type: 'find-result'; active: number; total: number }

export interface DownloadSnapshot {
  id: string
  filename: string
  received: number
  total: number
  state: 'progressing' | 'completed' | 'cancelled' | 'interrupted'
  path: string
}

export interface BrowserSnapshot {
  windowId: number
  isPrivate: boolean
  tabs: TabSnapshot[]
  activeTabId: string
  appearance: Settings['appearance']
  themeId: string
  showBookmarkBar: boolean
  bookmarkBar: BookmarkBarItem[]
  searchEngine: string
  searchEngineName: string
  downloads: DownloadSnapshot[]
  blocker: 'off' | 'loading' | 'on' | 'failed'
  onboardingComplete: boolean
  version: string
  shortcuts: HomeShortcut[]
  saying: string
  showSaying: boolean
  showShortcuts: boolean
  newTabBackground: string
  newTabImageUrl: string | null
  homepage: string
  homepageUrl: string
}

export interface AppInfo {
  platform: string
  overlay: boolean
  version: string
}

export interface FindResult {
  active: number
  total: number
}

export type Command =
  | { type: 'tab:new'; url?: string }
  | { type: 'tab:close'; id: string }
  | { type: 'tab:activate'; id: string }
  | { type: 'tab:reorder'; ids: string[] }
  | { type: 'tab:navigate'; id: string; input: string; newTab?: boolean }
  | { type: 'tab:back'; id: string }
  | { type: 'tab:forward'; id: string }
  | { type: 'tab:reload'; id: string; bypassCache?: boolean }
  | { type: 'tab:stop'; id: string }
  | { type: 'tab:home'; id: string }
  | { type: 'tab:zoom'; id: string; direction: 'in' | 'out' | 'reset' }
  | { type: 'tab:find'; id: string; text: string; forward: boolean; again: boolean }
  | { type: 'tab:find-stop'; id: string }
  | { type: 'tab:bookmark'; id: string }
  | { type: 'tab:continue-http'; id: string }
  | { type: 'layout'; top: number; bottom: number; hidePage: boolean }
  | { type: 'suggest'; query: string }
  | { type: 'settings:get' }
  | { type: 'settings:update'; patch: Partial<Settings> }
  | { type: 'history:search'; query: string }
  | { type: 'history:remove'; id: string }
  | { type: 'bookmarks:get' }
  | { type: 'bookmarks:add'; parentId: string; title: string; url: string }
  | { type: 'bookmarks:add-folder'; parentId: string; title: string }
  | { type: 'bookmarks:rename'; id: string; title: string }
  | { type: 'bookmarks:remove'; id: string }
  | { type: 'bookmarks:move'; id: string; direction: 'up' | 'down' }
  | { type: 'bookmarks:open'; id: string; newTab?: boolean }
  | { type: 'bookmarks:import' }
  | { type: 'shortcuts:add'; title: string; url: string }
  | { type: 'shortcuts:remove'; id: string }
  | { type: 'app:default-browser' }
  | { type: 'downloads:open'; id: string }
  | { type: 'downloads:show'; id: string }
  | { type: 'downloads:cancel'; id: string }
  | { type: 'downloads:clear' }
  | { type: 'data:clear'; history: boolean; cookies: boolean; cache: boolean; downloads: boolean }
  | { type: 'extensions:list' }
  | { type: 'extensions:load-unpacked' }
  | { type: 'extensions:load-crx' }
  | { type: 'extensions:remove'; id: string }
  | { type: 'extensions:install-store'; id: string }
  | { type: 'browsers:detect' }
  | { type: 'browsers:import'; id: string }
  | { type: 'newtab:image' }
  | { type: 'window:minimize' }
  | { type: 'window:maximize' }
  | { type: 'window:close' }
  | { type: 'window:new'; private: boolean }
  | { type: 'window:devtools' }
  | { type: 'window:print' }
  | { type: 'app:quit' }

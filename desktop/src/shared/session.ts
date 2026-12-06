export interface SavedTab {
  url: string
  title: string
}

export interface SavedWindow {
  tabs: SavedTab[]
  active: number
}

export interface SavedSession {
  windows: SavedWindow[]
}

const MAX_TABS = 30
const MAX_WINDOWS = 8

export function normalizeSession(raw: unknown): SavedSession {
  if (!raw || typeof raw !== 'object') return { windows: [] }
  const windows = (raw as { windows?: unknown }).windows
  if (!Array.isArray(windows)) return { windows: [] }
  const saved: SavedWindow[] = []
  for (const window of windows.slice(0, MAX_WINDOWS)) {
    if (!window || typeof window !== 'object') continue
    const tabsRaw = (window as { tabs?: unknown }).tabs
    if (!Array.isArray(tabsRaw)) continue
    const tabs: SavedTab[] = []
    for (const tab of tabsRaw.slice(0, MAX_TABS)) {
      if (!tab || typeof tab !== 'object') continue
      const url = typeof (tab as { url?: unknown }).url === 'string' ? (tab as { url: string }).url : ''
      const title = typeof (tab as { title?: unknown }).title === 'string' ? (tab as { title: string }).title : ''
      if (url && !/^https?:\/\//i.test(url)) continue
      tabs.push({ url, title: title.slice(0, 300) })
    }
    if (!tabs.length) tabs.push({ url: '', title: 'New tab' })
    const active = Math.min(tabs.length - 1, Math.max(0, Number((window as { active?: unknown }).active) || 0))
    saved.push({ tabs, active })
  }
  return { windows: saved }
}

import fs from 'node:fs'
import os from 'node:os'
import path from 'node:path'

export interface FoundBrowser {
  id: 'chrome' | 'edge' | 'brave' | 'firefox'
  name: string
  bookmarks: number
  history: number
}

export interface ImportedPlace {
  title: string
  url: string
  visitedAt?: number
}

interface BookmarkNode {
  type?: string
  name?: string
  url?: string
  children?: BookmarkNode[]
}

const chromium = [
  { id: 'chrome' as const, name: 'Chrome', root: ['Google', 'Chrome', 'User Data', 'Default'] },
  { id: 'edge' as const, name: 'Edge', root: ['Microsoft', 'Edge', 'User Data', 'Default'] },
  { id: 'brave' as const, name: 'Brave', root: ['BraveSoftware', 'Brave-Browser', 'User Data', 'Default'] }
]

export function detectInstalledBrowsers(localAppData = process.env.LOCALAPPDATA || '', appData = process.env.APPDATA || ''): FoundBrowser[] {
  const found: FoundBrowser[] = []
  for (const browser of chromium) {
    const dir = path.join(localAppData, ...browser.root)
    if (!fs.existsSync(dir)) continue
    const bookmarks = fs.existsSync(path.join(dir, 'Bookmarks')) ? countChromeBookmarks(path.join(dir, 'Bookmarks')) : 0
    const history = fs.existsSync(path.join(dir, 'History')) ? 1 : 0
    found.push({ id: browser.id, name: browser.name, bookmarks, history })
  }
  const firefox = firefoxProfile(appData)
  if (firefox && fs.existsSync(path.join(firefox, 'places.sqlite'))) {
    found.push({ id: 'firefox', name: 'Firefox', bookmarks: 1, history: 1 })
  }
  return found
}

export function chromiumProfileDir(id: 'chrome' | 'edge' | 'brave', localAppData = process.env.LOCALAPPDATA || ''): string | null {
  const browser = chromium.find((item) => item.id === id)
  if (!browser) return null
  const dir = path.join(localAppData, ...browser.root)
  return fs.existsSync(dir) ? dir : null
}

export function readChromeBookmarks(file: string): ImportedPlace[] {
  const raw = JSON.parse(fs.readFileSync(file, 'utf8')) as { roots?: Record<string, BookmarkNode> }
  const pages: ImportedPlace[] = []
  const walk = (node: BookmarkNode | undefined) => {
    if (!node) return
    if (node.type === 'url' && node.url && /^https?:\/\//i.test(node.url)) {
      pages.push({ title: node.name || node.url, url: node.url })
    }
    node.children?.forEach(walk)
  }
  Object.values(raw.roots || {}).forEach(walk)
  return pages
}

export function firefoxProfile(appData = process.env.APPDATA || ''): string | null {
  const ini = path.join(appData, 'Mozilla', 'Firefox', 'profiles.ini')
  if (!fs.existsSync(ini)) return null
  const text = fs.readFileSync(ini, 'utf8')
  const blocks = text.split(/\r?\n\r?\n/)
  let fallback: string | null = null
  for (const block of blocks) {
    const pathLine = block.match(/^Path=(.+)$/m)
    if (!pathLine) continue
    const relative = !/IsRelative=0/.test(block)
    const profile = relative ? path.join(appData, 'Mozilla', 'Firefox', pathLine[1]) : pathLine[1]
    if (/Default=1/.test(block)) return profile
    fallback = fallback || profile
  }
  return fallback
}

function countChromeBookmarks(file: string): number {
  try {
    return readChromeBookmarks(file).length
  } catch {
    return 0
  }
}

/** Chrome stores visit time as microseconds since 1601-01-01. */
export function chromeTimeToUnix(value: number): number {
  if (!value) return Date.now()
  return Math.round(value / 1000 - 11644473600000)
}

export function tempCopy(file: string): string {
  const dest = path.join(os.tmpdir(), `zalla-import-${Date.now()}-${path.basename(file)}`)
  fs.copyFileSync(file, dest)
  return dest
}

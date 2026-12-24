import fs from 'node:fs'
import { randomUUID } from 'node:crypto'
import { createRequire } from 'node:module'
import path from 'node:path'

const require = createRequire(import.meta.url)
import { addBookmark, findBookmarkByUrl } from '@shared/bookmarks'
import {
  chromeTimeToUnix,
  chromiumProfileDir,
  detectInstalledBrowsers,
  firefoxProfile,
  readChromeBookmarks,
  tempCopy,
  type FoundBrowser,
  type ImportedPlace
} from '@shared/browser-import'
import { recordVisit } from '@shared/history'
import { runtime } from './runtime'

export { detectInstalledBrowsers }

export function importInstalledBrowser(id: string): string {
  if (id === 'firefox') return importFirefox()
  if (id === 'chrome' || id === 'edge' || id === 'brave') return importChromium(id)
  return 'Zalla does not know that browser.'
}

function importChromium(id: 'chrome' | 'edge' | 'brave'): string {
  const dir = chromiumProfileDir(id)
  if (!dir) return 'That browser is not installed for this Windows account.'
  const name = id === 'chrome' ? 'Chrome' : id === 'edge' ? 'Edge' : 'Brave'
  let bookmarks = 0
  const bookmarkFile = path.join(dir, 'Bookmarks')
  if (fs.existsSync(bookmarkFile)) bookmarks = rememberBookmarks(readChromeBookmarks(bookmarkFile))
  let history = 0
  const historyFile = path.join(dir, 'History')
  if (fs.existsSync(historyFile)) history = rememberHistory(readChromiumHistory(historyFile))
  return `${name}: imported ${bookmarks} bookmarks and ${history} history items.`
}

function importFirefox(): string {
  const profile = firefoxProfile()
  if (!profile) return 'Firefox is not installed for this Windows account.'
  const db = path.join(profile, 'places.sqlite')
  if (!fs.existsSync(db)) return 'Firefox is installed, but Zalla could not find its places database.'
  const places = readFirefox(db)
  const bookmarks = rememberBookmarks(places.bookmarks)
  const history = rememberHistory(places.history)
  return `Firefox: imported ${bookmarks} bookmarks and ${history} history items.`
}

function rememberBookmarks(pages: ImportedPlace[]): number {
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
  if (added) runtime.bookmarks.saveSoon()
  runtime.publishAll()
  return added
}

function rememberHistory(pages: ImportedPlace[]): number {
  let added = 0
  for (const page of pages) {
    const before = runtime.history.data.length
    runtime.history.data = recordVisit(runtime.history.data, {
      id: randomUUID(),
      url: page.url,
      title: page.title,
      at: page.visitedAt || Date.now()
    })
    if (runtime.history.data.length !== before || runtime.history.data[0]?.url === page.url) added += 1
  }
  if (pages.length) runtime.history.saveSoon()
  return Math.min(added, pages.length)
}

function readChromiumHistory(file: string): ImportedPlace[] {
  return readSqlite(file, 'SELECT url, title, last_visit_time FROM urls WHERE url LIKE \'http%\' ORDER BY last_visit_time DESC LIMIT 500', (row) => ({
    url: String(row.url || ''),
    title: String(row.title || row.url || ''),
    visitedAt: chromeTimeToUnix(Number(row.last_visit_time || 0))
  }))
}

function readFirefox(file: string): { bookmarks: ImportedPlace[]; history: ImportedPlace[] } {
  const bookmarks = readSqlite(
    file,
    'SELECT p.url as url, b.title as title FROM moz_bookmarks b JOIN moz_places p ON p.id = b.fk WHERE b.type = 1 AND p.url LIKE \'http%\' LIMIT 500',
    (row) => ({ url: String(row.url || ''), title: String(row.title || row.url || '') })
  )
  const history = readSqlite(
    file,
    'SELECT url, title, last_visit_date FROM moz_places WHERE url LIKE \'http%\' AND last_visit_date IS NOT NULL ORDER BY last_visit_date DESC LIMIT 500',
    (row) => ({
      url: String(row.url || ''),
      title: String(row.title || row.url || ''),
      visitedAt: Math.round(Number(row.last_visit_date || 0) / 1000)
    })
  )
  return { bookmarks, history }
}

function readSqlite(file: string, sql: string, map: (row: Record<string, unknown>) => ImportedPlace): ImportedPlace[] {
  const copy = tempCopy(file)
  try {
    const sqlite = require(['node', 'sqlite'].join(':')) as {
      DatabaseSync: new (path: string, options?: { readOnly?: boolean }) => {
        prepare: (sql: string) => { all: () => Record<string, unknown>[] }
        close: () => void
      }
    }
    const db = new sqlite.DatabaseSync(copy, { readOnly: true })
    const rows = db.prepare(sql).all()
    db.close()
    return rows.map(map).filter((row) => /^https?:\/\//i.test(row.url))
  } catch (error) {
    console.error('Could not read browser history', error)
    return []
  } finally {
    fs.rmSync(copy, { force: true })
  }
}

export type { FoundBrowser }

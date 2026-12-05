import { describe, expect, it } from 'vitest'
import { readFileSync, readdirSync, statSync } from 'node:fs'
import { join } from 'node:path'
import { resolveAddress, searchUrl, validCustomTemplate } from './search'
import { isLocalOrPrivate, upgradedHttpsUrl } from './https'
import { recordVisit, HISTORY_LIMIT } from './history'
import { addBookmark, emptyLibrary, findBookmarkByUrl, moveBookmark, removeBookmark, renameBookmark } from './bookmarks'
import { stepZoom } from './zoom'
import { buildSuggestions } from './suggestions'
import { sanitizeSettings } from './settings'
import { normalizeSession } from './session'
import { crxZipOffset, manifestRoot, safeZipPath } from './crx'
import { themeById } from './themes'
import { extensionSupport } from './support'
import { createSayingDeck, nextSaying, newTabSayings } from './sayings'
import { parseBookmarkHtml } from './bookmark-html'
import { contrastRatio } from './contrast'
import { readChromeBookmarks } from './browser-import'
import { mkdtempSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'

describe('address bar', () => {
  it('searches with Brave by default', () => {
    expect(searchUrl('brave', 'zalla browser')).toBe('https://search.brave.com/search?q=zalla+browser')
  })

  it('uses the Startpage query name', () => {
    expect(searchUrl('startpage', 'recipes')).toBe('https://www.startpage.com/sp/search?query=recipes')
  })

  it('opens bare domains over https and searches phrases', () => {
    expect(resolveAddress('example.com/docs', 'brave')).toBe('https://example.com/docs')
    expect(resolveAddress('localhost:3000', 'brave')).toBe('https://localhost:3000/')
    expect(resolveAddress('how to bake bread', 'google')).toBe('https://www.google.com/search?q=how+to+bake+bread')
  })

  it('keeps an explicit http address and rejects scripts', () => {
    expect(resolveAddress('http://example.com/a', 'brave')).toBe('http://example.com/a')
    expect(resolveAddress('javascript:alert(1)', 'brave')).toBeNull()
  })

  it('accepts a custom template only when %s is in an http address', () => {
    expect(validCustomTemplate('https://example.com/search?q=%s')).toBe('https://example.com/search?q=%s')
    expect(validCustomTemplate('https://example.com/search')).toBeNull()
    expect(searchUrl('custom', 'cats', 'https://example.com/search?q=%s')).toBe('https://example.com/search?q=cats')
    expect(searchUrl('custom', 'cats', 'not a url')).toBe('https://search.brave.com/search?q=cats')
  })
})

describe('https only', () => {
  it('upgrades public http and leaves local addresses alone', () => {
    expect(upgradedHttpsUrl('http://example.com/a')).toBe('https://example.com/a')
    expect(upgradedHttpsUrl('http://example.com:80/a')).toBe('https://example.com/a')
    expect(upgradedHttpsUrl('https://example.com')).toBeNull()
    expect(upgradedHttpsUrl('http://localhost/app')).toBeNull()
    expect(upgradedHttpsUrl('http://192.168.1.20/')).toBeNull()
    expect(upgradedHttpsUrl('http://10.1.2.3/')).toBeNull()
    expect(upgradedHttpsUrl('http://printer/')).toBeNull()
    expect(isLocalOrPrivate('100.64.1.2')).toBe(true)
    expect(isLocalOrPrivate('172.16.0.1')).toBe(true)
    expect(isLocalOrPrivate('8.8.8.8')).toBe(false)
  })

  it('skips a host the person chose to open over http', () => {
    expect(upgradedHttpsUrl('http://example.com/a', new Set(['example.com']))).toBeNull()
  })
})

describe('history and bookmarks', () => {
  it('dedupes history and caps the list', () => {
    let entries = recordVisit([], { id: '1', url: 'https://example.com/a#top', title: 'Example', at: 1 })
    entries = recordVisit(entries, { id: '2', url: 'https://example.com/a', title: 'Updated', at: 2 })
    expect(entries).toHaveLength(1)
    expect(entries[0].title).toBe('Updated')
    expect(entries[0].visits).toBe(2)
    expect(recordVisit(entries, { id: '3', url: 'zalla://newtab', title: 'New', at: 3 })).toEqual(entries)
    for (let i = 0; i < HISTORY_LIMIT + 5; i += 1) {
      entries = recordVisit(entries, { id: String(i), url: `https://example.com/${i}`, title: String(i), at: i })
    }
    expect(entries).toHaveLength(HISTORY_LIMIT)
  })

  it('adds, renames, reorders, and removes bookmarks without dropping the bar', () => {
    let library = addBookmark(emptyLibrary(), 'bar', { id: 'a', title: 'A', url: 'https://a.example/' })
    library = addBookmark(library, 'bar', { id: 'b', title: 'B', url: 'https://b.example' })
    expect(findBookmarkByUrl(library, 'https://a.example')?.title).toBe('A')
    library = renameBookmark(library, 'a', 'Alpha')
    library = moveBookmark(library, 'a', 'down')
    expect(library.bar.children?.map((item) => item.id)).toEqual(['b', 'a'])
    library = removeBookmark(library, 'bar')
    expect(library.bar.id).toBe('bar')
    library = removeBookmark(library, 'a')
    expect(library.bar.children).toHaveLength(1)
  })
})

describe('zoom, suggestions, settings, session', () => {
  it('steps through zoom levels and resets', () => {
    expect(stepZoom(1, 'in')).toBe(1.1)
    expect(stepZoom(1, 'out')).toBe(0.9)
    expect(stepZoom(5, 'in')).toBe(5)
    expect(stepZoom(2.5, 'reset')).toBe(1)
  })

  it('puts a search row under local matches', () => {
    const items = buildSuggestions(
      'exa',
      'https://search.brave.com/search?q=exa',
      'Brave Search',
      [{ title: 'Example', url: 'https://example.com' }],
      [{ title: 'Extra', url: 'https://extra.test' }]
    )
    expect(items.some((item) => item.kind === 'search')).toBe(true)
    expect(items[0].kind).not.toBe('search')
  })

  it('falls back when settings or a session file is junk', () => {
    expect(sanitizeSettings(null).themeId).toBe('zallaRed')
    expect(sanitizeSettings({ themeId: 'ocean', httpsOnly: false }).httpsOnly).toBe(false)
    expect(normalizeSession({ windows: [{ tabs: [{ url: 'file:///tmp' }, { url: 'https://zalla.example' }], active: 4 }] }).windows[0]).toEqual({
      tabs: [{ url: 'https://zalla.example', title: '' }],
      active: 0
    })
  })
})

describe('extensions package and theme', () => {
  it('reads a CRX3 header and rejects unsafe zip paths', () => {
    const bytes = new Uint8Array(16)
    bytes.set([0x43, 0x72, 0x32, 0x34, 3, 0, 0, 0, 4, 0, 0, 0])
    expect(crxZipOffset(bytes)).toBe(16)
    expect(safeZipPath('../secret')).toBeNull()
    expect(safeZipPath('icons/icon.png')).toBe('icons/icon.png')
    expect(manifestRoot(['ext/manifest.json', 'ext/background.js'])).toBe('ext')
  })

  it('keeps Zalla Red as the primary accent', () => {
    expect(themeById('zallaRed').primary).toBe('#E33B4F')
    expect(themeById('missing').id).toBe('zallaRed')
  })

  it('says which extension pieces are missing', () => {
    expect(extensionSupport.missing.join(' ')).toMatch(/Private windows/)
    expect(extensionSupport.missing.join(' ')).toMatch(/webRequest|Network watching/)
  })
})

describe('new tab sayings and bookmark import', () => {
  it('does not repeat a saying until the deck is used up', () => {
    const deck = createSayingDeck(['one', 'two', 'three'])
    const seen = [nextSaying(deck, () => 0), nextSaying(deck, () => 0), nextSaying(deck, () => 0)]
    expect(new Set(seen).size).toBe(3)
    expect(newTabSayings).toContain('Built around you.')
    expect(newTabSayings.join(' ')).not.toContain('phone')
  })

  it('reads bookmark HTML links', () => {
    const pages = parseBookmarkHtml('<DL><DT><A HREF="https://example.com/a">Example</A></DT><DT><A HREF="javascript:alert(1)">Skip</A></DT></DL>')
    expect(pages).toEqual([{ title: 'Example', url: 'https://example.com/a' }])
  })
})

describe('contrast and chrome bookmarks', () => {
  it('keeps dark-mode text readable on the dark background', () => {
    expect(contrastRatio('#f7f2f4', '#141216')).toBeGreaterThan(4.5)
    expect(contrastRatio('#f7f2f4', '#241c20')).toBeGreaterThan(4.5)
    expect(contrastRatio('#f7f2f4', '#32282c')).toBeGreaterThan(4.5)
    expect(contrastRatio('#1c1416', '#f4f0f2')).toBeGreaterThan(4.5)
  })

  it('reads a Chrome bookmarks file', () => {
    const dir = mkdtempSync(join(tmpdir(), 'zalla-bookmarks-'))
    const file = join(dir, 'Bookmarks')
    writeFileSync(file, JSON.stringify({
      roots: { bookmark_bar: { children: [{ type: 'url', name: 'Example', url: 'https://example.com' }, { type: 'url', name: 'Bad', url: 'javascript:alert(1)' }] } }
    }))
    expect(readChromeBookmarks(file)).toEqual([{ title: 'Example', url: 'https://example.com' }])
  })
})

describe('copy', () => {
  it('has no em dashes in the desktop source', () => {
    const root = join(import.meta.dirname, '..')
    const files = walk(root).filter((file) => /\.(ts|tsx|css|html|md)$/.test(file))
    const hits = files.filter((file) => readFileSync(file, 'utf8').includes('\u2014'))
    expect(hits).toEqual([])
  })
})

function walk(dir: string): string[] {
  const found: string[] = []
  for (const name of readdirSync(dir)) {
    if (name === 'node_modules' || name === 'out' || name === 'release') continue
    const full = join(dir, name)
    if (statSync(full).isDirectory()) found.push(...walk(full))
    else found.push(full)
  }
  return found
}

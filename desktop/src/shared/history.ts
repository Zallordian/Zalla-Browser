export interface HistoryEntry {
  id: string
  url: string
  title: string
  visitedAt: number
  visits: number
}

export const HISTORY_LIMIT = 500

/** Keep http(s) visits, drop the hash, and ignore everything else. */
export function canonicalHistoryUrl(raw: string): string | null {
  try {
    const url = new URL(raw)
    if (url.protocol !== 'http:' && url.protocol !== 'https:') return null
    if (!url.hostname) return null
    url.hash = ''
    return url.toString()
  } catch {
    return null
  }
}

export function recordVisit(
  entries: HistoryEntry[],
  visit: { id: string; url: string; title: string; at: number },
  limit = HISTORY_LIMIT
): HistoryEntry[] {
  const url = canonicalHistoryUrl(visit.url)
  if (!url) return entries
  const title = visit.title.trim() || url
  const existing = entries.find((entry) => entry.url === url)
  const next: HistoryEntry = existing
    ? { ...existing, title, visitedAt: visit.at, visits: existing.visits + 1 }
    : { id: visit.id, url, title, visitedAt: visit.at, visits: 1 }
  return [next, ...entries.filter((entry) => entry.url !== url)].slice(0, limit)
}

export function searchHistory(entries: HistoryEntry[], query: string): HistoryEntry[] {
  const needle = query.trim().toLowerCase()
  if (!needle) return entries
  return entries.filter(
    (entry) => entry.title.toLowerCase().includes(needle) || entry.url.toLowerCase().includes(needle)
  )
}

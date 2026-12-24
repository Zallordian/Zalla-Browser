export interface Suggestion {
  id: string
  kind: 'search' | 'bookmark' | 'history' | 'url'
  title: string
  url: string
  subtitle: string
}

export interface SuggestionSource {
  title: string
  url: string
}

function score(query: string, item: SuggestionSource): number {
  const needle = query.toLowerCase()
  const title = item.title.toLowerCase()
  const url = item.url.toLowerCase()
  if (title.startsWith(needle) || url.includes(`://${needle}`)) return 0
  if (title.includes(needle)) return 1
  if (url.includes(needle)) return 2
  return 3
}

export function buildSuggestions(
  query: string,
  resolved: string | null,
  engineName: string,
  bookmarks: SuggestionSource[],
  history: SuggestionSource[]
): Suggestion[] {
  const trimmed = query.trim()
  if (!trimmed) return []
  const items: Suggestion[] = []
  const seen = new Set<string>()
  const push = (item: Suggestion) => {
    if (seen.has(item.url)) return
    seen.add(item.url)
    items.push(item)
  }

  if (resolved && /^https?:\/\//i.test(trimmed)) {
    push({ id: 'go', kind: 'url', title: resolved, url: resolved, subtitle: 'Open this address' })
  } else if (resolved && !resolved.includes(encodeURIComponent(trimmed)) && looksDirect(trimmed)) {
    push({ id: 'go', kind: 'url', title: trimmed, url: resolved, subtitle: 'Open this site' })
  }

  const matches = [...bookmarks.map((item) => ({ ...item, kind: 'bookmark' as const })), ...history.map((item) => ({ ...item, kind: 'history' as const }))]
    .filter((item) => score(trimmed, item) < 3)
    .sort((a, b) => score(trimmed, a) - score(trimmed, b))
    .slice(0, 6)

  for (const match of matches) {
    push({
      id: `${match.kind}:${match.url}`,
      kind: match.kind,
      title: match.title || match.url,
      url: match.url,
      subtitle: match.kind === 'bookmark' ? 'Bookmark' : hostOf(match.url)
    })
  }

  if (resolved) {
    push({
      id: 'search',
      kind: 'search',
      title: trimmed,
      url: resolved,
      subtitle: `Search ${engineName}`
    })
  }
  return items.slice(0, 8)
}

function looksDirect(text: string): boolean {
  return !/\s/.test(text) && (text.includes('.') || text.startsWith('localhost'))
}

function hostOf(url: string): string {
  try {
    return new URL(url).hostname
  } catch {
    return url
  }
}

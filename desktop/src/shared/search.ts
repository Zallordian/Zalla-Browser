/** Search engines match the iPhone app, including Brave Search as the default. */

export type SearchEngineId =
  | 'google'
  | 'bing'
  | 'duckduckgo'
  | 'brave'
  | 'startpage'
  | 'ecosia'
  | 'kagi'
  | 'custom'

export type PrivacyLevel = 'little' | 'some' | 'lot'

export interface SearchEngine {
  id: SearchEngineId
  name: string
  endpoint: string
  query: string
  privacy: PrivacyLevel | null
  summary: string
  reason: string
  policyUrl: string | null
}

export const searchEngines: SearchEngine[] = [
  {
    id: 'brave',
    name: 'Brave Search',
    endpoint: 'https://search.brave.com/search',
    query: 'q',
    privacy: 'little',
    summary: "No profile, and your IP address isn't kept with searches.",
    reason: "Keeps search words without your IP address or device, and doesn't build a profile of you.",
    policyUrl: 'https://search.brave.com/help/privacy-policy'
  },
  {
    id: 'duckduckgo',
    name: 'DuckDuckGo',
    endpoint: 'https://duckduckgo.com/',
    query: 'q',
    privacy: 'little',
    summary: "Doesn't keep your IP address. Ads follow the search, not you.",
    reason: "Doesn't save your IP address with your searches. Ads match what you searched, not who you are.",
    policyUrl: 'https://duckduckgo.com/privacy'
  },
  {
    id: 'startpage',
    name: 'Startpage',
    endpoint: 'https://www.startpage.com/sp/search',
    query: 'query',
    privacy: 'little',
    summary: 'Google results without your IP address. Part of System1, a marketing company.',
    reason: "Gets Google results without passing on your IP address, and doesn't log searches. Part of System1, a marketing company.",
    policyUrl: 'https://www.startpage.com/en/privacy-policy/'
  },
  {
    id: 'kagi',
    name: 'Kagi (Paid)',
    endpoint: 'https://kagi.com/search',
    query: 'q',
    privacy: 'little',
    summary: "No ads, and searches aren't tied to your account.",
    reason: "No ads, and searches aren't linked to your account. You need a paid Kagi account to use it.",
    policyUrl: 'https://kagi.com/privacy'
  },
  {
    id: 'ecosia',
    name: 'Ecosia',
    endpoint: 'https://www.ecosia.org/search',
    query: 'q',
    privacy: 'some',
    summary: 'Passes your search and IP address to Bing or Google.',
    reason: 'Sends your search and IP address to Bing or Google for results. Ecosia removes its own copy of your IP within a week.',
    policyUrl: 'https://www.ecosia.org/privacy'
  },
  {
    id: 'google',
    name: 'Google',
    endpoint: 'https://www.google.com/search',
    query: 'q',
    privacy: 'lot',
    summary: 'Can link searches to your Google Account for ads.',
    reason: 'Keeps your searches and can link them to your Google Account to personalize results and ads.',
    policyUrl: 'https://policies.google.com/privacy'
  },
  {
    id: 'bing',
    name: 'Bing',
    endpoint: 'https://www.bing.com/search',
    query: 'q',
    privacy: 'lot',
    summary: 'Keeps searches to personalize results and ads.',
    reason: 'Microsoft keeps searches with identifiers and uses them to personalize results and ads.',
    policyUrl: 'https://privacy.microsoft.com/privacystatement'
  },
  {
    id: 'custom',
    name: 'Custom URL',
    endpoint: '',
    query: 'q',
    privacy: null,
    summary: "Zalla can't rate a custom search site. Check that site's privacy policy.",
    reason: "Zalla can't rate a custom search site. Check that site's privacy policy.",
    policyUrl: null
  }
]

export const defaultSearchEngine: SearchEngineId = 'brave'
export const privacyRatedOn = 'November 2026'
export const customSearchNote = "Zalla can't rate a custom search site. Check that site's privacy policy."

const byId = new Map(searchEngines.map((engine) => [engine.id, engine]))

export function engineById(id: string): SearchEngine {
  return byId.get(id as SearchEngineId) ?? byId.get(defaultSearchEngine)!
}

export function privacyLabel(level: PrivacyLevel): string {
  if (level === 'little') return 'Collects very little'
  if (level === 'some') return 'Collects some'
  return 'Collects a lot'
}

/** A usable custom search address: http or https, with %s where the words go. */
export function validCustomTemplate(raw: string | undefined | null): string | null {
  const text = raw?.trim() ?? ''
  if (!text.includes('%s')) return null
  try {
    const probe = new URL(text.replaceAll('%s', 'test'))
    if (probe.protocol !== 'http:' && probe.protocol !== 'https:') return null
    if (!probe.hostname) return null
    return text
  } catch {
    return null
  }
}

function encodeQuery(query: string): string {
  return encodeURIComponent(query)
}

export function searchUrl(engineId: string, query: string, customTemplate?: string | null): string | null {
  const trimmed = query.trim()
  if (!trimmed) return null
  const engine = engineById(engineId)
  if (engine.id === 'custom') {
    const template = validCustomTemplate(customTemplate)
    if (!template) return searchUrl(defaultSearchEngine, trimmed)
    const next = template.replaceAll('%s', encodeQuery(trimmed))
    return isWebUrl(next) ? next : searchUrl(defaultSearchEngine, trimmed)
  }
  const url = new URL(engine.endpoint)
  url.searchParams.set(engine.query, trimmed)
  return url.toString()
}

export function isWebUrl(value: string): boolean {
  try {
    const url = new URL(value)
    return (url.protocol === 'http:' || url.protocol === 'https:') && Boolean(url.hostname)
  } catch {
    return false
  }
}

function looksLikeHost(text: string): boolean {
  if (/[\s]/.test(text) || text.includes('://')) return false
  const lower = text.toLowerCase()
  if (lower.startsWith('javascript:') || lower.startsWith('data:') || lower.startsWith('file:')) return false
  const hostport = text.split(/[/?#]/)[0]
  const hostname = hostport.replace(/:\d+$/, '')
  if (!hostname || hostname.startsWith('.') || hostname.endsWith('.')) return false
  if (hostname === 'localhost' || hostname.endsWith('.localhost') || hostname.endsWith('.local')) return true
  if (/^\d{1,3}(\.\d{1,3}){3}$/.test(hostname)) return true
  if (hostname.includes(':')) return true
  return hostname.includes('.')
}

/**
 * Turn typed text into a page address or a search URL.
 * Explicit http and https addresses load as typed. Bare hosts become https.
 * Everything else is a search.
 */
export function resolveAddress(input: string, engineId: string, customTemplate?: string | null): string | null {
  const text = input.trim()
  if (!text) return null
  const lower = text.toLowerCase()
  if (
    lower.startsWith('javascript:') ||
    lower.startsWith('data:') ||
    lower.startsWith('file:') ||
    lower.startsWith('vbscript:') ||
    lower.startsWith('blob:')
  ) {
    return null
  }
  if (/^https?:\/\//i.test(text)) {
    return isWebUrl(text) ? new URL(text).toString() : null
  }
  if (looksLikeHost(text)) {
    const url = new URL(`https://${text}`)
    if (url.username || url.password || !url.hostname) return null
    return url.toString()
  }
  return searchUrl(engineId, text, customTemplate)
}

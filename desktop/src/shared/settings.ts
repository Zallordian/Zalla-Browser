import { defaultSearchEngine, type SearchEngineId, engineById, validCustomTemplate } from './search'
import { defaultThemeId, themeById } from './themes'

export type Appearance = 'system' | 'light' | 'dark'
export type NewTabBackground = 'accent' | 'dusk' | 'ember' | 'ocean' | 'forest' | 'paper' | 'image'
export type Homepage = 'newtab' | 'custom'

export const newTabBackgrounds: { id: NewTabBackground; name: string }[] = [
  { id: 'accent', name: 'Accent wash' },
  { id: 'dusk', name: 'Dusk' },
  { id: 'ember', name: 'Ember' },
  { id: 'ocean', name: 'Ocean' },
  { id: 'forest', name: 'Forest' },
  { id: 'paper', name: 'Paper' },
  { id: 'image', name: 'Your picture' }
]

export interface Settings {
  appearance: Appearance
  themeId: string
  searchEngine: SearchEngineId
  customSearchTemplate: string
  httpsOnly: boolean
  blockAdsAndTrackers: boolean
  showBookmarkBar: boolean
  restoreSession: boolean
  onboardingComplete: boolean
  askWhereToSave: boolean
  showSaying: boolean
  showShortcuts: boolean
  newTabBackground: NewTabBackground
  homepage: Homepage
  homepageUrl: string
}

export const defaultSettings: Settings = {
  appearance: 'system',
  themeId: defaultThemeId,
  searchEngine: defaultSearchEngine,
  customSearchTemplate: '',
  httpsOnly: true,
  blockAdsAndTrackers: true,
  showBookmarkBar: true,
  restoreSession: true,
  onboardingComplete: false,
  askWhereToSave: false,
  showSaying: true,
  showShortcuts: true,
  newTabBackground: 'accent',
  homepage: 'newtab',
  homepageUrl: ''
}

export function sanitizeSettings(raw: unknown): Settings {
  const next = { ...defaultSettings }
  if (!raw || typeof raw !== 'object') return next
  const record = raw as Partial<Settings>
  if (record.appearance === 'light' || record.appearance === 'dark' || record.appearance === 'system') {
    next.appearance = record.appearance
  }
  if (typeof record.themeId === 'string' && themeById(record.themeId).id === record.themeId) {
    next.themeId = record.themeId
  }
  if (typeof record.searchEngine === 'string' && engineById(record.searchEngine).id === record.searchEngine) {
    next.searchEngine = record.searchEngine as SearchEngineId
  }
  if (typeof record.customSearchTemplate === 'string') {
    next.customSearchTemplate = validCustomTemplate(record.customSearchTemplate) ?? record.customSearchTemplate.slice(0, 500)
  }
  for (const key of ['httpsOnly', 'blockAdsAndTrackers', 'showBookmarkBar', 'restoreSession', 'onboardingComplete', 'askWhereToSave', 'showSaying', 'showShortcuts'] as const) {
    if (typeof record[key] === 'boolean') next[key] = record[key]
  }
  if (typeof record.newTabBackground === 'string' && newTabBackgrounds.some((item) => item.id === record.newTabBackground)) {
    next.newTabBackground = record.newTabBackground
  }
  if (record.homepage === 'newtab' || record.homepage === 'custom') next.homepage = record.homepage
  if (typeof record.homepageUrl === 'string') next.homepageUrl = record.homepageUrl.slice(0, 500)
  return next
}

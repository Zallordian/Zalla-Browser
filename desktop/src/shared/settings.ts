import { defaultSearchEngine, type SearchEngineId, engineById, validCustomTemplate } from './search'
import { defaultThemeId, themeById } from './themes'

export type Appearance = 'system' | 'light' | 'dark'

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
  askWhereToSave: false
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
  for (const key of ['httpsOnly', 'blockAdsAndTrackers', 'showBookmarkBar', 'restoreSession', 'onboardingComplete', 'askWhereToSave'] as const) {
    if (typeof record[key] === 'boolean') next[key] = record[key]
  }
  return next
}

import type { AppInfo, BrowserSnapshot, Command, UiMessage } from '@shared/types'

export interface ZallaApi {
  getInfo: () => Promise<AppInfo>
  getState: () => Promise<BrowserSnapshot | null>
  command: (command: Command) => Promise<unknown>
  onState: (callback: (state: BrowserSnapshot) => void) => () => void
  onUi: (callback: (message: UiMessage) => void) => () => void
}

declare global {
  interface Window {
    zalla: ZallaApi
  }
}

export {}

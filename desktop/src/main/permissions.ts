import { dialog, shell } from 'electron'
import { isWebUrl } from '@shared/search'

const PROMPTS: Record<string, string> = {
  media: 'use your camera or microphone',
  geolocation: 'see your location',
  notifications: 'show notifications',
  midi: 'use a MIDI device',
  'midiSysex': 'use a MIDI device',
  idle: 'see when you are idle',
  'clipboard-read': 'read the clipboard',
  'clipboard-sanitized-write': 'write to the clipboard',
  pointerLock: 'lock the pointer',
  fullscreen: 'use full screen',
  openExternal: 'open another app'
}

export function hardenSession(ses: Electron.Session): void {
  ses.setPermissionRequestHandler((contents, permission, callback) => {
    const label = PROMPTS[permission]
    if (!label) {
      callback(false)
      return
    }
    const host = safeHost(contents.getURL())
    void dialog
      .showMessageBox({
        type: 'question',
        buttons: ['Block', 'Allow'],
        defaultId: 0,
        cancelId: 0,
        noLink: true,
        title: 'Permission',
        message: `${host} wants to ${label}.`,
        detail: 'You can close the site later if you change your mind. Zalla will ask again next time.'
      })
      .then((result) => callback(result.response === 1))
      .catch(() => callback(false))
  })

  ses.setPermissionCheckHandler((_contents, permission) => {
    return permission === 'clipboard-sanitized-write' || permission === 'fullscreen'
  })
}

export function isAllowedPageUrl(url: string): boolean {
  if (url === 'about:blank') return true
  if (url.startsWith('chrome-extension://')) return true
  if (url.startsWith('devtools://')) return true
  return isWebUrl(url)
}

export function openExternalIfSafe(url: string): boolean {
  try {
    const parsed = new URL(url)
    if (!['mailto:', 'tel:', 'sms:'].includes(parsed.protocol)) return false
    void shell.openExternal(url)
    return true
  } catch {
    return false
  }
}

function safeHost(url: string): string {
  try {
    const host = new URL(url).hostname
    return host || 'This site'
  } catch {
    return 'This site'
  }
}

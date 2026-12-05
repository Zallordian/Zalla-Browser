import { contextBridge, ipcRenderer } from 'electron'
import { injectBrowserAction } from 'electron-chrome-extensions/browser-action'
import type { AppInfo, BrowserSnapshot, Command, UiMessage } from '@shared/types'

try {
  const emitter = process as NodeJS.Process & { addListener?: unknown }
  if (typeof emitter.addListener !== 'function') {
    const map = new Map<string, Set<(...args: unknown[]) => void>>()
    const add = (name: string | symbol, listener: (...args: unknown[]) => void) => {
      const key = String(name)
      const set = map.get(key) ?? new Set()
      set.add(listener)
      map.set(key, set)
      return process
    }
    const remove = (name: string | symbol, listener: (...args: unknown[]) => void) => {
      map.get(String(name))?.delete(listener)
      return process
    }
    Object.assign(process, {
      addListener: add,
      removeListener: remove,
      on: add,
      off: remove,
      emit: (name: string | symbol, ...args: unknown[]) => {
        map.get(String(name))?.forEach((listener) => listener(...args))
        return true
      }
    })
  }
  injectBrowserAction()
} catch (error) {
  console.error('Extension buttons could not be installed', error)
}

contextBridge.exposeInMainWorld('zalla', {
  getInfo: (): Promise<AppInfo> => ipcRenderer.invoke('zalla:info'),
  getState: (): Promise<BrowserSnapshot | null> => ipcRenderer.invoke('zalla:get-state'),
  command: (command: Command): Promise<unknown> => ipcRenderer.invoke('zalla:command', command),
  onState: (callback: (state: BrowserSnapshot) => void) => {
    const listener = (_event: unknown, state: BrowserSnapshot) => callback(state)
    ipcRenderer.on('zalla:state', listener)
    return () => ipcRenderer.removeListener('zalla:state', listener)
  },
  onUi: (callback: (message: UiMessage) => void) => {
    const listener = (_event: unknown, message: UiMessage) => callback(message)
    ipcRenderer.on('zalla:ui', listener)
    return () => ipcRenderer.removeListener('zalla:ui', listener)
  }
})

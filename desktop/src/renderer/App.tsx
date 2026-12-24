import { useEffect, useMemo, useRef, useState } from 'react'
import type { AppInfo, BrowserSnapshot, UiPanel } from '@shared/types'
import { themeById } from '@shared/themes'
import { TabStrip } from './components/TabStrip'
import { Toolbar } from './components/Toolbar'
import { BookmarksPanel, HistoryPanel } from './components/Library'
import { Onboarding } from './components/Onboarding'
import { SettingsPanel } from './components/Settings'
import { BookmarkBar, DownloadShelf, ErrorPage, FindBar, NewTabPage, Shortcuts } from './components/Stage'

export function App() {
  const [info, setInfo] = useState<AppInfo | null>(null)
  const [state, setState] = useState<BrowserSnapshot | null>(null)
  const [panel, setPanel] = useState<UiPanel | null>(null)
  const [findOpen, setFindOpen] = useState(false)
  const [findText, setFindText] = useState('')
  const [findHit, setFindHit] = useState({ active: 0, total: 0 })
  const [shelf, setShelf] = useState(false)
  const [status, setStatus] = useState('')
  const [dark, setDark] = useState(window.matchMedia('(prefers-color-scheme: dark)').matches)
  const chrome = useRef<HTMLDivElement>(null)
  const shelfNode = useRef<HTMLDivElement>(null)
  const activeId = useRef('')
  activeId.current = state?.activeTabId ?? ''

  useEffect(() => {
    void window.zalla.getInfo().then(setInfo)
    void window.zalla.getState().then((value) => value && setState(value))
    const offState = window.zalla.onState(setState)
    const offUi = window.zalla.onUi((message) => {
      if (message.type === 'find') setFindOpen(true)
      if (message.type === 'close-find') {
        setFindOpen(false)
        if (activeId.current) void window.zalla.command({ type: 'tab:find-stop', id: activeId.current })
      }
      if (message.type === 'open') setPanel(message.panel)
      if (message.type === 'downloads') setShelf(true)
      if (message.type === 'status') setStatus(message.text)
      if (message.type === 'find-result') setFindHit({ active: message.active, total: message.total })
    })
    const open = (event: Event) => setPanel((event as CustomEvent<UiPanel>).detail)
    const downloads = () => setShelf(true)
    const find = () => setFindOpen(true)
    window.addEventListener('zalla-open', open)
    window.addEventListener('zalla-downloads', downloads)
    window.addEventListener('zalla-find', find)
    return () => {
      offState()
      offUi()
      window.removeEventListener('zalla-open', open)
      window.removeEventListener('zalla-downloads', downloads)
      window.removeEventListener('zalla-find', find)
    }
  }, [])

  useEffect(() => {
    const media = window.matchMedia('(prefers-color-scheme: dark)')
    const apply = () => setDark(media.matches)
    media.addEventListener('change', apply)
    return () => media.removeEventListener('change', apply)
  }, [])

  const tab = state?.tabs.find((item) => item.id === state.activeTabId) ?? state?.tabs[0]
  const theme = themeById(state?.themeId ?? 'zallaRed')
  const isDark = state?.appearance === 'dark' || (state?.appearance !== 'light' && dark)
  const showOnboarding = Boolean(state && !state.onboardingComplete)
  const hidePage = !tab || tab.kind !== 'page' || Boolean(panel) || showOnboarding

  useEffect(() => {
    if (state && state.downloads.some((item) => item.state === 'progressing')) setShelf(true)
  }, [state])

  useEffect(() => {
    const send = () => {
      const top = chrome.current?.offsetHeight ?? 0
      const bottom = (shelf && state?.downloads.length ? shelfNode.current?.offsetHeight : 0) ?? 0
      const statusHeight = status ? 28 : 0
      void window.zalla.command({ type: 'layout', top, bottom: bottom + statusHeight, hidePage })
    }
    send()
    const observer = new ResizeObserver(send)
    if (chrome.current) observer.observe(chrome.current)
    if (shelfNode.current) observer.observe(shelfNode.current)
    window.addEventListener('resize', send)
    return () => {
      observer.disconnect()
      window.removeEventListener('resize', send)
    }
  }, [hidePage, shelf, status, state?.showBookmarkBar, state?.downloads.length, findOpen, panel, showOnboarding, tab?.kind])

  const style = useMemo(
    () =>
      ({
        '--accent': theme.primary,
        '--accent-bright': theme.bright,
        '--accent-deep': theme.deep,
        '--accent-end': theme.gradientEnd,
        '--highlight': theme.highlight
      }) as React.CSSProperties,
    [theme]
  )

  if (!state || !tab || !info) {
    return (
      <div className="boot">
        <strong>Zalla</strong>
      </div>
    )
  }

  const openUrl = (url: string, newTab = false) => {
    setPanel(null)
    void window.zalla.command({ type: 'tab:navigate', id: tab.id, input: url, newTab })
  }

  return (
    <div className={isDark ? 'app dark' : 'app light'} style={style} data-overlay={info.overlay ? 'yes' : 'no'}>
      <div className="chrome" ref={chrome}>
        <header className="titlebar">
          <TabStrip
            tabs={state.tabs}
            activeId={tab.id}
            onActivate={(id) => void window.zalla.command({ type: 'tab:activate', id })}
            onClose={(id) => void window.zalla.command({ type: 'tab:close', id })}
            onReorder={(ids) => void window.zalla.command({ type: 'tab:reorder', ids })}
            onNew={() => void window.zalla.command({ type: 'tab:new' })}
          />
          {!info.overlay && (
            <div className="window-controls">
              <button type="button" aria-label="Minimize" onClick={() => void window.zalla.command({ type: 'window:minimize' })}>_</button>
              <button type="button" aria-label="Maximize" onClick={() => void window.zalla.command({ type: 'window:maximize' })}>□</button>
              <button type="button" aria-label="Close" onClick={() => void window.zalla.command({ type: 'window:close' })}>×</button>
            </div>
          )}
        </header>
        {state.isPrivate && <div className="private-banner">Private window. Pages here are not saved, and extensions stay off.</div>}
        <Toolbar state={state} tab={tab} onCommand={(command) => void window.zalla.command(command)} />
        {tab.loading && tab.progress > 0 && <div className="progress" style={{ width: `${Math.round(tab.progress * 100)}%` }} />}
        {state.showBookmarkBar && <BookmarkBar items={state.bookmarkBar} onOpen={openUrl} />}
        {findOpen && (
          <FindBar
            text={findText}
            setText={(value) => {
              setFindText(value)
              void window.zalla.command({ type: 'tab:find', id: tab.id, text: value, forward: true, again: false })
            }}
            active={findHit.active}
            total={findHit.total}
            onNext={() => void window.zalla.command({ type: 'tab:find', id: tab.id, text: findText, forward: true, again: true })}
            onPrevious={() => void window.zalla.command({ type: 'tab:find', id: tab.id, text: findText, forward: false, again: true })}
            onClose={() => {
              setFindOpen(false)
              void window.zalla.command({ type: 'tab:find-stop', id: tab.id })
            }}
          />
        )}
      </div>
      <main className="stage">
        {showOnboarding && <Onboarding onDone={() => setState({ ...state, onboardingComplete: true })} />}
        {!showOnboarding && panel === 'settings' && <SettingsPanel version={state.version} onClose={() => setPanel(null)} />}
        {!showOnboarding && panel === 'history' && <HistoryPanel onClose={() => setPanel(null)} onOpen={(url) => openUrl(url)} />}
        {!showOnboarding && panel === 'bookmarks' && <BookmarksPanel onClose={() => setPanel(null)} onOpen={(url) => openUrl(url)} />}
        {!showOnboarding && panel === 'shortcuts' && (
          <div>
            <header className="panel-head"><button type="button" onClick={() => setPanel(null)}>Done</button></header>
            <Shortcuts />
          </div>
        )}
        {!showOnboarding && panel === 'tabs' && (
          <section className="panel">
            <header className="panel-head">
              <h1>Tabs</h1>
              <button type="button" onClick={() => setPanel(null)}>Done</button>
            </header>
            <div className="tab-grid">
              {state.tabs.map((item) => (
                <button key={item.id} type="button" className={item.id === tab.id ? 'tab-card active' : 'tab-card'} onClick={() => { void window.zalla.command({ type: 'tab:activate', id: item.id }); setPanel(null) }}>
                  <strong>{item.title || 'New tab'}</strong>
                  <small>{item.displayUrl || 'New tab'}</small>
                </button>
              ))}
            </div>
          </section>
        )}
        {!showOnboarding && !panel && tab.kind === 'newtab' && (
          <NewTabPage
            engineName={state.searchEngineName}
            saying={state.saying}
            showSaying={state.showSaying}
            showShortcuts={state.showShortcuts}
            background={state.newTabBackground}
            imageUrl={state.newTabImageUrl}
            shortcuts={state.shortcuts}
            onSearch={(value) => openUrl(value)}
            onAdd={(title, url) => void window.zalla.command({ type: 'shortcuts:add', title, url })}
            onRemove={(id) => void window.zalla.command({ type: 'shortcuts:remove', id })}
            onUpdate={(patch) => void window.zalla.command({ type: 'settings:update', patch })}
            onPickImage={() => void window.zalla.command({ type: 'newtab:image' })}
          />
        )}
        {!showOnboarding && !panel && tab.kind === 'error' && tab.error && (
          <ErrorPage
            error={tab.error}
            onBack={() => void window.zalla.command({ type: 'tab:back', id: tab.id })}
            onReload={() => void window.zalla.command({ type: 'tab:reload', id: tab.id })}
            onContinue={() => void window.zalla.command({ type: 'tab:continue-http', id: tab.id })}
          />
        )}
      </main>
      {shelf && state.downloads.length > 0 && (
        <div ref={shelfNode}>
          <DownloadShelf
            items={state.downloads}
            onCommand={(id, action) => {
              if (action === 'open') void window.zalla.command({ type: 'downloads:open', id })
              if (action === 'show') void window.zalla.command({ type: 'downloads:show', id })
              if (action === 'cancel') void window.zalla.command({ type: 'downloads:cancel', id })
            }}
            onClear={() => void window.zalla.command({ type: 'downloads:clear' })}
          />
        </div>
      )}
      {status && <div className="status">{status}</div>}
    </div>
  )
}

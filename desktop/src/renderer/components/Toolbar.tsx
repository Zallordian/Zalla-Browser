import { useEffect, useRef, useState } from 'react'
import type { BrowserSnapshot, TabSnapshot } from '@shared/types'
import type { Suggestion } from '@shared/suggestions'
import type { SearchEngineId } from '@shared/search'
import { WEB_PARTITION } from '@shared/constants'
import { zoomPercent } from '@shared/zoom'

interface ToolbarProps {
  state: BrowserSnapshot
  tab: TabSnapshot
  onCommand: (command: Parameters<Window['zalla']['command']>[0]) => void
}

export function Toolbar({ state, tab, onCommand }: ToolbarProps) {
  const [draft, setDraft] = useState(tab.displayUrl)
  const [editing, setEditing] = useState(false)
  const [suggestions, setSuggestions] = useState<Suggestion[]>([])
  const [selected, setSelected] = useState(0)
  const [menu, setMenu] = useState<'none' | 'app' | 'shield' | 'engine'>('none')
  const input = useRef<HTMLInputElement>(null)
  const actions = useRef<HTMLDivElement>(null)

  useEffect(() => {
    if (!editing) setDraft(tab.displayUrl)
  }, [tab.displayUrl, tab.id, editing])

  useEffect(() => {
    const node = actions.current
    if (!node) return
    node.replaceChildren()
    if (state.isPrivate) return
    const list = document.createElement('browser-action-list')
    list.setAttribute('partition', WEB_PARTITION)
    list.setAttribute('alignment', 'bottom right')
    if (tab.webContentsId > 0) list.setAttribute('tab', String(tab.webContentsId))
    node.appendChild(list)
  }, [state.isPrivate, tab.webContentsId])

  useEffect(() => {
    const off = window.zalla.onUi((message) => {
      if (message.type === 'focus-address') {
        setEditing(true)
        requestAnimationFrame(() => {
          input.current?.focus()
          input.current?.select()
        })
      }
    })
    return off
  }, [])

  const go = (value: string, newTab = false) => {
    setSuggestions([])
    setEditing(false)
    onCommand({ type: 'tab:navigate', id: tab.id, input: value, newTab })
  }

  const updateDraft = (value: string) => {
    setDraft(value)
    setSelected(0)
    if (!value.trim()) {
      setSuggestions([])
      return
    }
    void window.zalla.command({ type: 'suggest', query: value }).then((result) => {
      setSuggestions(Array.isArray(result) ? (result as Suggestion[]) : [])
    })
  }

  return (
    <div className="toolbar">
      <div className="nav">
        <IconButton label="Back" disabled={!tab.canGoBack} onClick={() => onCommand({ type: 'tab:back', id: tab.id })}>
          <path d="M10 4L5 8l5 4" />
        </IconButton>
        <IconButton label="Forward" disabled={!tab.canGoForward} onClick={() => onCommand({ type: 'tab:forward', id: tab.id })}>
          <path d="M6 4l5 4-5 4" />
        </IconButton>
        <IconButton
          label={tab.loading ? 'Stop' : 'Reload'}
          onClick={() => onCommand(tab.loading ? { type: 'tab:stop', id: tab.id } : { type: 'tab:reload', id: tab.id })}
        >
          {tab.loading ? <path d="M5 5l6 6M11 5L5 11" /> : <path d="M12.5 8a4.5 4.5 0 1 1-1.2-3M12.5 2.5V5H10" />}
        </IconButton>
        <IconButton label="Tabs" onClick={() => window.dispatchEvent(new CustomEvent('zalla-open', { detail: 'tabs' }))}>
          <path d="M3 4.5h10v7H3zM5 3.2h8" />
        </IconButton>
        <IconButton label="Home" onClick={() => onCommand({ type: 'tab:home', id: tab.id })}>
          <path d="M3.5 7.5L8 3.5l4.5 4V13H10V9.5H6V13H3.5z" />
        </IconButton>
      </div>
      <form
        className={editing ? 'address editing' : 'address'}
        onSubmit={(event) => {
          event.preventDefault()
          const pick = suggestions[selected]
          if (pick && editing) go(pick.kind === 'search' ? draft : pick.url)
          else go(draft)
        }}
      >
        <span className={tab.kind === 'page' && tab.displayUrl.startsWith('https://') ? 'lock secure' : 'lock'} title={tab.displayUrl.startsWith('https://') ? 'Connection is encrypted' : 'No encryption info'}>
          <svg viewBox="0 0 16 16" aria-hidden="true">
            <rect x="3.5" y="7" width="9" height="6.5" rx="1.2" />
            <path d="M5.5 7V5.2a2.5 2.5 0 0 1 5 0V7" />
          </svg>
        </span>
        <input
          ref={input}
          aria-label="Address and search"
          spellCheck={false}
          placeholder={`Search with ${state.searchEngineName} or type an address`}
          value={editing ? draft : pretty(tab.displayUrl)}
          onFocus={(event) => {
            setEditing(true)
            setDraft(tab.displayUrl)
            event.target.select()
          }}
          onBlur={() => {
            window.setTimeout(() => {
              setEditing(false)
              setSuggestions([])
            }, 150)
          }}
          onChange={(event) => updateDraft(event.target.value)}
          onKeyDown={(event) => {
            if (event.key === 'ArrowDown') {
              event.preventDefault()
              setSelected((index) => Math.min(suggestions.length - 1, index + 1))
            } else if (event.key === 'ArrowUp') {
              event.preventDefault()
              setSelected((index) => Math.max(0, index - 1))
            } else if (event.key === 'Escape') {
              setSuggestions([])
              setEditing(false)
              input.current?.blur()
            } else if (event.key === 'Enter' && event.altKey) {
              event.preventDefault()
              go(draft, true)
            }
          }}
        />
        <button type="button" className="engine" onClick={() => setMenu(menu === 'engine' ? 'none' : 'engine')}>
          {state.searchEngineName.replace(' (Paid)', '')}
        </button>
        {suggestions.length > 0 && editing && (
          <ul className="suggestions" role="listbox">
            {suggestions.map((item, index) => (
              <li key={item.id}>
                <button
                  type="button"
                  className={index === selected ? 'suggestion selected' : 'suggestion'}
                  onMouseDown={(event) => event.preventDefault()}
                  onClick={() => go(item.kind === 'search' ? draft : item.url)}
                >
                  <strong>{item.title}</strong>
                  <span>{item.subtitle}</span>
                </button>
              </li>
            ))}
          </ul>
        )}
        {menu === 'engine' && (
          <EngineMenu
            onClose={() => setMenu('none')}
            onPick={(id) => {
              setMenu('none')
              onCommand({ type: 'settings:update', patch: { searchEngine: id } })
            }}
          />
        )}
      </form>
      <div className="tools">
        <IconButton
          label={tab.bookmarked ? 'Remove bookmark' : 'Bookmark this page'}
          pressed={tab.bookmarked}
          onClick={() => onCommand({ type: 'tab:bookmark', id: tab.id })}
        >
          <path d="M8 2.8l1.5 3.2 3.5.4-2.6 2.4.7 3.4L8 10.6 4.9 12.2l.7-3.4L3 6.4l3.5-.4z" />
        </IconButton>
        <div className="shield-wrap">
          <IconButton label="Privacy" onClick={() => setMenu(menu === 'shield' ? 'none' : 'shield')}>
            <path d="M8 2.2l4.5 1.6v4.1c0 2.6-1.8 4.6-4.5 5.9C5.3 12.5 3.5 10.5 3.5 7.9V3.8z" />
          </IconButton>
          {menu === 'shield' && (
            <div className="popover shield-pop">
              <strong>{state.blocker === 'on' ? 'Ads and trackers are blocked' : state.blocker === 'loading' ? 'Updating block lists' : state.blocker === 'failed' ? 'Block lists did not load' : 'Blocking is off'}</strong>
              <p>{tab.blockedCount > 0 ? `${tab.blockedCount} requests blocked on this tab.` : 'Nothing has been blocked on this tab yet.'}</p>
              <button type="button" onClick={() => onCommand({ type: 'settings:update', patch: { blockAdsAndTrackers: state.blocker === 'off' } })}>
                {state.blocker === 'off' ? 'Turn blocking on' : 'Turn blocking off'}
              </button>
            </div>
          )}
        </div>
        <div ref={actions} className="extension-actions" />
        <div className="menu-wrap">
          <IconButton label="Menu" onClick={() => setMenu(menu === 'app' ? 'none' : 'app')}>
            <path d="M4 5h8M4 8h8M4 11h8" />
          </IconButton>
          {menu === 'app' && <AppMenu state={state} tab={tab} onCommand={onCommand} onClose={() => setMenu('none')} />}
        </div>
      </div>
    </div>
  )
}

function EngineMenu({ onPick, onClose }: { onPick: (id: SearchEngineId) => void; onClose: () => void }) {
  const engines: SearchEngineId[] = ['brave', 'duckduckgo', 'startpage', 'kagi', 'ecosia', 'google', 'bing']
  const names: Record<string, string> = {
    brave: 'Brave Search',
    duckduckgo: 'DuckDuckGo',
    startpage: 'Startpage',
    kagi: 'Kagi (Paid)',
    ecosia: 'Ecosia',
    google: 'Google',
    bing: 'Bing'
  }
  return (
    <div className="popover engine-pop">
      {engines.map((id) => (
        <button key={id} type="button" onClick={() => { onPick(id); onClose() }}>
          {names[id]}
        </button>
      ))}
    </div>
  )
}

function AppMenu({
  state,
  tab,
  onCommand,
  onClose
}: {
  state: BrowserSnapshot
  tab: TabSnapshot
  onCommand: ToolbarProps['onCommand']
  onClose: () => void
}) {
  const run = (command: Parameters<ToolbarProps['onCommand']>[0]) => {
    onClose()
    onCommand(command)
  }
  return (
    <div className="popover app-menu" role="menu">
      <button type="button" onClick={() => run({ type: 'tab:new' })}>New tab</button>
      <button type="button" onClick={() => window.dispatchEvent(new CustomEvent('zalla-open', { detail: 'tabs' }))}>Tabs</button>
      <button type="button" onClick={() => run({ type: 'window:new', private: false })}>New window</button>
      <button type="button" onClick={() => run({ type: 'window:new', private: true })}>New private window</button>
      <hr />
      <button type="button" onClick={() => run({ type: 'tab:bookmark', id: tab.id })}>Bookmark this page</button>
      <button type="button" onClick={() => window.dispatchEvent(new CustomEvent('zalla-open', { detail: 'bookmarks' }))}>Manage bookmarks</button>
      <button type="button" onClick={() => run({ type: 'settings:update', patch: { showBookmarkBar: !state.showBookmarkBar } })}>
        {state.showBookmarkBar ? 'Hide bookmark bar' : 'Show bookmark bar'}
      </button>
      <hr />
      <button type="button" onClick={() => window.dispatchEvent(new CustomEvent('zalla-open', { detail: 'history' }))}>History</button>
      <button type="button" onClick={() => window.dispatchEvent(new CustomEvent('zalla-downloads'))}>Downloads</button>
      <button type="button" onClick={() => window.dispatchEvent(new CustomEvent('zalla-find'))}>Find in page</button>
      <hr />
      <div className="zoom-row">
        <button type="button" aria-label="Zoom out" onClick={() => onCommand({ type: 'tab:zoom', id: tab.id, direction: 'out' })}>-</button>
        <button type="button" onClick={() => onCommand({ type: 'tab:zoom', id: tab.id, direction: 'reset' })}>{zoomPercent(tab.zoom)}</button>
        <button type="button" aria-label="Zoom in" onClick={() => onCommand({ type: 'tab:zoom', id: tab.id, direction: 'in' })}>+</button>
      </div>
      <hr />
      <button type="button" onClick={() => window.dispatchEvent(new CustomEvent('zalla-open', { detail: 'settings' }))}>Settings</button>
      <button type="button" onClick={() => window.dispatchEvent(new CustomEvent('zalla-open', { detail: 'shortcuts' }))}>Keyboard shortcuts</button>
      <button type="button" onClick={() => run({ type: 'window:print' })}>Print</button>
      <button type="button" onClick={() => run({ type: 'app:quit' })}>Quit Zalla</button>
    </div>
  )
}

function IconButton({
  label,
  disabled,
  pressed,
  onClick,
  children
}: {
  label: string
  disabled?: boolean
  pressed?: boolean
  onClick: () => void
  children: React.ReactNode
}) {
  return (
    <button type="button" className="icon-button" aria-label={label} title={label} disabled={disabled} aria-pressed={pressed} onClick={onClick}>
      <svg viewBox="0 0 16 16" aria-hidden="true">
        {children}
      </svg>
    </button>
  )
}

function pretty(url: string): string {
  if (!url) return ''
  try {
    const parsed = new URL(url)
    if (parsed.protocol !== 'http:' && parsed.protocol !== 'https:') return url
    return `${parsed.host}${parsed.pathname === '/' ? '' : parsed.pathname}${parsed.search}`
  } catch {
    return url
  }
}

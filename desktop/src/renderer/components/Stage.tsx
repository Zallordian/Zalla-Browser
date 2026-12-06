import { useState } from 'react'
import type { BookmarkBarItem, DownloadSnapshot, PageError } from '@shared/types'
import type { Settings } from '@shared/settings'
import mark from '../assets/mark.png'

export function NewTabPage({
  engineName,
  saying,
  showSaying,
  showShortcuts,
  background,
  imageUrl,
  shortcuts,
  onSearch,
  onAdd,
  onRemove,
  onUpdate,
  onPickImage
}: {
  engineName: string
  saying: string
  showSaying: boolean
  showShortcuts: boolean
  background: string
  imageUrl: string | null
  shortcuts: { id: string; title: string; url: string }[]
  onSearch: (value: string) => void
  onAdd: (title: string, url: string) => void
  onRemove: (id: string) => void
  onUpdate: (patch: Partial<Settings>) => void
  onPickImage: () => void
}) {
  const [value, setValue] = useState('')
  const [title, setTitle] = useState('')
  const [url, setUrl] = useState('')
  const [adding, setAdding] = useState(false)
  const [customizing, setCustomizing] = useState(false)
  const style = background === 'image' && imageUrl ? { backgroundImage: `linear-gradient(rgba(12,8,10,.45), rgba(12,8,10,.55)), url(${imageUrl})` } : undefined
  return (
    <div className="newtab" data-bg={background} style={style}>
      <div className="newtab-cluster">
        <img src={mark} alt="" className="mark" />
        {showSaying && <p className="saying">{saying}</p>}
        <form
          onSubmit={(event) => {
            event.preventDefault()
            if (value.trim()) onSearch(value)
          }}
        >
          <input
            autoFocus
            aria-label="Search or enter an address"
            placeholder={`Search with ${engineName} or type an address`}
            value={value}
            onChange={(event) => setValue(event.target.value)}
          />
          <button type="submit" className="primary">Go</button>
        </form>
        {showShortcuts && (
          <div className="shortcut-grid">
            {shortcuts.map((shortcut) => (
              <div key={shortcut.id} className="shortcut">
                <button type="button" onClick={() => onSearch(shortcut.url)}>
                  <strong>{shortcut.title.slice(0, 1).toUpperCase()}</strong>
                  <span>{shortcut.title}</span>
                </button>
                <button type="button" className="quiet" aria-label={`Remove ${shortcut.title}`} onClick={() => onRemove(shortcut.id)}>Remove</button>
              </div>
            ))}
            <button type="button" className="shortcut add" onClick={() => setAdding((open) => !open)}>
              <strong>+</strong>
              <span>{shortcuts.length ? 'Add' : 'Add a shortcut'}</span>
            </button>
          </div>
        )}
        {adding && showShortcuts && (
          <form
            className="add-bookmark"
            onSubmit={(event) => {
              event.preventDefault()
              if (!url.trim()) return
              onAdd(title.trim() || url.trim(), url.trim())
              setTitle('')
              setUrl('')
              setAdding(false)
            }}
          >
            <input placeholder="Name" value={title} onChange={(event) => setTitle(event.target.value)} />
            <input placeholder="example.com" value={url} onChange={(event) => setUrl(event.target.value)} />
            <button type="submit" className="primary">Save shortcut</button>
          </form>
        )}
      </div>
      <button type="button" className="pencil" aria-label="Customize this page" onClick={() => setCustomizing((open) => !open)}>
        <svg viewBox="0 0 24 24" aria-hidden="true">
          <path d="M4 16.5V20h3.5L18.8 8.7l-3.5-3.5L4 16.5z" />
          <path d="M13.8 6.7l3.5 3.5" />
        </svg>
      </button>
      {customizing && (
        <div className="customize">
          <label className="check"><input type="checkbox" checked={showSaying} onChange={(event) => onUpdate({ showSaying: event.target.checked })} /> Show the saying</label>
          <label className="check"><input type="checkbox" checked={showShortcuts} onChange={(event) => onUpdate({ showShortcuts: event.target.checked })} /> Show shortcuts</label>
          <p>Background</p>
          <div className="choice-row">
            {([
              ['accent', 'Accent'],
              ['dusk', 'Dusk'],
              ['ember', 'Ember'],
              ['ocean', 'Ocean'],
              ['forest', 'Forest'],
              ['paper', 'Paper']
            ] as const).map(([id, label]) => (
              <button key={id} type="button" className={background === id ? 'choice active' : 'choice'} onClick={() => onUpdate({ newTabBackground: id })}>{label}</button>
            ))}
            <button type="button" className={background === 'image' ? 'choice active' : 'choice'} onClick={onPickImage}>Your picture</button>
          </div>
        </div>
      )}
    </div>
  )
}

export function ErrorPage({ error, onBack, onReload, onContinue }: { error: PageError; onBack: () => void; onReload: () => void; onContinue: () => void }) {
  return (
    <div className="error-page">
      <h1>{error.title}</h1>
      <p>{error.message}</p>
      <div className="row">
        <button type="button" className="primary" onClick={onBack}>Take me back</button>
        <button type="button" onClick={onReload}>Try again</button>
        {error.httpsFallback && <button type="button" onClick={onContinue}>Continue anyway</button>}
      </div>
    </div>
  )
}

export function FindBar({
  text,
  setText,
  active,
  total,
  onNext,
  onPrevious,
  onClose
}: {
  text: string
  setText: (value: string) => void
  active: number
  total: number
  onNext: () => void
  onPrevious: () => void
  onClose: () => void
}) {
  return (
    <form
      className="findbar"
      onSubmit={(event) => {
        event.preventDefault()
        onNext()
      }}
    >
      <input autoFocus aria-label="Find in page" value={text} onChange={(event) => setText(event.target.value)} />
      <span>{total ? `${active} of ${total}` : 'No matches'}</span>
      <button type="button" onClick={onPrevious} aria-label="Previous match">Previous</button>
      <button type="submit" aria-label="Next match">Next</button>
      <button type="button" onClick={onClose} aria-label="Close find">Close</button>
    </form>
  )
}

export function DownloadShelf({
  items,
  onCommand,
  onClear
}: {
  items: DownloadSnapshot[]
  onCommand: (id: string, action: 'open' | 'show' | 'cancel') => void
  onClear: () => void
}) {
  return (
    <div className="shelf">
      {items.slice(0, 4).map((item) => (
        <div key={item.id} className="download">
          <div>
            <strong>{item.filename}</strong>
            <small>
              {item.state === 'progressing'
                ? `${formatBytes(item.received)} of ${item.total > 0 ? formatBytes(item.total) : 'unknown size'}`
                : item.state === 'completed'
                  ? 'Finished'
                  : item.state === 'cancelled'
                    ? 'Cancelled'
                    : 'Interrupted'}
            </small>
            {item.state === 'progressing' && item.total > 0 && (
              <i style={{ width: `${Math.min(100, (item.received / item.total) * 100)}%` }} />
            )}
          </div>
          {item.state === 'completed' && <button type="button" onClick={() => onCommand(item.id, 'open')}>Open</button>}
          {item.state === 'completed' && <button type="button" onClick={() => onCommand(item.id, 'show')}>Show in folder</button>}
          {item.state === 'progressing' && <button type="button" onClick={() => onCommand(item.id, 'cancel')}>Cancel</button>}
        </div>
      ))}
      <button type="button" className="quiet" onClick={onClear}>Clear finished</button>
    </div>
  )
}

export function Shortcuts() {
  const rows = [
    ['New tab', 'Ctrl+T'],
    ['Close tab', 'Ctrl+W'],
    ['Reopen closed tab', 'Ctrl+Shift+T'],
    ['New window', 'Ctrl+N'],
    ['New private window', 'Ctrl+Shift+N'],
    ['Focus address bar', 'Ctrl+L or Alt+D'],
    ['Next tab', 'Ctrl+Tab'],
    ['Previous tab', 'Ctrl+Shift+Tab'],
    ['Jump to a tab', 'Ctrl+1 through Ctrl+8, Ctrl+9 for the last'],
    ['Reload', 'Ctrl+R or F5'],
    ['Reload without cache', 'Ctrl+Shift+R'],
    ['Find in page', 'Ctrl+F'],
    ['Bookmark this page', 'Ctrl+D'],
    ['History', 'Ctrl+H'],
    ['Bookmarks manager', 'Ctrl+Shift+O'],
    ['Bookmark bar', 'Ctrl+Shift+B'],
    ['Downloads', 'Ctrl+J'],
    ['Zoom', 'Ctrl+Plus, Ctrl+Minus, Ctrl+0'],
    ['Back and forward', 'Alt+Left, Alt+Right'],
    ['Full screen', 'F11'],
    ['Print', 'Ctrl+P'],
    ['Settings', 'Ctrl+Comma']
  ]
  return (
    <section className="panel">
      <h1>Keyboard shortcuts</h1>
      <ul className="shortcut-list">
        {rows.map(([label, keys]) => (
          <li key={label}><span>{label}</span><kbd>{keys}</kbd></li>
        ))}
      </ul>
    </section>
  )
}

export function BookmarkBar({
  items,
  onOpen
}: {
  items: BookmarkBarItem[]
  onOpen: (url: string, newTab: boolean) => void
}) {
  return (
    <div className="bookmarks">
      {items.map((item) =>
        item.folder ? (
          <details key={item.id} className="bookmark-folder">
            <summary>{item.title}</summary>
            <div>
              {(item.children ?? []).map((child) => (
                <button key={child.id} type="button" onClick={(event) => onOpen(child.url, event.ctrlKey || event.metaKey)}>
                  {child.title}
                </button>
              ))}
              {(item.children ?? []).length === 0 && <span className="muted">Empty</span>}
            </div>
          </details>
        ) : (
          <button key={item.id} type="button" onClick={(event) => item.url && onOpen(item.url, event.ctrlKey || event.metaKey)} onAuxClick={(event) => item.url && event.button === 1 && onOpen(item.url, true)}>
            {item.title}
          </button>
        )
      )}
      {items.length === 0 && <span className="muted">Bookmarks you add will sit here.</span>}
    </div>
  )
}

function formatBytes(bytes: number): string {
  if (bytes < 1024) return `${bytes} B`
  if (bytes < 1024 * 1024) return `${(bytes / 1024).toFixed(0)} KB`
  return `${(bytes / (1024 * 1024)).toFixed(1)} MB`
}

import { useState } from 'react'
import type { BookmarkBarItem, DownloadSnapshot, PageError } from '@shared/types'
import mark from '../assets/mark.png'

export function NewTabPage({ engineName, onSearch }: { engineName: string; onSearch: (value: string) => void }) {
  const [value, setValue] = useState('')
  return (
    <div className="newtab">
      <img src={mark} alt="" className="mark" />
      <h1>Zalla</h1>
      <p className="tag">Built around you.</p>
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

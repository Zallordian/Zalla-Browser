import { useEffect, useState } from 'react'
import type { BookmarkLibrary, BookmarkNode } from '@shared/bookmarks'
import type { HistoryEntry } from '@shared/history'

export function HistoryPanel({ onClose, onOpen }: { onClose: () => void; onOpen: (url: string) => void }) {
  const [query, setQuery] = useState('')
  const [entries, setEntries] = useState<HistoryEntry[]>([])

  const load = (text: string) => {
    void window.zalla.command({ type: 'history:search', query: text }).then((value) => setEntries((value as HistoryEntry[]) ?? []))
  }
  useEffect(() => load(''), [])

  return (
    <section className="panel">
      <header className="panel-head">
        <h1>History</h1>
        <button type="button" onClick={onClose}>Done</button>
      </header>
      <input
        className="search-line"
        placeholder="Search history"
        value={query}
        onChange={(event) => {
          setQuery(event.target.value)
          load(event.target.value)
        }}
      />
      {entries.length === 0 && <p className="muted empty">No pages here yet. Private windows are not saved.</p>}
      <ul className="library-list">
        {entries.map((entry) => (
          <li key={entry.id}>
            <button type="button" className="linkish" onClick={() => onOpen(entry.url)}>
              <strong>{entry.title}</strong>
              <small>{entry.url}</small>
            </button>
            <button type="button" onClick={() => void window.zalla.command({ type: 'history:remove', id: entry.id }).then(() => load(query))}>Remove</button>
          </li>
        ))}
      </ul>
    </section>
  )
}

export function BookmarksPanel({ onClose, onOpen }: { onClose: () => void; onOpen: (url: string) => void }) {
  const [library, setLibrary] = useState<BookmarkLibrary | null>(null)
  const [folder, setFolder] = useState('bar')
  const [title, setTitle] = useState('')
  const [url, setUrl] = useState('')
  const [folderName, setFolderName] = useState('')
  const [renameId, setRenameId] = useState<string | null>(null)
  const [renameValue, setRenameValue] = useState('')

  const load = () => {
    void window.zalla.command({ type: 'bookmarks:get' }).then((value) => setLibrary(value as BookmarkLibrary))
  }
  useEffect(load, [])
  if (!library) return <section className="panel">Loading bookmarks</section>

  const current = folder === 'other' ? library.other : findFolder(library, folder) ?? library.bar
  const children = current.children ?? []

  return (
    <section className="panel">
      <header className="panel-head">
        <h1>Bookmarks</h1>
        <button type="button" onClick={onClose}>Done</button>
      </header>
      <div className="bookmark-layout">
        <div className="folder-list">
          <FolderButton node={library.bar} active={folder === library.bar.id} onPick={setFolder} />
          <FolderButton node={library.other} active={folder === library.other.id} onPick={setFolder} />
          {(library.bar.children ?? []).filter((node) => !node.url).map((node) => (
            <FolderButton key={node.id} node={node} active={folder === node.id} onPick={setFolder} nested />
          ))}
        </div>
        <div>
          <h2>{current.title}</h2>
          {children.length === 0 && <p className="muted">Nothing in this folder yet.</p>}
          <ul className="library-list">
            {children.map((node) => (
              <li key={node.id}>
                {node.url ? (
                  <button type="button" className="linkish" onClick={() => onOpen(node.url!)}>
                    <strong>{node.title}</strong>
                    <small>{node.url}</small>
                  </button>
                ) : (
                  <button type="button" className="linkish" onClick={() => setFolder(node.id)}>
                    <strong>{node.title}</strong>
                    <small>Folder</small>
                  </button>
                )}
                <span className="row">
                  <button type="button" onClick={() => move(node.id, 'up').then(setLibrary)}>Up</button>
                  <button type="button" onClick={() => move(node.id, 'down').then(setLibrary)}>Down</button>
                  <button type="button" onClick={() => { setRenameId(node.id); setRenameValue(node.title) }}>Rename</button>
                  <button type="button" onClick={() => remove(node.id).then(setLibrary)}>Delete</button>
                </span>
              </li>
            ))}
          </ul>
          <form
            className="add-bookmark"
            onSubmit={(event) => {
              event.preventDefault()
              if (!title.trim() || !url.trim()) return
              void window.zalla.command({ type: 'bookmarks:add', parentId: current.id, title, url }).then((value) => {
                setLibrary(value as BookmarkLibrary)
                setTitle('')
                setUrl('')
              })
            }}
          >
            <input placeholder="Name" value={title} onChange={(event) => setTitle(event.target.value)} />
            <input placeholder="https://example.com" value={url} onChange={(event) => setUrl(event.target.value)} />
            <button type="submit">Add bookmark</button>
          </form>
          {renameId && (
            <form
              className="add-bookmark"
              onSubmit={(event) => {
                event.preventDefault()
                if (!renameValue.trim()) return
                void window.zalla.command({ type: 'bookmarks:rename', id: renameId, title: renameValue.trim() }).then((value) => {
                  setLibrary(value as BookmarkLibrary)
                  setRenameId(null)
                })
              }}
            >
              <input aria-label="New name" value={renameValue} onChange={(event) => setRenameValue(event.target.value)} />
              <button type="submit">Save name</button>
            </form>
          )}
          <form
            className="add-bookmark"
            onSubmit={(event) => {
              event.preventDefault()
              if (!folderName.trim()) return
              void window.zalla.command({ type: 'bookmarks:add-folder', parentId: current.id, title: folderName.trim() }).then((value) => {
                setLibrary(value as BookmarkLibrary)
                setFolderName('')
              })
            }}
          >
            <input placeholder="New folder name" value={folderName} onChange={(event) => setFolderName(event.target.value)} />
            <button type="submit">New folder</button>
          </form>
        </div>
      </div>
    </section>
  )
}

function FolderButton({ node, active, nested, onPick }: { node: BookmarkNode; active: boolean; nested?: boolean; onPick: (id: string) => void }) {
  return (
    <button type="button" className={active ? 'active' : ''} style={nested ? { paddingLeft: 22 } : undefined} onClick={() => onPick(node.id)}>
      {node.title}
    </button>
  )
}

function findFolder(library: BookmarkLibrary, id: string): BookmarkNode | null {
  const walk = (node: BookmarkNode): BookmarkNode | null => {
    if (node.id === id) return node
    for (const child of node.children ?? []) {
      const found = walk(child)
      if (found) return found
    }
    return null
  }
  return walk(library.bar) ?? walk(library.other)
}

function move(id: string, direction: 'up' | 'down') {
  return window.zalla.command({ type: 'bookmarks:move', id, direction }) as Promise<BookmarkLibrary>
}
function remove(id: string) {
  return window.zalla.command({ type: 'bookmarks:remove', id }) as Promise<BookmarkLibrary>
}

import { useState } from 'react'
import type { TabSnapshot } from '@shared/types'

interface TabStripProps {
  tabs: TabSnapshot[]
  activeId: string
  onActivate: (id: string) => void
  onClose: (id: string) => void
  onReorder: (ids: string[]) => void
  onNew: () => void
}

/** The tab strip is one component so a later design can replace it without touching tab behavior. */
export function TabStrip({ tabs, activeId, onActivate, onClose, onReorder, onNew }: TabStripProps) {
  const [dragId, setDragId] = useState<string | null>(null)

  const dropOn = (targetId: string) => {
    if (!dragId || dragId === targetId) return
    const ids = tabs.map((tab) => tab.id)
    const from = ids.indexOf(dragId)
    const to = ids.indexOf(targetId)
    if (from < 0 || to < 0) return
    ids.splice(from, 1)
    ids.splice(to, 0, dragId)
    onReorder(ids)
    setDragId(null)
  }

  return (
    <div className="tabs" role="tablist" aria-label="Tabs">
      {tabs.map((tab) => (
        <div
          key={tab.id}
          role="tab"
          aria-selected={tab.id === activeId}
          className={tab.id === activeId ? 'tab active' : 'tab'}
          draggable
          onDragStart={() => setDragId(tab.id)}
          onDragOver={(event) => event.preventDefault()}
          onDrop={() => dropOn(tab.id)}
          onMouseDown={(event) => {
            if (event.button === 0) onActivate(tab.id)
          }}
          onAuxClick={(event) => {
            if (event.button === 1) {
              event.preventDefault()
              onClose(tab.id)
            }
          }}
          title={tab.url || tab.title}
        >
          {tab.favicon ? <img className="favicon" src={tab.favicon} alt="" /> : <span className="favicon dot" />}
          <span className="tab-title">{tab.title || 'New tab'}</span>
          <button
            className="tab-close"
            aria-label={`Close ${tab.title || 'tab'}`}
            onMouseDown={(event) => event.stopPropagation()}
            onClick={(event) => {
              event.stopPropagation()
              onClose(tab.id)
            }}
          >
            <CloseIcon />
          </button>
        </div>
      ))}
      <button className="new-tab" aria-label="New tab" onClick={onNew}>
        <PlusIcon />
      </button>
    </div>
  )
}

function CloseIcon() {
  return (
    <svg viewBox="0 0 16 16" aria-hidden="true">
      <path d="M4 4l8 8M12 4l-8 8" />
    </svg>
  )
}

function PlusIcon() {
  return (
    <svg viewBox="0 0 16 16" aria-hidden="true">
      <path d="M8 3v10M3 8h10" />
    </svg>
  )
}

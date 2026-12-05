import { useEffect, useState } from 'react'

interface FoundBrowser {
  id: string
  name: string
  bookmarks: number
  history: number
}

const managers = [
  {
    id: 'ghmbeldphafepmbegfdlkpapadhbakde',
    name: 'Proton Pass',
    featured: true,
    note: 'A free password manager from Proton. Zalla downloads the extension from the Chrome Web Store and turns it on. You still make your own Proton account inside it. Zalla never sees your passwords.'
  },
  {
    id: 'nngceckbapebfimnlniiiahkandclblb',
    name: 'Bitwarden',
    featured: false,
    note: 'Another free option. Same idea: Zalla installs the extension, and your logins stay in Bitwarden.'
  },
  {
    id: 'aeblfdkhhhdcdjpifhhbdiojplfjncoa',
    name: '1Password',
    featured: false,
    note: 'A paid password manager. You need your own 1Password account.'
  }
]

export function BringStuff() {
  const [browsers, setBrowsers] = useState<FoundBrowser[]>([])
  const [note, setNote] = useState('')

  useEffect(() => {
    void window.zalla.command({ type: 'browsers:detect' }).then((value) => setBrowsers((value as FoundBrowser[]) || []))
  }, [])

  const featured = managers.find((item) => item.featured)
  const others = managers.filter((item) => !item.featured)

  return (
    <div className="bring">
      <h2>Passwords</h2>
      <p>Zalla does not keep a password vault. A password manager extension is the straightforward way to fill logins.</p>
      {featured && (
        <article className="manager featured">
          <div>
            <strong>{featured.name} · Recommended</strong>
            <p>{featured.note}</p>
          </div>
          <button type="button" className="primary" onClick={() => void window.zalla.command({ type: 'extensions:install-store', id: featured.id }).then((message) => setNote(String(message || '')))}>
            Install {featured.name}
          </button>
        </article>
      )}
      <p className="muted">Other password managers</p>
      <div className="manager-alt">
        {others.map((item) => (
          <article key={item.id} className="manager">
            <div>
              <strong>{item.name}</strong>
              <p>{item.note}</p>
            </div>
            <button type="button" className="secondary" onClick={() => void window.zalla.command({ type: 'extensions:install-store', id: item.id }).then((message) => setNote(String(message || '')))}>
              Install {item.name}
            </button>
          </article>
        ))}
      </div>
      <h2>Bookmarks and history</h2>
      <p>If Chrome, Edge, Brave, or Firefox is installed for this Windows account, Zalla can copy bookmarks and recent history from it. Pages you have open there stay put. Zalla only reads the files those browsers already saved on this PC.</p>
      {browsers.length === 0 && <p className="muted">Zalla did not find Chrome, Edge, Firefox, or Brave for this Windows account.</p>}
      {browsers.map((browser) => (
        <button
          key={browser.id}
          type="button"
          className="secondary"
          onClick={() => void window.zalla.command({ type: 'browsers:import', id: browser.id }).then((message) => setNote(String(message || '')))}
        >
          Import from {browser.name}
        </button>
      ))}
      <h2>Or use a file</h2>
      <p>You can still import a bookmarks HTML file from Chrome, Firefox, Edge, or Safari. That file does not include history.</p>
      <button type="button" className="secondary" onClick={() => void window.zalla.command({ type: 'bookmarks:import' }).then((message) => setNote(String(message || '')))}>
        Import HTML bookmarks
      </button>
      {note && <p>{note}</p>}
    </div>
  )
}

import { useEffect, useState } from 'react'
import type { Settings } from '@shared/settings'
import { searchEngines, privacyLabel, privacyRatedOn, customSearchNote, validCustomTemplate } from '@shared/search'
import { themeGroups, themes } from '@shared/themes'
import { blockingSupport, extensionSupport } from '@shared/support'
import { newTabBackgrounds } from '@shared/settings'
import { BringStuff } from './BringStuff'
import type { ExtensionRecord } from '@shared/types'

const sections = [
  ['appearance', 'Appearance'],
  ['search', 'Search'],
  ['privacy', 'Privacy'],
  ['browsing', 'Browsing'],
  ['tools', 'Tools'],
  ['premium', 'Premium'],
  ['extensions', 'Extensions'],
  ['about', 'About']
] as const

type Section = (typeof sections)[number][0]

export function SettingsPanel({ version, onClose }: { version: string; onClose: () => void }) {
  const [section, setSection] = useState<Section>('appearance')
  const [settings, setSettings] = useState<Settings | null>(null)
  const [extensions, setExtensions] = useState<ExtensionRecord[]>([])
  const [message, setMessage] = useState('')
  const [clear, setClear] = useState({ history: true, cookies: false, cache: true, downloads: false })

  const load = () => {
    void window.zalla.command({ type: 'settings:get' }).then((value) => setSettings(value as Settings))
    void window.zalla.command({ type: 'extensions:list' }).then((value) => setExtensions((value as ExtensionRecord[]) ?? []))
  }
  useEffect(load, [])

  const update = (patch: Partial<Settings>) => {
    void window.zalla.command({ type: 'settings:update', patch }).then((value) => setSettings(value as Settings))
  }

  if (!settings) return <section className="panel">Loading settings</section>

  return (
    <section className="panel settings">
      <header className="panel-head">
        <h1>Settings</h1>
        <button type="button" onClick={onClose}>Done</button>
      </header>
      <div className="settings-body">
        <nav>
          {sections.map(([id, label]) => (
            <button key={id} type="button" className={section === id ? 'active' : ''} onClick={() => setSection(id)}>
              {label}
            </button>
          ))}
        </nav>
        <div className="settings-page">
          {section === 'appearance' && (
            <>
              <h2>Appearance</h2>
              <div className="choice-row">
                {(['system', 'light', 'dark'] as const).map((mode) => (
                  <button key={mode} type="button" className={settings.appearance === mode ? 'choice active' : 'choice'} onClick={() => update({ appearance: mode })}>
                    {mode === 'system' ? 'Match Windows' : mode === 'light' ? 'Light' : 'Dark'}
                  </button>
                ))}
              </div>
              <label className="check">
                <input type="checkbox" checked={settings.showBookmarkBar} onChange={(event) => update({ showBookmarkBar: event.target.checked })} />
                Show the bookmark bar
              </label>
              {themeGroups.map((group) => (
                <div key={group.id}>
                  <h3>{group.label}</h3>
                  <div className="swatches">
                    {themes.filter((theme) => theme.group === group.id).map((theme) => (
                      <button
                        key={theme.id}
                        type="button"
                        className={settings.themeId === theme.id ? 'swatch active' : 'swatch'}
                        style={{ background: `linear-gradient(135deg, ${theme.primary}, ${theme.gradientEnd})` }}
                        aria-label={theme.name}
                        title={theme.name}
                        onClick={() => update({ themeId: theme.id })}
                      />
                    ))}
                  </div>
                </div>
              ))}
            </>
          )}
          {section === 'search' && (
            <>
              <h2>Search</h2>
              <p className="muted">Brave Search is the default, same as on iPhone. Ratings are Zalla's short read of each public privacy policy as of {privacyRatedOn}.</p>
              {searchEngines.map((engine) => (
                <label key={engine.id} className={settings.searchEngine === engine.id ? 'engine-card active' : 'engine-card'}>
                  <input type="radio" name="engine" checked={settings.searchEngine === engine.id} onChange={() => update({ searchEngine: engine.id })} />
                  <span>
                    <strong>{engine.name}</strong>
                    {engine.privacy && <em className={`meter ${engine.privacy}`}>{privacyLabel(engine.privacy)}</em>}
                    <small>{engine.id === 'custom' ? customSearchNote : engine.reason}</small>
                  </span>
                </label>
              ))}
              {settings.searchEngine === 'custom' && (
                <label className="field">
                  Custom search address
                  <input
                    value={settings.customSearchTemplate}
                    placeholder="https://example.com/search?q=%s"
                    onChange={(event) => update({ customSearchTemplate: event.target.value })}
                  />
                  <small>{validCustomTemplate(settings.customSearchTemplate) ? 'Your search words replace %s.' : 'Enter an http or https address with %s where the words go. Until then Zalla searches with Brave.'}</small>
                </label>
              )}
              {settings.searchEngine === 'kagi' && <p className="muted">Kagi is a paid search engine. You need a Kagi account to see results.</p>}
            </>
          )}
          {section === 'privacy' && (
            <>
              <h2>Privacy</h2>
              <label className="check">
                <input type="checkbox" checked={settings.blockAdsAndTrackers} onChange={(event) => update({ blockAdsAndTrackers: event.target.checked })} />
                Block ads and trackers
              </label>
              <p className="muted">{blockingSupport}</p>
              <label className="check">
                <input type="checkbox" checked={settings.httpsOnly} onChange={(event) => update({ httpsOnly: event.target.checked })} />
                HTTPS-Only mode
              </label>
              <p className="muted">Public sites open over https. Local and private addresses stay as typed. If a site has no secure version, Zalla asks before continuing.</p>
              <h3>Clear browsing data</h3>
              <label className="check"><input type="checkbox" checked={clear.history} onChange={(event) => setClear({ ...clear, history: event.target.checked })} /> History</label>
              <label className="check"><input type="checkbox" checked={clear.cookies} onChange={(event) => setClear({ ...clear, cookies: event.target.checked })} /> Cookies and site data</label>
              <label className="check"><input type="checkbox" checked={clear.cache} onChange={(event) => setClear({ ...clear, cache: event.target.checked })} /> Cached files</label>
              <label className="check"><input type="checkbox" checked={clear.downloads} onChange={(event) => setClear({ ...clear, downloads: event.target.checked })} /> Download list</label>
              <p className="muted">Bookmarks stay. Clearing cookies signs you out of sites. Files already saved to your Downloads folder stay on disk.</p>
              <button
                type="button"
                className="primary"
                onClick={() => {
                  void window.zalla.command({ type: 'data:clear', ...clear }).then(() => setMessage('Browsing data cleared.'))
                }}
              >
                Clear selected data
              </button>
              {message && <p>{message}</p>}
            </>
          )}
          {section === 'browsing' && (
            <>
              <h2>Browsing</h2>
              <label className="check">
                <input type="checkbox" checked={settings.restoreSession} onChange={(event) => update({ restoreSession: event.target.checked })} />
                Reopen tabs when Zalla starts
              </label>
              <label className="check">
                <input type="checkbox" checked={settings.askWhereToSave} onChange={(event) => update({ askWhereToSave: event.target.checked })} />
                Ask where to save each download
              </label>
              <p className="muted">When this is off, files go to your Downloads folder. Zalla adds a number if the name is already taken.</p>
              <h3>Homepage</h3>
              <div className="choice-row">
                <button type="button" className={settings.homepage === 'newtab' ? 'choice active' : 'choice'} onClick={() => update({ homepage: 'newtab' })}>New tab page</button>
                <button type="button" className={settings.homepage === 'custom' ? 'choice active' : 'choice'} onClick={() => update({ homepage: 'custom' })}>A web address</button>
              </div>
              {settings.homepage === 'custom' && (
                <label className="field">
                  Address
                  <input value={settings.homepageUrl} placeholder="https://example.com" onChange={(event) => update({ homepageUrl: event.target.value })} />
                </label>
              )}
              <h3>New tab page</h3>
              <label className="check"><input type="checkbox" checked={settings.showSaying} onChange={(event) => update({ showSaying: event.target.checked })} /> Show the saying</label>
              <label className="check"><input type="checkbox" checked={settings.showShortcuts} onChange={(event) => update({ showShortcuts: event.target.checked })} /> Show shortcuts</label>
              <div className="choice-row">
                {newTabBackgrounds.map((item) => (
                  <button key={item.id} type="button" className={settings.newTabBackground === item.id ? 'choice active' : 'choice'} onClick={() => item.id === 'image' ? void window.zalla.command({ type: 'newtab:image' }).then(() => load()) : update({ newTabBackground: item.id })}>{item.name}</button>
                ))}
              </div>
            </>
          )}
          {section === 'tools' && (
            <>
              <h2>Tools</h2>
              <BringStuff />
              <button type="button" className="secondary" onClick={() => void window.zalla.command({ type: 'app:default-browser' })}>Open Windows default apps</button>
              {message && <p>{message}</p>}
              <p className="muted">Choosing a default browser happens in Windows Settings. That screen is part of Windows, so Zalla cannot restyle it.</p>
            </>
          )}
          {section === 'premium' && (
            <>
              <h2>Zalla Unlock</h2>
              <p>On iPhone, Zalla Unlock is a one-time purchase of about $2. Payments are not available on Windows yet. Nothing here will charge you.</p>
              <p>In this preview the extra accent colors, new tab sayings, and shortcut tiles are already on, so you can try the look. Tracker blocking, HTTPS-Only, private windows, and clear browsing data stay free, the same as on iPhone.</p>
              <h3>Still iPhone only</h3>
              <ul>
                <li>Face ID for private tabs</li>
                <li>Scheduled auto-clear</li>
                <li>Listen to page, PDF editing, and per-site CSS</li>
                <li>The animated theme transitions</li>
              </ul>
            </>
          )}
          {section === 'extensions' && (
            <>
              <h2>Extensions</h2>
              <p>{extensionSupport.summary}</p>
              <h3>What works</h3>
              <ul>{extensionSupport.works.map((item) => <li key={item}>{item}</li>)}</ul>
              <h3>What is missing or limited</h3>
              <ul>{extensionSupport.missing.map((item) => <li key={item}>{item}</li>)}</ul>
              <div className="row">
                <button type="button" className="secondary" onClick={() => void window.zalla.command({ type: 'extensions:load-unpacked' }).then((note) => { setMessage(String(note || '')); load() })}>Load unpacked</button>
                <button type="button" className="secondary" onClick={() => void window.zalla.command({ type: 'extensions:load-crx' }).then((note) => { setMessage(String(note || '')); load() })}>Load CRX file</button>
              </div>
              {message && <p>{message}</p>}
              {extensions.length === 0 && <p className="muted">No extensions loaded.</p>}
              <ul className="extension-list">
                {extensions.map((item) => (
                  <li key={item.id}>
                    <div>
                      <strong>{item.name || 'Extension'}</strong>
                      <small>{item.version} {item.description}</small>
                      {item.error && <small className="warn">{item.error}</small>}
                    </div>
                    <button type="button" onClick={() => void window.zalla.command({ type: 'extensions:remove', id: item.id }).then((value) => setExtensions((value as ExtensionRecord[]) ?? []))}>Remove</button>
                  </li>
                ))}
              </ul>
            </>
          )}
          {section === 'about' && (
            <>
              <h2>About Zalla</h2>
              <p>Built around you.</p>
              <p className="muted">Version {version}. This is the Windows desktop app. It is separate from the iPhone app, and the two do not share tabs or bookmarks.</p>
              <h3>What's new</h3>
              <article className="change">
                <strong>Window that actually opens</strong>
                <p>Zalla shows its window even if the first paint is slow, and a second launch brings that window forward.</p>
              </article>
              <article className="change">
                <strong>Closer to the iPhone app</strong>
                <p>Setup follows the iPhone screens, the new tab page rotates sayings, and Settings uses the same groups.</p>
              </article>
              <article className="change">
                <strong>Ad and tracker blocking</strong>
                <p>Known ad and tracker requests are blocked. This is not a VPN.</p>
              </article>
              <article className="change">
                <strong>HTTPS-Only Mode</strong>
                <p>Public sites open over https. Zalla asks before continuing without encryption.</p>
              </article>
              <p className="muted">The installer is not code signed yet. Windows SmartScreen can still say the publisher is unknown. That notice is from Windows, and only a signature removes it.</p>
            </>
          )}
        </div>
      </div>
    </section>
  )
}

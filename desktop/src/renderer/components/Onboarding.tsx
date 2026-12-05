import { useState } from 'react'
import { privacyLabel, privacyRatedOn, searchEngines, type SearchEngineId } from '@shared/search'
import { themes } from '@shared/themes'
import mark from '../assets/mark.png'

const steps = ['Welcome', 'Look', 'Search', 'Bring', 'Unlock', 'Ready']

export function Onboarding({ onDone }: { onDone: () => void }) {
  const [step, setStep] = useState(0)
  const [engine, setEngine] = useState<SearchEngineId>('brave')
  const [appearance, setAppearance] = useState<'system' | 'light' | 'dark'>('system')
  const [themeId, setThemeId] = useState('zallaRed')
  const [bookmarkBar, setBookmarkBar] = useState(true)
  const [importNote, setImportNote] = useState('')

  const finish = () => {
    void window.zalla
      .command({
        type: 'settings:update',
        patch: {
          searchEngine: engine,
          appearance,
          themeId,
          showBookmarkBar: bookmarkBar,
          httpsOnly: true,
          blockAdsAndTrackers: true,
          onboardingComplete: true
        }
      })
      .then(onDone)
  }

  return (
    <div className="onboarding">
      <div className="card setup">
        <div className="setup-nav">
          {step > 0 ? <button type="button" className="quiet" onClick={() => setStep((value) => value - 1)}>Back</button> : <span />}
          {step > 0 && step < 5 ? <button type="button" className="quiet" onClick={() => setStep(5)}>Skip</button> : <span />}
        </div>
        {step === 0 && (
          <section>
            <img src={mark} alt="" className="mark" />
            <h1>Welcome to Zalla</h1>
            <p className="tag">Private by default. Beautiful by design.</p>
            <p>Your bookmarks and history stay on this PC, and Zalla has no built-in analytics.</p>
            <p><a href="https://zalla.gg/privacy/" target="_blank" rel="noreferrer">Privacy Policy</a></p>
          </section>
        )}
        {step === 1 && (
          <section>
            <h1>Make it yours</h1>
            <p>Pick your colors. You can change all of this later in Settings. On Windows the address bar stays at the top, where a desktop browser keeps it.</p>
            <h2>Appearance</h2>
            <div className="choice-row">
              {(['system', 'light', 'dark'] as const).map((mode) => (
                <button key={mode} type="button" className={appearance === mode ? 'choice active' : 'choice'} onClick={() => setAppearance(mode)}>
                  {mode === 'system' ? 'System' : mode === 'light' ? 'Light' : 'Dark'}
                </button>
              ))}
            </div>
            <h2>Accent</h2>
            <div className="swatches">
              {themes.filter((theme) => theme.group === 'signature' || theme.group === 'color').map((theme) => (
                <button
                  key={theme.id}
                  type="button"
                  className={themeId === theme.id ? 'swatch active' : 'swatch'}
                  style={{ background: `linear-gradient(135deg, ${theme.primary}, ${theme.gradientEnd})` }}
                  title={theme.name}
                  aria-label={theme.name}
                  onClick={() => setThemeId(theme.id)}
                />
              ))}
            </div>
            <label className="check">
              <input type="checkbox" checked={bookmarkBar} onChange={(event) => setBookmarkBar(event.target.checked)} />
              Show the bookmark bar
            </label>
          </section>
        )}
        {step === 2 && (
          <section>
            <h1>Choose how you search</h1>
            <p>Your searches go to the engine you pick, and each one handles them differently.</p>
            <div className="promise">
              <strong>Zalla collects nothing</strong>
              <span>No account and no analytics. A search only leaves this PC when you press Go.</span>
            </div>
            <div className="engine-list">
              {searchEngines.filter((item) => item.id !== 'custom').map((item) => (
                <button key={item.id} type="button" className={engine === item.id ? 'engine-card active' : 'engine-card'} onClick={() => setEngine(item.id)}>
                  <strong>{item.name}{item.id === 'brave' ? ' · Default' : ''}</strong>
                  {item.privacy && <em className={`meter ${item.privacy}`}>{privacyLabel(item.privacy)}</em>}
                  <small>{item.summary}</small>
                </button>
              ))}
            </div>
            <p className="muted">Based on each company's public privacy policy as of {privacyRatedOn}. A guide, not a guarantee.</p>
          </section>
        )}
        {step === 3 && (
          <section>
            <h1>Bring your stuff</h1>
            <p>Move your bookmarks over and keep using the passwords you already have. Both are optional.</p>
            <h2>Passwords</h2>
            <p>Zalla does not keep a password vault of its own. Windows and your password manager can still fill logins in pages.</p>
            <h2>Bookmarks</h2>
            <p>Import a bookmarks HTML file from Chrome, Firefox, Edge, or Safari. Open tabs and history do not come along. Only bookmarks from the file.</p>
            <button type="button" onClick={() => void window.zalla.command({ type: 'bookmarks:import' }).then((note) => setImportNote(String(note || '')))}>Import HTML bookmarks</button>
            {importNote && <p>{importNote}</p>}
            <h2>Default browser</h2>
            <p>Windows asks in its own Settings app. Zalla can open that page for you.</p>
            <button type="button" onClick={() => void window.zalla.command({ type: 'app:default-browser' })}>Open Windows default apps</button>
          </section>
        )}
        {step === 4 && (
          <section>
            <h1>Get more out of Zalla</h1>
            <p>On iPhone, Zalla Unlock is a one-time purchase. Payments are not available on Windows yet, so the extra looks are turned on in this preview. Blocking trackers and common ads stays on either way.</p>
            <h2>Included in this Windows preview</h2>
            <ul>
              <li>Full accent list and theme colors</li>
              <li>New tab backgrounds and sayings</li>
              <li>Shortcut tiles on the new tab page</li>
            </ul>
            <h2>Free, always</h2>
            <ul>
              <li>Tracker and ad blocking</li>
              <li>HTTPS-Only mode</li>
              <li>Private windows</li>
              <li>Clear browsing data</li>
            </ul>
            <p className="muted">There is no purchase button here, and nothing will be charged.</p>
          </section>
        )}
        {step === 5 && (
          <section>
            <img src={mark} alt="" className="mark" />
            <h1>Enjoy your stay</h1>
            <p>Your tabs, bookmarks, and history stay on this PC. Zalla also blocks common ads and trackers for you, and you can fine tune that in Settings. Have a great browse.</p>
            <p>
              <a href="https://zalla.gg/privacy/" target="_blank" rel="noreferrer">Privacy Policy</a>
              {' · '}
              <a href="https://zalla.gg/support/" target="_blank" rel="noreferrer">Support</a>
            </p>
          </section>
        )}
        <div className="card-actions">
          {step < 5 ? (
            <button type="button" className="primary" onClick={() => setStep((value) => value + 1)}>{step === 0 ? 'Get started' : 'Continue'}</button>
          ) : (
            <button type="button" className="primary" onClick={finish}>Start browsing</button>
          )}
        </div>
        <div className="dots" aria-label={`Page ${step + 1} of ${steps.length}`}>
          {steps.map((label, index) => <i key={label} className={index === step ? 'active' : ''} />)}
        </div>
      </div>
    </div>
  )
}

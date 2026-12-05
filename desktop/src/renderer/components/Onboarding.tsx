import { useState } from 'react'
import { searchEngines, privacyLabel, type SearchEngineId } from '@shared/search'
import { themes } from '@shared/themes'
import mark from '../assets/mark.png'

export function Onboarding({ onDone }: { onDone: () => void }) {
  const [step, setStep] = useState(0)
  const [engine, setEngine] = useState<SearchEngineId>('brave')
  const [blocking, setBlocking] = useState(true)
  const [httpsOnly, setHttpsOnly] = useState(true)
  const [themeId, setThemeId] = useState('zallaRed')

  const finish = () => {
    void window.zalla.command({
      type: 'settings:update',
      patch: { searchEngine: engine, blockAdsAndTrackers: blocking, httpsOnly, themeId, onboardingComplete: true }
    }).then(onDone)
  }

  return (
    <div className="onboarding">
      <div className="card">
        {step === 0 && (
          <>
            <img src={mark} alt="" className="mark" />
            <h1>Zalla</h1>
            <p className="tag">Built around you.</p>
            <p>A browser for everyday pages. Tabs, bookmarks, history, and search are ready. You can change the look and the search engine in a moment.</p>
          </>
        )}
        {step === 1 && (
          <>
            <h1>Search</h1>
            <p>Brave Search is selected. Pick another if you prefer.</p>
            <div className="engine-list">
              {searchEngines.filter((item) => item.id !== 'custom').map((item) => (
                <button key={item.id} type="button" className={engine === item.id ? 'engine-card active' : 'engine-card'} onClick={() => setEngine(item.id)}>
                  <strong>{item.name}</strong>
                  {item.privacy && <em className={`meter ${item.privacy}`}>{privacyLabel(item.privacy)}</em>}
                  <small>{item.summary}</small>
                </button>
              ))}
            </div>
          </>
        )}
        {step === 2 && (
          <>
            <h1>Privacy</h1>
            <label className="check">
              <input type="checkbox" checked={blocking} onChange={(event) => setBlocking(event.target.checked)} />
              Block known ads and trackers
            </label>
            <p className="muted">Uses the EasyList and EasyPrivacy lists. This is not a VPN.</p>
            <label className="check">
              <input type="checkbox" checked={httpsOnly} onChange={(event) => setHttpsOnly(event.target.checked)} />
              Prefer encrypted sites (HTTPS-Only)
            </label>
            <p className="muted">Zalla asks before opening a public site that has no secure version.</p>
          </>
        )}
        {step === 3 && (
          <>
            <h1>Accent</h1>
            <p>Zalla Red is the original. The other colors are the same set as the iPhone app.</p>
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
          </>
        )}
        <div className="card-actions">
          {step === 0 && <button type="button" className="quiet" onClick={finish}>Skip</button>}
          {step > 0 && <button type="button" className="quiet" onClick={() => setStep((value) => value - 1)}>Back</button>}
          {step < 3 ? (
            <button type="button" className="primary" onClick={() => setStep((value) => value + 1)}>Continue</button>
          ) : (
            <button type="button" className="primary" onClick={finish}>Start browsing</button>
          )}
        </div>
      </div>
    </div>
  )
}

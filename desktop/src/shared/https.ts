/**
 * HTTPS-Only rules, matching the iPhone app.
 * Local and private addresses stay on http, because they rarely have a certificate.
 */

export function normalizedHost(host: string | null | undefined): string | null {
  if (!host) return null
  let cleaned = host.toLowerCase()
  if (cleaned.startsWith('[') && cleaned.endsWith(']')) cleaned = cleaned.slice(1, -1)
  if (cleaned.endsWith('.')) cleaned = cleaned.slice(0, -1)
  return cleaned.length ? cleaned : null
}

function ipv4Octets(host: string): number[] | null {
  const parts = host.split('.')
  if (parts.length !== 4) return null
  const octets = parts.map((part) => {
    if (!/^\d{1,3}$/.test(part)) return -1
    return Number(part)
  })
  if (octets.some((n) => n < 0 || n > 255)) return null
  return octets
}

function mappedIpv4(host: string): string | null {
  const lower = host.toLowerCase()
  const mark = '::ffff:'
  if (!lower.startsWith(mark)) return null
  const rest = lower.slice(mark.length)
  return ipv4Octets(rest) ? rest : null
}

export function isLocalOrPrivate(host: string): boolean {
  if (host === 'localhost' || host.endsWith('.localhost') || host.endsWith('.local')) return true
  const octets = ipv4Octets(host)
  if (octets) {
    const [a, b] = octets
    if (a === 0 || a === 10 || a === 127) return true
    if (a === 169 && b === 254) return true
    if (a === 192 && b === 168) return true
    if (a === 100 && b >= 64 && b <= 127) return true
    if (a === 172 && b >= 16 && b <= 31) return true
    return false
  }
  if (host.includes(':')) {
    if (host === '::1' || host === '::') return true
    const mapped = mappedIpv4(host)
    if (mapped) return isLocalOrPrivate(mapped)
    const first = host.split(':')[0] || '0'
    const group = Number.parseInt(first || '0', 16)
    if (Number.isNaN(group)) return false
    return (group & 0xfe00) === 0xfc00 || (group & 0xffc0) === 0xfe80
  }
  return !host.includes('.')
}

/** The https version of an http address, or null when it should load as typed. */
export function upgradedHttpsUrl(raw: string, exceptions: ReadonlySet<string> = new Set()): string | null {
  let url: URL
  try {
    url = new URL(raw)
  } catch {
    return null
  }
  if (url.protocol !== 'http:') return null
  const host = normalizedHost(url.hostname)
  if (!host || isLocalOrPrivate(host) || exceptions.has(host)) return null
  url.protocol = 'https:'
  if (url.port === '80') url.port = ''
  return url.toString()
}

export const httpsNotice = {
  title: "This site doesn't use encryption.",
  message: 'Anything you type here could be read by others on the network. Probably fine for reading recipes. Less fine for passwords.',
  back: 'Take me back',
  continue: 'Continue anyway'
}

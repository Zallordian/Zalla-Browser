/** Locate the zip payload inside a Chrome CRX package. */

export function crxZipOffset(bytes: Uint8Array): number {
  if (bytes.length < 16) throw new Error('That file is too small to be an extension.')
  const magic = String.fromCharCode(bytes[0], bytes[1], bytes[2], bytes[3])
  if (magic !== 'Cr24') throw new Error('That file is not a CRX package.')
  const version = readUint32(bytes, 4)
  if (version === 2) {
    const pubLen = readUint32(bytes, 8)
    const sigLen = readUint32(bytes, 12)
    return 16 + pubLen + sigLen
  }
  if (version === 3) {
    const headerLen = readUint32(bytes, 8)
    return 12 + headerLen
  }
  throw new Error('That CRX version is not supported.')
}

export function isZip(bytes: Uint8Array): boolean {
  return bytes.length > 4 && bytes[0] === 0x50 && bytes[1] === 0x4b
}

function readUint32(bytes: Uint8Array, offset: number): number {
  return bytes[offset] | (bytes[offset + 1] << 8) | (bytes[offset + 2] << 16) | (bytes[offset + 3] << 24)
}

export function safeZipPath(name: string): string | null {
  const normalized = name.replaceAll('\\', '/').replace(/^\/+/, '')
  if (!normalized || normalized.endsWith('/')) return null
  if (normalized.split('/').some((part) => part === '..' || part === '')) return null
  return normalized
}

/** Folder that contains manifest.json, or null. A single wrapping folder is fine. */
export function manifestRoot(names: string[]): string | null {
  if (names.includes('manifest.json')) return ''
  const tops = new Set(names.map((name) => name.split('/')[0]).filter(Boolean))
  for (const top of tops) {
    if (names.includes(`${top}/manifest.json`)) return top
  }
  return null
}

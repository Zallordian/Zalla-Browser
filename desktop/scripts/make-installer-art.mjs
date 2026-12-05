import { writeFileSync } from 'node:fs'
import { dirname, join } from 'node:path'
import { fileURLToPath } from 'node:url'
import sharp from 'sharp'

const root = join(dirname(fileURLToPath(import.meta.url)), '..')
const mark = join(root, 'src/renderer/assets/mark.png')

async function paint(width, height, file, logoFraction = 0.42, align = 'center') {
  const background = await sharp({
    create: { width, height, channels: 3, background: '#120e12' }
  })
    .png()
    .toBuffer()
  const glow = await sharp({
    create: { width, height, channels: 4, background: { r: 0, g: 0, b: 0, alpha: 0 } }
  })
    .composite([
      {
        input: Buffer.from(
          `<svg width="${width}" height="${height}" xmlns="http://www.w3.org/2000/svg">
            <defs>
              <radialGradient id="g" cx="50%" cy="28%" r="55%">
                <stop offset="0%" stop-color="#e33b4f" stop-opacity="0.85"/>
                <stop offset="55%" stop-color="#6a2030" stop-opacity="0.35"/>
                <stop offset="100%" stop-color="#120e12" stop-opacity="0"/>
              </radialGradient>
            </defs>
            <rect width="100%" height="100%" fill="url(#g)"/>
          </svg>`
        ),
        top: 0,
        left: 0
      }
    ])
    .png()
    .toBuffer()
  const logoSize = Math.round(Math.min(width, height) * logoFraction)
  const logo = await sharp(mark).resize(logoSize, logoSize).png().toBuffer()
  const logoTop = align === 'right' ? Math.round((height - logoSize) / 2) : Math.round(height * 0.28)
  const logoLeft = align === 'right' ? width - logoSize - 10 : Math.round((width - logoSize) / 2)
  const png = await sharp(background)
    .composite([
      { input: glow, top: 0, left: 0 },
      { input: logo, top: logoTop, left: logoLeft }
    ])
    .flatten({ background: '#120e12' })
    .removeAlpha()
    .raw()
    .toBuffer({ resolveWithObject: true })
  if (png.info.channels !== 3) throw new Error(`Expected 3 channels, got ${png.info.channels}`)
  writeFileSync(join(root, 'nsis', file), bmp24(png.data, png.info.width, png.info.height))
}

function bmp24(rgb, width, height) {
  const row = Math.ceil((width * 3) / 4) * 4
  const pixels = Buffer.alloc(row * height)
  for (let y = 0; y < height; y += 1) {
    for (let x = 0; x < width; x += 1) {
      const source = (y * width + x) * 3
      const target = (height - 1 - y) * row + x * 3
      pixels[target] = rgb[source + 2]
      pixels[target + 1] = rgb[source + 1]
      pixels[target + 2] = rgb[source]
    }
  }
  const header = Buffer.alloc(54)
  header.write('BM', 0)
  header.writeUInt32LE(54 + pixels.length, 2)
  header.writeUInt32LE(54, 10)
  header.writeUInt32LE(40, 14)
  header.writeInt32LE(width, 18)
  header.writeInt32LE(height, 22)
  header.writeUInt16LE(1, 26)
  header.writeUInt16LE(24, 28)
  header.writeUInt32LE(pixels.length, 34)
  return Buffer.concat([header, pixels])
}

async function pageArt(file) {
  const width = 960
  const height = 560
  const svg = `<svg width="${width}" height="${height}" xmlns="http://www.w3.org/2000/svg">
    <rect width="100%" height="100%" fill="#120e12"/>
    <defs>
      <radialGradient id="glow" cx="72%" cy="42%" r="48%">
        <stop offset="0%" stop-color="#e33b4f" stop-opacity="0.85"/>
        <stop offset="46%" stop-color="#6a2030" stop-opacity="0.28"/>
        <stop offset="100%" stop-color="#120e12" stop-opacity="0"/>
      </radialGradient>
    </defs>
    <rect width="100%" height="100%" fill="url(#glow)"/>
    <g transform="translate(500 78) rotate(-8 180 120)">
      <rect width="360" height="250" rx="18" fill="#241820" stroke="#e33b4f" stroke-width="3"/>
      <rect width="360" height="42" rx="18" fill="#1a1216"/>
      <rect y="24" width="360" height="18" fill="#1a1216"/>
      <circle cx="22" cy="21" r="5" fill="#e33b4f"/>
      <circle cx="40" cy="21" r="5" fill="#cbbec3"/>
      <circle cx="58" cy="21" r="5" fill="#cbbec3"/>
      <rect x="78" y="12" width="180" height="18" rx="9" fill="#32282c"/>
      <rect x="28" y="78" width="200" height="16" rx="8" fill="#f7f2f4"/>
      <rect x="28" y="108" width="150" height="12" rx="6" fill="#e33b4f"/>
      <rect x="28" y="140" width="250" height="8" rx="4" fill="#5c4e54"/>
      <rect x="28" y="158" width="210" height="8" rx="4" fill="#5c4e54"/>
      <rect x="28" y="186" width="92" height="28" rx="14" fill="#e33b4f"/>
    </g>
  </svg>`
  const background = await sharp(Buffer.from(svg)).png().toBuffer()
  const logo = await sharp(mark).resize(150, 150).png().toBuffer()
  const png = await sharp(background)
    .composite([{ input: logo, top: 168, left: 620 }])
    .flatten({ background: '#120e12' })
    .removeAlpha()
    .raw()
    .toBuffer({ resolveWithObject: true })
  if (png.info.channels !== 3) throw new Error(`Expected 3 channels, got ${png.info.channels}`)
  writeFileSync(join(root, 'nsis', file), bmp24(png.data, png.info.width, png.info.height))
}

async function checkbox(on, file) {
  const markPath = on
    ? '<path d="M6 12.2 L10 16.2 L18 7.4" fill="none" stroke="#ffffff" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"/>'
    : ''
  const svg = `<svg width="32" height="32" xmlns="http://www.w3.org/2000/svg">
    <rect x="2" y="2" width="28" height="28" rx="7" fill="${on ? '#e33b4f' : '#120e12'}" stroke="#e33b4f" stroke-width="2"/>
    ${markPath}
  </svg>`
  const png = await sharp(Buffer.from(svg)).flatten({ background: '#120e12' }).removeAlpha().raw().toBuffer({ resolveWithObject: true })
  if (png.info.channels !== 3) throw new Error(`Expected 3 channels, got ${png.info.channels}`)
  writeFileSync(join(root, 'nsis', file), bmp24(png.data, png.info.width, png.info.height))
}

await paint(164, 314, 'sidebar.bmp')
await paint(497, 312, 'welcome.bmp')
await paint(150, 57, 'header.bmp', 0.72, 'right')
async function heroArt(file) {
  const width = 210
  const height = 150
  const svg = `<svg width="${width}" height="${height}" xmlns="http://www.w3.org/2000/svg">
    <rect width="100%" height="100%" fill="#120e12"/>
    <g transform="translate(8 10) rotate(-8 100 70)">
      <rect width="210" height="140" rx="14" fill="#241820" stroke="#e33b4f" stroke-width="3"/>
      <rect width="210" height="28" rx="14" fill="#1a1216"/>
      <rect y="16" width="210" height="12" fill="#1a1216"/>
      <circle cx="16" cy="14" r="4" fill="#e33b4f"/>
      <circle cx="30" cy="14" r="4" fill="#cbbec3"/>
      <circle cx="44" cy="14" r="4" fill="#cbbec3"/>
      <rect x="18" y="48" width="110" height="10" rx="5" fill="#f7f2f4"/>
      <rect x="18" y="68" width="78" height="8" rx="4" fill="#e33b4f"/>
      <rect x="18" y="86" width="140" height="6" rx="3" fill="#5c4e54"/>
      <rect x="18" y="100" width="120" height="6" rx="3" fill="#5c4e54"/>
    </g>
  </svg>`
  const background = await sharp(Buffer.from(svg)).png().toBuffer()
  const logo = await sharp(mark).resize(72, 72).png().toBuffer()
  const png = await sharp(background)
    .composite([{ input: logo, top: 54, left: 132 }])
    .flatten({ background: '#120e12' })
    .removeAlpha()
    .raw()
    .toBuffer({ resolveWithObject: true })
  if (png.info.channels !== 3) throw new Error(`Expected 3 channels, got ${png.info.channels}`)
  writeFileSync(join(root, 'nsis', file), bmp24(png.data, png.info.width, png.info.height))
}

await pageArt('page.bmp')
await heroArt('hero.bmp')
await checkbox(true, 'check-on.bmp')
await checkbox(false, 'check-off.bmp')
console.log('Wrote installer artwork')

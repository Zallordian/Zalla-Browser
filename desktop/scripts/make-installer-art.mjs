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
    .raw()
    .toBuffer({ resolveWithObject: true })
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

await paint(164, 314, 'sidebar.bmp')
await paint(497, 312, 'welcome.bmp')
await paint(150, 57, 'header.bmp', 0.72, 'right')
console.log('Wrote installer artwork')

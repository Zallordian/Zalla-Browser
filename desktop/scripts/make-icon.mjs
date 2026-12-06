import { mkdtemp, mkdir, rm, writeFile } from 'node:fs/promises'
import { tmpdir } from 'node:os'
import { dirname, join } from 'node:path'
import { fileURLToPath } from 'node:url'
import sharp from 'sharp'
import pngToIco from 'png-to-ico'

const here = dirname(fileURLToPath(import.meta.url))
const root = join(here, '..')
const repo = join(root, '..')
const source = join(repo, 'docs/branding/icons/exports/zalla-default-1024.png')
const mark = join(repo, 'docs/branding/icons/exports/zalla-mark-transparent-1024.png')
const sizes = [16, 24, 32, 48, 64, 128, 256]
const scratch = await mkdtemp(join(tmpdir(), 'zalla-icon-'))
const pngs = []

await mkdir(join(root, 'resources'), { recursive: true })
await mkdir(join(root, 'src/renderer/assets'), { recursive: true })

for (const size of sizes) {
  const file = join(scratch, `icon-${size}.png`)
  await sharp(source).resize(size, size).png().toFile(file)
  pngs.push(file)
}

const ico = await pngToIco(pngs)
await writeFile(join(root, 'resources/icon.ico'), ico)
await rm(scratch, { recursive: true, force: true })
await sharp(source).resize(256, 256).png().toFile(join(root, 'resources/icon.png'))
await sharp(mark).resize(256, 256).png().toFile(join(root, 'src/renderer/assets/mark.png'))
console.log('Wrote Zalla icons')

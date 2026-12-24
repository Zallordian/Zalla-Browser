import { mkdir, writeFile } from 'node:fs/promises'
import { dirname, join } from 'node:path'
import { fileURLToPath } from 'node:url'
import { app, BrowserWindow } from 'electron'

const root = join(dirname(fileURLToPath(import.meta.url)), '..')
const out = join(root, 'preview-out')
const shots = [
  'onboarding-welcome',
  'onboarding-look',
  'onboarding-search',
  'onboarding-bring',
  'onboarding-unlock',
  'onboarding-ready',
  'newtab',
  'newtab-customize',
  'settings-appearance',
  'settings-tools'
]

app.whenReady().then(async () => {
  await mkdir(out, { recursive: true })
  const win = new BrowserWindow({
    width: 1200,
    height: 2000,
    show: true,
    backgroundColor: '#141216',
    webPreferences: { sandbox: true, contextIsolation: true, nodeIntegration: false }
  })
  await win.loadFile(join(root, 'preview/gallery.html'))
  for (const id of shots) {
    const box = await win.webContents.executeJavaScript(`(() => {
      document.querySelectorAll('.shot').forEach((node) => { node.style.display = 'none' })
      const node = document.getElementById(${JSON.stringify(id)})
      node.style.display = 'block'
      const scroller = node.querySelector('.setup, .panel')
      if (scroller) scroller.scrollTop = 0
      window.scrollTo(0, 0)
      const rect = node.getBoundingClientRect()
      return { x: Math.max(0, rect.x), y: Math.max(0, rect.y), width: Math.round(rect.width), height: Math.round(rect.height), text: (node.innerText || '').slice(0, 80) }
    })()`)
    if (!box.text) throw new Error(`Empty shot ${id}`)
    await new Promise((resolve) => setTimeout(resolve, 80))
    const image = await win.webContents.capturePage({
      x: Math.round(box.x),
      y: Math.round(box.y),
      width: Math.max(1, Math.round(box.width)),
      height: Math.max(1, Math.round(box.height))
    })
    await writeFile(join(out, `${id}.png`), image.toPNG())
  }
  app.exit(0)
}).catch((error) => {
  console.error(error)
  app.exit(1)
})
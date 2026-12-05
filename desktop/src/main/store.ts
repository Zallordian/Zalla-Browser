import { app } from 'electron'
import fs from 'node:fs'
import path from 'node:path'

export class JsonStore<T> {
  data: T
  private timer: NodeJS.Timeout | null = null

  constructor(
    private readonly filename: string,
    fallback: T,
    private readonly revive: (raw: unknown) => T
  ) {
    this.data = fallback
  }

  file(): string {
    return path.join(app.getPath('userData'), this.filename)
  }

  load(): void {
    try {
      this.data = this.revive(JSON.parse(fs.readFileSync(this.file(), 'utf8')))
    } catch {
      this.data = this.revive(null)
    }
  }

  saveSoon(): void {
    if (this.timer) clearTimeout(this.timer)
    this.timer = setTimeout(() => this.save(), 200)
  }

  save(): void {
    if (this.timer) clearTimeout(this.timer)
    this.timer = null
    const file = this.file()
    fs.mkdirSync(path.dirname(file), { recursive: true })
    const tmp = `${file}.tmp`
    fs.writeFileSync(tmp, JSON.stringify(this.data))
    fs.renameSync(tmp, file)
  }
}

export interface ImportedBookmark {
  title: string
  url: string
}

/** Reads the HTML bookmark export used by Chrome, Firefox, and Safari. */
export function parseBookmarkHtml(html: string): ImportedBookmark[] {
  const found: ImportedBookmark[] = []
  const pattern = /<a\b[^>]*href\s*=\s*["']([^"']+)["'][^>]*>(.*?)<\/a>/gi
  let match: RegExpExecArray | null
  while ((match = pattern.exec(html))) {
    const url = decode(match[1])
    const title = decode(match[2].replace(/<[^>]+>/g, '')).trim()
    if (!/^https?:\/\//i.test(url)) continue
    found.push({ title: title || url, url })
  }
  return found
}

function decode(value: string): string {
  return value
    .replaceAll('&amp;', '&')
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&quot;', '"')
    .replaceAll('&#39;', "'")
}

export interface BookmarkNode {
  id: string
  title: string
  url?: string
  children?: BookmarkNode[]
}

export interface BookmarkLibrary {
  bar: BookmarkNode
  other: BookmarkNode
}

export const BOOKMARK_BAR_ID = 'bar'
export const OTHER_BOOKMARKS_ID = 'other'

export function emptyLibrary(): BookmarkLibrary {
  return {
    bar: { id: BOOKMARK_BAR_ID, title: 'Bookmark bar', children: [] },
    other: { id: OTHER_BOOKMARKS_ID, title: 'Other bookmarks', children: [] }
  }
}

export function isFolder(node: BookmarkNode): boolean {
  return !node.url
}

function clone(node: BookmarkNode): BookmarkNode {
  return {
    ...node,
    children: node.children?.map(clone)
  }
}

export function cloneLibrary(library: BookmarkLibrary): BookmarkLibrary {
  return { bar: clone(library.bar), other: clone(library.other) }
}

function walk(node: BookmarkNode, visit: (node: BookmarkNode, parent: BookmarkNode | null) => void, parent: BookmarkNode | null = null) {
  visit(node, parent)
  node.children?.forEach((child) => walk(child, visit, node))
}

export function findBookmark(library: BookmarkLibrary, id: string): BookmarkNode | null {
  let found: BookmarkNode | null = null
  walk(library.bar, (node) => {
    if (node.id === id) found = node
  })
  if (found) return found
  walk(library.other, (node) => {
    if (node.id === id) found = node
  })
  return found
}

export function samePage(a: string, b: string): boolean {
  try {
    const left = new URL(a)
    const right = new URL(b)
    left.hash = ''
    right.hash = ''
    if (left.pathname.length > 1 && left.pathname.endsWith('/')) left.pathname = left.pathname.slice(0, -1)
    if (right.pathname.length > 1 && right.pathname.endsWith('/')) right.pathname = right.pathname.slice(0, -1)
    return left.toString() === right.toString()
  } catch {
    return a === b
  }
}

export function findBookmarkByUrl(library: BookmarkLibrary, url: string): BookmarkNode | null {
  let found: BookmarkNode | null = null
  const visit = (node: BookmarkNode) => {
    if (node.url && samePage(node.url, url)) found = node
  }
  walk(library.bar, visit)
  walk(library.other, visit)
  return found
}

function parentOf(library: BookmarkLibrary, id: string): BookmarkNode | null {
  let parent: BookmarkNode | null = null
  const visit = (node: BookmarkNode, owner: BookmarkNode | null) => {
    if (node.id === id) parent = owner
  }
  walk(library.bar, visit)
  walk(library.other, visit)
  return parent
}

export function addBookmark(
  library: BookmarkLibrary,
  parentId: string,
  node: BookmarkNode
): BookmarkLibrary {
  const next = cloneLibrary(library)
  const parent = findBookmark(next, parentId)
  if (!parent || !isFolder(parent)) return library
  parent.children = parent.children ?? []
  parent.children.push({ ...node, children: node.url ? undefined : node.children ?? [] })
  return next
}

export function removeBookmark(library: BookmarkLibrary, id: string): BookmarkLibrary {
  if (id === BOOKMARK_BAR_ID || id === OTHER_BOOKMARKS_ID) return library
  const next = cloneLibrary(library)
  const parent = parentOf(next, id)
  if (!parent?.children) return library
  parent.children = parent.children.filter((child) => child.id !== id)
  return next
}

export function renameBookmark(library: BookmarkLibrary, id: string, title: string): BookmarkLibrary {
  const trimmed = title.trim()
  if (!trimmed || id === BOOKMARK_BAR_ID || id === OTHER_BOOKMARKS_ID) return library
  const next = cloneLibrary(library)
  const node = findBookmark(next, id)
  if (!node) return library
  node.title = trimmed
  return next
}

export function moveBookmark(library: BookmarkLibrary, id: string, direction: 'up' | 'down'): BookmarkLibrary {
  if (id === BOOKMARK_BAR_ID || id === OTHER_BOOKMARKS_ID) return library
  const next = cloneLibrary(library)
  const parent = parentOf(next, id)
  if (!parent?.children) return library
  const index = parent.children.findIndex((child) => child.id === id)
  const target = direction === 'up' ? index - 1 : index + 1
  if (index < 0 || target < 0 || target >= parent.children.length) return library
  const [item] = parent.children.splice(index, 1)
  parent.children.splice(target, 0, item)
  return next
}

export function bookmarkBarItems(library: BookmarkLibrary): BookmarkNode[] {
  return library.bar.children ?? []
}

export function sanitizeLibrary(raw: unknown): BookmarkLibrary {
  const empty = emptyLibrary()
  if (!raw || typeof raw !== 'object') return empty
  const record = raw as Partial<BookmarkLibrary>
  return {
    bar: sanitizeNode(record.bar, BOOKMARK_BAR_ID, 'Bookmark bar') ?? empty.bar,
    other: sanitizeNode(record.other, OTHER_BOOKMARKS_ID, 'Other bookmarks') ?? empty.other
  }
}

function sanitizeNode(raw: unknown, fallbackId: string, fallbackTitle: string): BookmarkNode | null {
  if (!raw || typeof raw !== 'object') return null
  const node = raw as Partial<BookmarkNode>
  const title = typeof node.title === 'string' && node.title.trim() ? node.title.trim() : fallbackTitle
  const id = typeof node.id === 'string' && node.id ? node.id : fallbackId
  if (typeof node.url === 'string' && node.url.trim()) {
    return { id, title, url: node.url.trim() }
  }
  const children = Array.isArray(node.children)
    ? node.children.map((child) => sanitizeNode(child, '', 'Bookmark')).filter((child): child is BookmarkNode => Boolean(child && child.id))
    : []
  return { id, title, children }
}

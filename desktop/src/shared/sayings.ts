/** New tab lines from the iPhone app. One line says "this PC" instead of "your phone". */

export const newTabSayings = [
  'Where to next?',
  'Browse quietly.',
  'Nothing here but you.',
  'Start somewhere.',
  'Tracker blocking is on.',
  'Your corner of the internet.',
  'Private by default.',
  'Go wander.',
  'What are we looking up?',
  'Clean slate.',
  'Just you and the web.',
  'Curiosity welcome.',
  'Fewer trackers tagging along.',
  'Pick a door.',
  'Fresh tab, clear head.',
  'Your history stays on this PC.',
  'Look something up.',
  'Take the long way.',
  'No ads came with this tab.',
  'Ready when you are.',
  'The internet, minus the noise.',
  "What's on your mind?",
  'Built around you.',
  'Quiet by default.',
  'Find something good.'
]

export interface SayingDeck {
  lines: string[]
  remaining: string[]
  last?: string
}

export function createSayingDeck(lines: string[] = newTabSayings): SayingDeck {
  return { lines: [...lines], remaining: [] }
}

export function nextSaying(deck: SayingDeck, random: () => number = Math.random): string {
  if (!deck.lines.length) return ''
  if (!deck.remaining.length) {
    deck.remaining = shuffle(deck.lines, random)
    if (deck.lines.length > 1 && deck.remaining[deck.remaining.length - 1] === deck.last) {
      const last = deck.remaining[deck.remaining.length - 1]
      deck.remaining[deck.remaining.length - 1] = deck.remaining[0]
      deck.remaining[0] = last
    }
  }
  const choice = deck.remaining.pop() ?? deck.lines[0]
  deck.last = choice
  return choice
}

function shuffle(lines: string[], random: () => number): string[] {
  const copy = [...lines]
  for (let index = copy.length - 1; index > 0; index -= 1) {
    const swap = Math.floor(random() * (index + 1))
    const current = copy[index]
    copy[index] = copy[swap]
    copy[swap] = current
  }
  return copy
}

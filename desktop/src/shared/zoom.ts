export const ZOOM_LEVELS = [0.25, 0.33, 0.5, 0.67, 0.75, 0.8, 0.9, 1, 1.1, 1.25, 1.5, 1.75, 2, 2.5, 3, 4, 5]

export function nearestZoomIndex(factor: number): number {
  let best = 0
  let distance = Infinity
  ZOOM_LEVELS.forEach((level, index) => {
    const next = Math.abs(level - factor)
    if (next < distance) {
      distance = next
      best = index
    }
  })
  return best
}

export function stepZoom(factor: number, direction: 'in' | 'out' | 'reset'): number {
  if (direction === 'reset') return 1
  const index = nearestZoomIndex(factor)
  const next = direction === 'in' ? Math.min(ZOOM_LEVELS.length - 1, index + 1) : Math.max(0, index - 1)
  return ZOOM_LEVELS[next]
}

export function zoomPercent(factor: number): string {
  return `${Math.round(factor * 100)}%`
}

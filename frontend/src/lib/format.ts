// How the app writes numbers: English digits with thousands separators, whatever the viewer's locale.
export const fmt = (n: number): string => n.toLocaleString('en-US')

// "1 person", "3 people"
export const plural = (n: number, one: string, many: string): string => `${fmt(n)} ${n === 1 ? one : many}`

// A whole-number percentage, or null when there is nothing to divide by.
export function percent(part: number, whole: number): number | null {
  return whole > 0 ? Math.round((part * 100) / whole) : null
}

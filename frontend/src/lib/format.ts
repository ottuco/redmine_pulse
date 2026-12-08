// How the app writes numbers: English digits with thousands separators, whatever the viewer's locale.
export const fmt = (n: number): string => n.toLocaleString('en-US')

// "1 person", "3 people"
export const plural = (n: number, one: string, many: string): string => `${fmt(n)} ${n === 1 ? one : many}`

// A whole-number percentage, or null when there is nothing to divide by.
export function percent(part: number, whole: number): number | null {
  return whole > 0 ? Math.round((part * 100) / whole) : null
}

// "N days" below two weeks, "N weeks" below two months, else "N months" (the length of a stretch of time).
export function span(days: number): string {
  const a = Math.abs(days)
  if (a < 14) return plural(a, 'day', 'days')
  if (a < 60) return plural(Math.round(a / 7), 'week', 'weeks')
  return plural(Math.round(a / 30), 'month', 'months')
}

// "8 Dec", or "8 Dec 2025" when it is not this year. A date (YYYY-MM-DD) has no time of day, so it is read as is.
export function shortDate(value: string | Date, now: Date = new Date()): string {
  const date = typeof value === 'string' ? new Date(`${value}T00:00:00Z`) : value
  const utc = typeof value === 'string'
  const year = utc ? date.getUTCFullYear() : date.getFullYear()
  return date.toLocaleDateString('en-GB', {
    day: 'numeric',
    month: 'short',
    year: year === now.getFullYear() ? undefined : 'numeric',
    timeZone: utc ? 'UTC' : undefined,
  })
}

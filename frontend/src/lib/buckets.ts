import type { Bucket, Counts } from '@/api/types'

// A part of a stacked bar: a bucket, or 'closed' (initiatives' sub-tickets).
export type Part = Bucket | 'closed'

export const PART_COLOR: Record<Part | 'released', string> = {
  working: 'var(--working)',
  waiting: 'var(--waiting)',
  done: 'var(--done)',
  new: 'var(--new)',
  hold: 'var(--new)',
  other: 'var(--line-2)',
  closed: 'var(--closed)',
  released: 'var(--closed)',
}

// The order the tooltips list every part in, whatever the bar draws.
export const TIP_ORDER: Part[] = ['working', 'waiting', 'done', 'new', 'hold', 'other', 'closed']

export interface Segment { part: Part; n: number }

// The parts a bar draws, in `order`. On hold shares the colour of Not started, so a bar that does not list
// 'hold' draws it inside the 'new' part (as one grey part); a bar whose order omits other parts leaves them out
// (they stay in the total and the tooltip).
export function segments(counts: Counts, order: readonly Part[]): Segment[] {
  const foldHold = order.includes('new') && !order.includes('hold')
  return order
    .map((part) => ({ part, n: (counts[part] ?? 0) + (part === 'new' && foldHold ? (counts.hold ?? 0) : 0) }))
    .filter((s) => s.n > 0)
}

// What the bar draws in all: the shared scale of a set of rows is the largest of these.
export function drawnTotal(counts: Counts, order: readonly Part[]): number {
  return segments(counts, order).reduce((sum, s) => sum + s.n, 0)
}

<script setup lang="ts">
import { computed } from 'vue'
import type { Counts } from '@/api/types'
import { Tooltip, TooltipContent, TooltipTrigger } from '@/components/ui/tooltip'
import { copy } from '@/copy'
import { PART_COLOR, TIP_ORDER, drawnTotal, segments, type Part } from '@/lib/buckets'
import { fmt } from '@/lib/format'

// One horizontal stacked bar: the parts of a row's counts in `order`, thin rounded segments with 2 px gaps. `scale`
// is the largest drawn total of the rows shown together, so every bar of the group is on one scale. A part under
// 1.5 % of its row is too thin to see: it is not drawn (it stays in the tooltip, which lists every part with its
// count). Plain HTML, not a chart: Unovis' stacked bar has no gap between the parts of a stack and no rounding of
// each part, which is the look of these bars.
//
// `variant`: 'default' is 12 px with 4 px corners at the ends; 'thin' is 8 px with fully rounded ends (a row of a
// table); 'tall' is 28 px with the count written inside every part that is wide enough (a panel).
const props = defineProps<{
  counts: Counts
  order: readonly Part[]
  scale: number
  label?: string              // what the bar belongs to, for screen readers ("Task")
  variant?: 'default' | 'thin' | 'tall'
  height?: number             // px, overrides the variant's
}>()

const MIN_SHARE = 0.015
const LABEL_SHARE = 0.08
const LOOKS = {
  default: { height: 12, track: 'rounded-sm', part: 'block min-w-0.5 first:rounded-l-[4px] last:rounded-r-[4px] first:last:rounded-[4px]' },
  thin: { height: 8, track: 'rounded-full', part: 'block min-w-[3px] first:rounded-l-full last:rounded-r-full first:last:rounded-full' },
  tall: {
    height: 28,
    track: 'rounded-sm',
    part: 'flex min-w-0.5 items-center overflow-hidden pl-[7px] text-xs font-semibold first:rounded-l-[4px] last:rounded-r-[4px] first:last:rounded-[4px]',
  },
} as const

const look = computed(() => LOOKS[props.variant ?? 'default'])
const barHeight = computed(() => props.height ?? look.value.height)
const drawn = computed(() => drawnTotal(props.counts, props.order))
const parts = computed(() => segments(props.counts, props.order).filter((s) => s.n / drawn.value >= MIN_SHARE))
// the bar's share of the track; a bar with anything in it is never thinner than 1.5 %
const width = computed(() => (props.scale > 0 && drawn.value > 0 ? Math.max((drawn.value / props.scale) * 100, 1.5) : 0))
const lines = computed(() =>
  TIP_ORDER.filter((part) => (props.counts[part] ?? 0) > 0).map((part) => ({ part, n: props.counts[part] ?? 0 })),
)
const summary = computed(() =>
  [props.label, lines.value.map((l) => `${copy.buckets[l.part]} ${fmt(l.n)}`).join(', ') || copy.overview.noTickets].filter(Boolean).join(': '),
)
// the light grey part takes dark ink, the others white
const textOn = (part: Part) => (part === 'new' || part === 'hold' ? 'var(--ink)' : '#fff')
const showCount = (n: number) => props.variant === 'tall' && n / drawn.value >= LABEL_SHARE
</script>

<template>
  <div class="min-w-0" data-testid="stack-track">
    <Tooltip>
      <TooltipTrigger as-child>
        <div
          v-if="width > 0"
          data-testid="stack"
          role="img"
          tabindex="0"
          :aria-label="summary"
          class="flex gap-0.5"
          :class="look.track"
          :style="{ width: `${width}%`, height: `${barHeight}px` }"
        >
          <i
            v-for="s in parts"
            :key="s.part"
            class="h-full not-italic"
            :class="look.part"
            :style="{ flex: s.n, background: PART_COLOR[s.part], color: textOn(s.part) }"
          >{{ showCount(s.n) ? fmt(s.n) : '' }}</i>
        </div>
        <div v-else data-testid="stack" role="img" tabindex="0" :aria-label="summary" class="rounded-sm border-b border-line-2" :style="{ height: `${barHeight}px` }" />
      </TooltipTrigger>
      <TooltipContent side="top" align="start">
        <span class="block leading-snug">
          <span v-for="line in lines" :key="line.part" class="block">
            <span :style="{ color: PART_COLOR[line.part] }" aria-hidden="true">&#9632;</span> {{ copy.buckets[line.part] }}: <b>{{ fmt(line.n) }}</b>
          </span>
          <span v-if="!lines.length" class="block">{{ copy.overview.noTickets }}</span>
        </span>
      </TooltipContent>
    </Tooltip>
  </div>
</template>

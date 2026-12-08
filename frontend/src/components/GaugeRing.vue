<script setup lang="ts">
import { computed, ref } from 'vue'
import { useElementSize } from '@vueuse/core'
import VisDonut from '@unovis/vue/components/donut'
import VisSingleContainer from '@unovis/vue/containers/single-container'
import { Tooltip, TooltipContent, TooltipTrigger } from '@/components/ui/tooltip'

// A ratio against a limit: a 240 degree ring (from -120 to 120 degrees, open at the bottom) with a track and a value arc,
// the value in the middle, a title and one line of text under it. `value` is in the ring's own units (`max` is a full
// ring, so a closing pace of 100 % on a 0-200 scale fills half of it); `mark` puts a tick at that value. A null
// value (nothing to divide by) shows a dash and an empty ring.
const props = withDefaults(
  defineProps<{
    value: number | null
    max?: number
    mark?: number
    label: string                // what the ring shows in its middle ("42%", "3/5")
    title: string
    text: string
    tip: string
    id?: string
  }>(),
  { max: 100 },
)

// The ring is drawn for a 130 px square and scales down with its column (a narrow column must not cut it).
const FULL = 130
const box = ref<HTMLElement | null>(null)
const { width } = useElementSize(box)
const SIZE = computed(() => (width.value > 0 ? Math.min(FULL, Math.floor(width.value)) : FULL))
const unit = computed(() => SIZE.value / FULL)
const RADIUS = computed(() => 58 * unit.value)
const ARC = computed(() => Math.max(6, 9 * unit.value))
const RANGE: [number, number] = [(-2 * Math.PI) / 3, (2 * Math.PI) / 3]

const shown = computed(() => (props.value === null ? '–' : props.label))
const fraction = computed(() => (props.value === null || props.max <= 0 ? 0 : Math.min(Math.max(props.value / props.max, 0), 1)))
// the value arc and, after it, an invisible rest of the ring
const data = computed(() => [{ v: fraction.value }, { v: 1 - fraction.value }])
const tick = computed(() => {
  if (props.mark === undefined || props.max <= 0) return null
  const a = RANGE[0] + (RANGE[1] - RANGE[0]) * (props.mark / props.max)   // from the top, clockwise
  const c = SIZE.value / 2
  const point = (r: number) => ({ x: c + r * Math.sin(a), y: c - r * Math.cos(a) })
  const from = point(RADIUS.value - ARC.value - 4)
  const to = point(RADIUS.value + 4)
  return { x1: from.x, y1: from.y, x2: to.x, y2: to.y }
})
const color = (_: unknown, i: number) => (i === 0 ? 'var(--working)' : 'transparent')
const value = (d: { v: number }) => d.v
</script>

<template>
  <div :data-testid="id ? `gauge-${id}` : undefined" class="text-left">
    <div ref="box" class="w-full max-w-[130px]">
    <Tooltip>
      <TooltipTrigger as-child>
        <div
          role="img"
          tabindex="0"
          :aria-label="`${title}: ${shown}`"
          class="gauge-ring relative w-full overflow-hidden rounded-md"
          :style="{ '--vis-donut-background-color': 'var(--track)', height: `${SIZE * (100 / FULL)}px` }"
        >
          <VisSingleContainer :data="data" :width="SIZE" :height="SIZE" :duration="0">
            <VisDonut
              :value="value"
              :color="color"
              :angle-range="RANGE"
              :arc-width="ARC"
              :radius="RADIUS"
              :corner-radius="4"
              :show-background="true"
              :show-empty-segments="false"
            />
          </VisSingleContainer>
          <svg v-if="tick" :width="SIZE" :height="SIZE" class="pointer-events-none absolute top-0 left-0" aria-hidden="true">
            <line v-bind="tick" stroke="var(--ink)" stroke-width="1.5" />
          </svg>
          <span
            class="num pointer-events-none absolute inset-x-0 text-center leading-none text-ink"
            :style="{ top: `${SIZE * (50 / FULL)}px`, fontSize: `${25 * unit}px` }"
            aria-hidden="true"
          >{{ shown }}</span>
        </div>
      </TooltipTrigger>
      <TooltipContent side="top">{{ tip }}</TooltipContent>
    </Tooltip>
    </div>
    <h3 class="mt-1 mb-0.5 text-sm font-semibold">{{ title }}</h3>
    <p class="m-0 max-w-[24ch] text-[12.5px] text-ink-2">{{ text }}</p>
  </div>
</template>

<script setup lang="ts">
import { computed } from 'vue'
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

const SIZE = 130                 // the ring's square, px
const RADIUS = 58
const ARC = 9
const RANGE: [number, number] = [(-2 * Math.PI) / 3, (2 * Math.PI) / 3]

const shown = computed(() => (props.value === null ? '–' : props.label))
const fraction = computed(() => (props.value === null || props.max <= 0 ? 0 : Math.min(Math.max(props.value / props.max, 0), 1)))
// the value arc and, after it, an invisible rest of the ring
const data = computed(() => [{ v: fraction.value }, { v: 1 - fraction.value }])
const tick = computed(() => {
  if (props.mark === undefined || props.max <= 0) return null
  const a = RANGE[0] + (RANGE[1] - RANGE[0]) * (props.mark / props.max)   // from the top, clockwise
  const point = (r: number) => ({ x: SIZE / 2 + r * Math.sin(a), y: SIZE / 2 - r * Math.cos(a) })
  const from = point(RADIUS - ARC - 4)
  const to = point(RADIUS + 4)
  return { x1: from.x, y1: from.y, x2: to.x, y2: to.y }
})
const color = (_: unknown, i: number) => (i === 0 ? 'var(--working)' : 'transparent')
const value = (d: { v: number }) => d.v
</script>

<template>
  <div :data-testid="id ? `gauge-${id}` : undefined" class="text-left">
    <Tooltip>
      <TooltipTrigger as-child>
        <div
          role="img"
          tabindex="0"
          :aria-label="`${title}: ${shown}`"
          class="gauge-ring relative h-[100px] w-[130px] max-w-full overflow-hidden rounded-md"
          style="--vis-donut-background-color: var(--track)"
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
          <span class="num pointer-events-none absolute inset-x-0 top-[50px] text-center text-[25px] leading-none text-ink" aria-hidden="true">{{ shown }}</span>
        </div>
      </TooltipTrigger>
      <TooltipContent side="top">{{ tip }}</TooltipContent>
    </Tooltip>
    <h3 class="mt-1 mb-0.5 text-sm font-semibold">{{ title }}</h3>
    <p class="m-0 max-w-[24ch] text-[12.5px] text-ink-2">{{ text }}</p>
  </div>
</template>

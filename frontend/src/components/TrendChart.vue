<script setup lang="ts">
import { computed, ref } from 'vue'
import VisAxis from '@unovis/vue/components/axis'
import VisCrosshair from '@unovis/vue/components/crosshair'
import VisLine from '@unovis/vue/components/line'
import VisScatter from '@unovis/vue/components/scatter'
import VisTooltip from '@unovis/vue/components/tooltip'
import VisXYContainer from '@unovis/vue/containers/xy-container'
import type { Overview } from '@/api/types'
import { copy } from '@/copy'
import { fmt } from '@/lib/format'

// Opened and closed tickets per week over the last 8 weeks (Unovis): closed in blue, opened in grey, the current,
// partial week dashed, the last values labelled at the end of the lines, a crosshair with a tooltip on hover.
// Nothing animates. The weeks are also in a table for screen readers.
const props = defineProps<{ weeks: Overview['weeks'] }>()

interface Point { i: number; start: string; opened: number; closed: number; partial: boolean }
const points = computed<Point[]>(() => props.weeks.map((w, i) => ({ ...w, i })))
const last = computed(() => points.value.slice(-1))
const partial = computed(() => points.value.length > 1 && points.value[points.value.length - 1].partial)
// the solid lines end before the partial week; a dashed piece joins its last point
const solid = computed(() => (partial.value ? points.value.slice(0, -1) : points.value))
const dashed = computed(() => (partial.value ? points.value.slice(-2) : []))

// a top that is a round step times four, so the grid lines fall on whole numbers
const step = computed(() => {
  const top = Math.max(1, ...props.weeks.flatMap((w) => [w.opened, w.closed]))
  const raw = top / 4
  const base = 10 ** Math.floor(Math.log10(raw))
  // whole numbers only: a tick of 2.5 tickets means nothing
  return Math.max(1, [1, 2, 5, 10].map((m) => m * base).find((s) => s >= raw) ?? raw)
})
const yTicks = computed(() => [0, 1, 2, 3, 4].map((k) => k * step.value))
const xTicks = computed(() => points.value.filter((p) => p.i % 2 === 1 || p.i === points.value.length - 1).map((p) => p.i))

const MONTHS = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec']
// "2026-11-10" -> "10 Nov", read as written (no time zone: the date is already the viewer's)
const day = (iso: string) => `${Number(iso.slice(8, 10))} ${MONTHS[Number(iso.slice(5, 7)) - 1]}`

// The end labels sit to the right of the lines; when the two last values are closer than LABEL_GAP px on screen, one
// goes above its point and the other below, so they never touch. The plot's height comes from the container.
const LABEL_GAP = 14
const plotHeight = ref(0)
function onRender(_svg: SVGSVGElement, _margin: unknown, _bleed: unknown, _w: number, _h: number, _cw: number, componentHeight: number) {
  if (Math.abs(componentHeight - plotHeight.value) > 0.5) plotHeight.value = componentHeight
}
const crowded = computed(() => {
  const p = last.value[0]
  return !!p && plotHeight.value > 0 && (Math.abs(p.closed - p.opened) / (step.value * 4)) * plotHeight.value < LABEL_GAP
})
// the series with the higher value takes the top (a tie: opened on top)
const openedLabel = computed(() => (!crowded.value ? 'right' : last.value[0].opened >= last.value[0].closed ? 'top' : 'bottom'))
const closedLabel = computed(() => (!crowded.value ? 'right' : last.value[0].opened >= last.value[0].closed ? 'bottom' : 'top'))

const x = (p: Point) => p.i
const closed = (p: Point) => p.closed
const opened = (p: Point) => p.opened
const tooltip = (p: Point) =>
  `${copy.overview.trend.week} <b>${day(p.start)}</b>${p.partial ? ` (${copy.overview.trend.sofar})` : ''}<br>` +
  `${copy.overview.trend.closed} <b>${fmt(p.closed)}</b>, ${copy.overview.trend.opened.toLowerCase()} <b>${fmt(p.opened)}</b>`
const tickX = (i: number | Date) => (typeof i === 'number' && points.value[i] ? day(points.value[i].start) : '')
const tickY = (v: number | Date) => (typeof v === 'number' ? fmt(v) : '')
</script>

<template>
  <div data-testid="trend" class="trend">
    <ul class="m-0 mt-2 flex list-none flex-wrap gap-4 p-0 text-[12.5px] text-ink-2" aria-hidden="true">
      <li class="flex items-center gap-1.5"><span class="inline-block h-0.5 w-3.5 rounded-sm bg-working" />{{ copy.overview.trend.closed }}</li>
      <li class="flex items-center gap-1.5"><span class="inline-block h-0.5 w-3.5 rounded-sm bg-ink-3" />{{ copy.overview.trend.opened }}</li>
    </ul>
    <div class="mt-1" role="img" :aria-label="copy.overview.trend.label">
      <!-- no data on the container: each component takes its own (the container's would override them all) -->
      <VisXYContainer
        :height="190"
        :duration="0"
        :margin="{ top: 12, right: 78, bottom: 4, left: 0 }"
        :x-domain="[0, Math.max(1, points.length - 1)]"
        :y-domain="[0, step * 4]"
        :on-render-complete="onRender"
      >
        <VisLine :data="solid" :x="x" :y="opened" color="var(--ink-3)" :line-width="2" :duration="0" />
        <VisLine :data="solid" :x="x" :y="closed" color="var(--working)" :line-width="2" :duration="0" />
        <VisLine v-if="dashed.length" :data="dashed" :x="x" :y="opened" color="var(--ink-3)" :line-width="2" :line-dash-array="[4, 4]" :duration="0" />
        <VisLine v-if="dashed.length" :data="dashed" :x="x" :y="closed" color="var(--working)" :line-width="2" :line-dash-array="[4, 4]" :duration="0" />
        <VisScatter
          :data="last"
          :x="x"
          :y="opened"
          :size="7"
          color="var(--ink-3)"
          :label="(p: Point) => `${copy.overview.trend.opened} ${fmt(p.opened)}`"
          label-color="var(--ink-2)"
          :label-position="openedLabel"
          :label-hide-overlapping="false"
        />
        <VisScatter
          :data="last"
          :x="x"
          :y="closed"
          :size="7"
          color="var(--working)"
          :label="(p: Point) => `${copy.overview.trend.closed} ${fmt(p.closed)}`"
          label-color="var(--ink)"
          :label-position="closedLabel"
          :label-hide-overlapping="false"
        />
        <VisAxis type="y" :tick-values="yTicks" :tick-format="tickY" :grid-line="true" :tick-line="false" :domain-line="false" />
        <VisAxis type="x" :tick-values="xTicks" :tick-format="tickX" :grid-line="false" :tick-line="false" :domain-line="true" />
        <VisCrosshair :data="points" :x="x" :y="[closed, opened]" :color="['var(--working)', 'var(--ink-3)']" :template="tooltip" :circle-radius="4" />
        <VisTooltip class-name="glance-tip" />
      </VisXYContainer>
    </div>
    <table class="sr-only">
      <caption>{{ copy.overview.trend.label }}</caption>
      <thead><tr><th>{{ copy.overview.trend.tableWeek }}</th><th>{{ copy.overview.trend.closed }}</th><th>{{ copy.overview.trend.opened }}</th></tr></thead>
      <tbody>
        <tr v-for="p in points" :key="p.start"><td>{{ day(p.start) }}</td><td>{{ p.closed }}</td><td>{{ p.opened }}</td></tr>
      </tbody>
    </table>
  </div>
</template>

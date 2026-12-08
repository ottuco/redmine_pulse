<script setup lang="ts">
import { computed } from 'vue'
import type { RouteLocationRaw } from 'vue-router'
import { RouterLink, useRouter } from 'vue-router'
import type { Counts, Num } from '@/api/types'
import { drawnTotal, type Part } from '@/lib/buckets'
import NumLink from './NumLink.vue'
import StackBar from './StackBar.vue'

export interface BarRow {
  key: string | number
  label: string
  sublabel?: string
  counts: Counts
  total: Num                      // the number at the end of the row, a link to the list behind it
  to?: RouteLocationRaw           // the row opens this page of the app (label link; a click on the row works too)
  note?: boolean                  // the `note` slot is shown under this row
}

// Rows of horizontal stacked bars on one shared scale (the largest row fills the track). The `note` slot adds a line
// under the bar of a row marked `note` (for example the Security task facts).
const props = defineProps<{ rows: BarRow[]; order: readonly Part[]; empty?: string }>()
defineSlots<{ note?: (props: { row: BarRow }) => unknown }>()

const scale = computed(() => Math.max(0, ...props.rows.map((row) => drawnTotal(row.counts, props.order))))
const router = useRouter()

// A click anywhere on a row that opens a page does so; links and the bar's own keyboard stop keep working as they are.
function open(row: BarRow, event: MouseEvent) {
  if (!row.to || (event.target as HTMLElement).closest('a, button')) return
  void router.push(row.to)
}
</script>

<template>
  <div>
    <p v-if="!rows.length" class="py-3 text-ink-2">{{ empty }}</p>
    <div
      v-for="row in rows"
      :key="row.key"
      data-testid="bar-row"
      class="grid grid-cols-[110px_minmax(0,1fr)_44px] items-center gap-x-3.5 border-line py-[9px] not-first:border-t sm:grid-cols-[172px_minmax(0,1fr)_56px]"
      :class="row.to ? 'cursor-pointer' : ''"
      @click="open(row, $event)"
    >
      <div class="min-w-0 font-medium">
        <RouterLink v-if="row.to" :to="row.to" class="block truncate rounded-sm text-inherit no-underline hover:underline hover:underline-offset-[3px]" :title="row.label">
          {{ row.label }}
          <small v-if="row.sublabel" class="block truncate text-xs font-normal text-ink-2">{{ row.sublabel }}</small>
        </RouterLink>
        <template v-else>
          <span class="block truncate" :title="row.label">{{ row.label }}</span>
          <small v-if="row.sublabel" class="block truncate text-xs font-normal text-ink-2">{{ row.sublabel }}</small>
        </template>
      </div>
      <StackBar :counts="row.counts" :order="order" :scale="scale" :label="row.label" />
      <div data-testid="bar-total" class="text-right font-semibold tabular-nums"><NumLink :num="row.total" /></div>
      <div v-if="row.note" class="col-span-2 col-start-2 -mt-0.5 text-[12.5px] text-ink-2">
        <slot name="note" :row="row" />
      </div>
    </div>
  </div>
</template>

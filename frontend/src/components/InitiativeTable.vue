<script setup lang="ts">
import { computed } from 'vue'
import type { RouteLocationRaw } from 'vue-router'
import { RouterLink } from 'vue-router'
import type { Initiative } from '@/api/types'
import { copy } from '@/copy'
import { fmt, percent } from '@/lib/format'
import type { Part } from '@/lib/buckets'
import { drawnTotal } from '@/lib/buckets'
import HealthBadge from './HealthBadge.vue'
import StackBar from './StackBar.vue'
import TargetCell from './TargetCell.vue'

// One table of one status group. The columns are fixed (30/17/12/10/21/10 %) and the same in every group, so the
// tables line up one under the other. A row opens the initiative's side panel: its name is the link (keyboard and
// screen readers), a click anywhere else on the row does the same.
const props = defineProps<{
  status: string
  items: Initiative[]
  days: number
  to: (id: number) => RouteLocationRaw
}>()
const emit = defineEmits<{ open: [id: number] }>()

// Sub-tickets, left to right: finished ones first.
const ORDER: Part[] = ['closed', 'done', 'working', 'waiting', 'new']
// Below 640 px only Initiative, Target and Health stay (the others are secondary), and the columns widen to fill the width.
const COLS = [
  { width: '30%', narrow: 'max-sm:w-[44%]!' }, { width: '17%', narrow: 'max-sm:hidden' }, { width: '12%', narrow: 'max-sm:w-[30%]!' },
  { width: '10%', narrow: 'max-sm:w-[26%]!' }, { width: '21%', narrow: 'max-sm:hidden' }, { width: '10%', narrow: 'max-sm:hidden' },
]
const HIDE = 'max-sm:hidden'
const heads = computed(() => [
  copy.initiatives.cols.initiative, copy.initiatives.cols.stage, copy.initiatives.cols.target,
  copy.initiatives.cols.health, copy.initiatives.cols.subs, copy.initiatives.cols.updates(props.days),
])

const firstName = (name: string | null) => (name ? name.split(' ')[0] : '')
const byline = (item: Initiative) => [firstName(item.owner), item.impact].filter(Boolean).join(', ')

function onRowClick(id: number, event: MouseEvent) {
  if ((event.target as HTMLElement).closest('a, button')) return
  emit('open', id)
}
</script>

<template>
  <div>
    <table class="mt-2.5 w-full table-fixed border-collapse">
      <caption class="sr-only">{{ copy.initiatives.caption(status) }}</caption>
      <colgroup>
        <col v-for="(col, i) in COLS" :key="i" :style="{ width: col.width }" :class="col.narrow" />
      </colgroup>
      <thead>
        <tr>
          <th
            v-for="(head, i) in heads"
            :key="i"
            scope="col"
            class="border-b border-line-2 pr-3 pb-2 align-bottom text-[12.5px] font-medium text-balance text-ink-2"
            :class="[i === 5 ? 'text-right' : 'text-left', COLS[i].narrow === HIDE ? HIDE : '']"
          >{{ head }}</th>
        </tr>
      </thead>
      <tbody>
        <tr
          v-for="item in items"
          :key="item.id"
          data-testid="initiative-row"
          class="cursor-pointer hover:bg-[#fafafb] focus-within:bg-[#fafafb]"
          @click="onRowClick(item.id, $event)"
        >
          <td class="border-b border-line py-3 pr-3 align-middle">
            <RouterLink
              :to="to(item.id)"
              :title="item.subject"
              :data-initiative-link="item.id"
              data-testid="initiative-name"
              class="block truncate rounded-sm font-semibold text-inherit no-underline hover:underline hover:underline-offset-[3px]"
            >{{ item.subject }}</RouterLink>
            <small class="block min-h-[1.45em] truncate text-[12.5px] text-ink-2">{{ byline(item) }}</small>
          </td>
          <td class="border-b border-line py-3 pr-3 align-middle whitespace-nowrap max-sm:hidden" data-testid="initiative-stage">
            <span v-if="item.stage" class="block truncate">{{ item.stage }}</span>
            <span v-else class="block text-[12.5px] text-ink-3">{{ copy.initiatives.notSet }}</span>
            <small v-if="item.next_stage" class="block truncate text-[12.5px] text-ink-3">{{ copy.initiatives.next(item.next_stage) }}</small>
          </td>
          <td class="border-b border-line py-3 pr-3 align-middle"><TargetCell :target="item.target" :late-days="item.late_days" /></td>
          <td class="border-b border-line py-3 pr-3 align-middle"><HealthBadge :health="item.health" /></td>
          <td class="border-b border-line py-3 pr-3 align-middle max-sm:hidden" data-testid="initiative-subs">
            <template v-if="item.subs.total > 0">
              <StackBar
                variant="thin"
                :counts="item.subs.counts"
                :order="ORDER"
                :scale="drawnTotal(item.subs.counts, ORDER)"
                :label="copy.initiatives.subLabel"
                class="mb-1"
              />
              <span class="text-[12.5px] text-ink-2">{{ copy.initiatives.closedShare(percent(item.subs.counts.closed ?? 0, item.subs.total) ?? 0, item.subs.total) }}</span>
            </template>
            <span v-else class="text-[12.5px] text-ink-3">{{ copy.initiatives.noSubs }}</span>
          </td>
          <td
            class="border-b border-line py-3 pr-3 text-right align-middle max-sm:hidden"
            :class="item.updates ? '' : 'text-ink-3'"
            data-testid="initiative-updates"
          >{{ fmt(item.updates) }}</td>
        </tr>
      </tbody>
    </table>
  </div>
</template>

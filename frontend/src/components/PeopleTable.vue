<script setup lang="ts">
import { computed } from 'vue'
import type { Person } from '@/api/types'
import { copy } from '@/copy'
import { drawnTotal, type Part } from '@/lib/buckets'
import NumLink from './NumLink.vue'
import StackBar from './StackBar.vue'

// People with their open tickets, in the order given (most worked on first). One stacked bar per person on one shared
// scale: the person with the most tickets in the list fills the track. Below 640 px only the person and the two
// counts that matter most stay (the bar, Finished and Untouched are secondary), so the table never scrolls sideways.
const props = defineProps<{ people: Person[]; roleLabels: Record<string, string>; days: number }>()

const ORDER: Part[] = ['working', 'waiting', 'done', 'new']
const scale = computed(() => Math.max(0, ...props.people.map((person) => drawnTotal(person.counts, ORDER))))

const HIDE = 'max-sm:hidden'
const cols = [
  { width: '27%', narrow: 'max-sm:w-[56%]!', right: false }, { width: '33%', narrow: HIDE, right: false },
  { width: '10%', narrow: 'max-sm:w-[22%]!', right: true }, { width: '10%', narrow: 'max-sm:w-[22%]!', right: true },
  { width: '10%', narrow: HIDE, right: true }, { width: '10%', narrow: HIDE, right: true },
]
const heads = computed(() => {
  const c = copy.team.cols
  return [c.person, c.open, c.working, c.waiting, c.finished(props.days), c.stale]
})
</script>

<template>
  <table data-testid="people-table" class="mt-2.5 w-full table-fixed border-collapse">
    <caption class="sr-only">{{ copy.team.caption }}</caption>
    <colgroup>
      <col v-for="(col, i) in cols" :key="i" :style="{ width: col.width }" :class="col.narrow" />
    </colgroup>
    <thead>
      <tr>
        <th
          v-for="(head, i) in heads"
          :key="i"
          scope="col"
          class="border-b border-line-2 pr-3 pb-2 align-bottom text-[12.5px] font-medium text-balance text-ink-2"
          :class="[cols[i].right ? 'text-right' : 'text-left', cols[i].narrow === HIDE ? HIDE : '']"
        >{{ head }}</th>
      </tr>
    </thead>
    <tbody>
      <tr v-for="person in people" :key="person.id" data-testid="person-row" :data-person="person.name" :class="person.me ? 'bg-[#f7fafd]' : ''">
        <td class="border-b border-line py-3 pr-3 pl-0 align-middle">
          <div class="flex min-w-0 items-center gap-1">
            <span class="truncate font-semibold" data-testid="person-name" :title="person.name">{{ person.name }}</span>
            <span v-if="person.me" data-testid="you" class="shrink-0 rounded-full bg-track px-[7px] py-px text-[11px] font-semibold text-blue-deep">{{ copy.team.you }}</span>
          </div>
          <small class="block truncate text-[12.5px] text-ink-2">{{ roleLabels[person.role] ?? person.role }}</small>
        </td>
        <td :class="HIDE" class="border-b border-line py-3 pr-5 align-middle">
          <StackBar :counts="person.counts" :order="ORDER" :scale="scale" :label="person.name" />
        </td>
        <td data-testid="person-working" class="border-b border-line py-3 pr-3 text-right align-middle tabular-nums"><NumLink :num="person.working" /></td>
        <td data-testid="person-waiting" class="border-b border-line py-3 pr-3 text-right align-middle tabular-nums"><NumLink :num="person.waiting" /></td>
        <td data-testid="person-finished" :class="HIDE" class="border-b border-line py-3 pr-3 text-right align-middle tabular-nums"><NumLink :num="person.finished" /></td>
        <td data-testid="person-stale" :class="[HIDE, person.stale_30d.n ? '' : 'text-ink-3']" class="border-b border-line py-3 pr-3 text-right align-middle tabular-nums"><NumLink :num="person.stale_30d" /></td>
      </tr>
    </tbody>
  </table>
</template>

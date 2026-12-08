<script setup lang="ts">
import { computed } from 'vue'
import { XIcon } from '@lucide/vue'
import { DialogClose } from 'reka-ui'
import type { Initiative } from '@/api/types'
import { Sheet, SheetContent, SheetDescription, SheetTitle } from '@/components/ui/sheet'
import { copy } from '@/copy'
import { PART_COLOR, TIP_ORDER, drawnTotal, type Part } from '@/lib/buckets'
import { fmt, shortDate } from '@/lib/format'
import HealthBadge from './HealthBadge.vue'
import StackBar from './StackBar.vue'
import TargetCell from './TargetCell.vue'

// The side panel of one initiative (right side, 460 px): its details, a bar of its sub-tickets with the counts, the
// projects they are in, and a link to the initiative in Redmine. Escape and a click on the scrim close it; the page
// decides what closing means (the address) and where the focus goes back to.
const props = defineProps<{ initiative: Initiative; open: boolean; days: number }>()
defineEmits<{ close: []; 'close-focus': [event: Event] }>()

const p = copy.initiatives.panel
const ORDER: Part[] = ['closed', 'done', 'working', 'waiting', 'new']
const counts = computed(() => props.initiative.subs.counts)
const scale = computed(() => drawnTotal(counts.value, ORDER))
// every part with something in it, the bar's own parts first, then what the bar only counts (hold, other)
const legend = computed(() =>
  [...ORDER, ...TIP_ORDER.filter((part) => !ORDER.includes(part))]
    .map((part) => ({ part, n: counts.value[part] ?? 0 }))
    .filter((line) => line.n > 0),
)
const stage = computed(() => {
  const { stage, next_stage: next } = props.initiative
  if (!stage) return next ? copy.initiatives.next(next) : copy.initiatives.notSet
  return next ? p.stageNext(stage, next) : stage
})
const last = computed(() => (props.initiative.last_activity ? shortDate(new Date(props.initiative.last_activity)) : null))
</script>

<template>
  <Sheet :open="open" @update:open="(value: boolean) => { if (!value) $emit('close') }">
    <SheetContent
      side="right"
      :show-close-button="false"
      class="w-full gap-0 overflow-y-auto border-line p-0 data-[side=right]:w-full data-[side=right]:sm:max-w-[460px]"
      data-testid="initiative-panel"
      @close-auto-focus="$emit('close-focus', $event)"
    >
      <div class="px-[30px] pt-7 pb-8">
        <DialogClose as-child>
          <button
            type="button"
            class="absolute top-[18px] right-[18px] flex size-8 items-center justify-center rounded-full bg-wash text-ink hover:bg-line"
          >
            <XIcon class="size-4" aria-hidden="true" />
            <span class="sr-only">{{ copy.close }}</span>
          </button>
        </DialogClose>

        <a :href="initiative.url" target="_blank" rel="noopener" class="text-[13px] text-ink-2 hover:text-ink hover:underline">{{ p.redmine(initiative.id) }}</a>
        <SheetTitle class="mt-1.5 pr-10 text-[22px] leading-tight font-semibold tracking-[-0.005em] break-words">{{ initiative.subject }}</SheetTitle>
        <SheetDescription class="sr-only">{{ p.about(initiative.status.name) }}</SheetDescription>

        <dl data-testid="panel-details" class="my-[22px] grid grid-cols-[120px_minmax(0,1fr)] gap-x-3.5 gap-y-2.5 text-[13.5px]">
          <dt class="text-ink-2">{{ p.owner }}</dt>
          <dd class="m-0 font-medium">{{ initiative.owner ?? copy.initiatives.notSet }}</dd>
          <dt class="text-ink-2">{{ p.status }}</dt>
          <dd class="m-0 font-medium">{{ initiative.status.name }}</dd>
          <dt class="text-ink-2">{{ p.stage }}</dt>
          <dd class="m-0 font-medium">{{ stage }}</dd>
          <dt class="text-ink-2">{{ p.target }}</dt>
          <dd class="m-0 font-medium"><TargetCell :target="initiative.target" :late-days="initiative.late_days" /></dd>
          <dt class="text-ink-2">{{ p.health }}</dt>
          <dd class="m-0 font-medium"><HealthBadge :health="initiative.health" /></dd>
          <dt class="text-ink-2">{{ p.impact }}</dt>
          <dd class="m-0 font-medium">{{ initiative.impact ?? copy.initiatives.notSet }}</dd>
          <dt class="text-ink-2">{{ p.updates(days) }}</dt>
          <dd class="m-0 font-medium">{{ p.updatesValue(initiative.updates, last) }}</dd>
        </dl>

        <section data-testid="panel-subs">
          <h3 class="m-0 text-sm font-semibold">{{ p.subs }} <span class="font-medium text-ink-2">{{ fmt(initiative.subs.total) }}</span></h3>
          <template v-if="initiative.subs.total > 0">
            <StackBar variant="tall" :counts="counts" :order="ORDER" :scale="scale" :label="p.subs" class="mt-2.5" />
            <ul class="m-0 mt-2.5 flex list-none flex-wrap gap-x-4 gap-y-1 p-0 text-[12.5px] text-ink-2">
              <li v-for="line in legend" :key="line.part" class="flex items-center gap-1.5">
                <span class="inline-block size-2.5 rounded-[3px]" :style="{ background: PART_COLOR[line.part] }" aria-hidden="true" />{{ copy.buckets[line.part] }}
                <b class="font-semibold text-ink">{{ fmt(line.n) }}</b>
              </li>
            </ul>
          </template>
          <p v-else class="mt-2.5 text-ink-2">{{ p.noSubs }}</p>
        </section>

        <section v-if="initiative.projects.length" data-testid="panel-projects" class="mt-6">
          <h3 class="m-0 text-sm font-semibold">{{ p.projects }}</h3>
          <ul class="m-0 mt-2.5 flex list-none flex-wrap gap-1.5 p-0">
            <li v-for="name in initiative.projects" :key="name" class="rounded-full border border-line-2 px-[11px] py-1 text-[12.5px] font-medium">{{ name }}</li>
          </ul>
        </section>
      </div>
    </SheetContent>
  </Sheet>
</template>

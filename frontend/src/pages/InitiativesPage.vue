<script setup lang="ts">
import { computed, nextTick, ref, watch } from 'vue'
import type { RouteLocationRaw } from 'vue-router'
import { useRouter } from 'vue-router'
import type { Initiative } from '@/api/types'
import BucketLegend from '@/components/BucketLegend.vue'
import InitiativePanel from '@/components/InitiativePanel.vue'
import InitiativeTable from '@/components/InitiativeTable.vue'
import { useFilters } from '@/composables/useFilters'
import { usePageData } from '@/composables/usePageData'
import { copy } from '@/copy'
import type { Part } from '@/lib/buckets'
import { fmt } from '@/lib/format'

// `id` is the open initiative of /initiatives/:id (its side panel). An id that is not in the answer (an initiative
// the viewer cannot open, or no such one) shows no panel and leaves the address.
const props = defineProps<{ id?: string }>()

const { data } = usePageData('initiatives')
const router = useRouter()
const filters = useFilters()
const c = copy.initiatives

const LEGEND: Part[] = ['closed', 'done', 'working', 'waiting', 'new']
const days = computed(() => data.value?.meta.days ?? filters.days)
const visible = computed(() => data.value?.visible ?? false)
const all = computed<Initiative[]>(() => (data.value?.groups ?? []).flatMap((group) => group.items))

// --- the impact filter (client side): null is All
const impact = ref<string | null>(null)
const impacts = computed(() => data.value?.impacts ?? [])
const activeImpact = computed(() => (impact.value !== null && impacts.value.includes(impact.value) ? impact.value : null))
const groups = computed(() =>
  (data.value?.groups ?? [])
    .map((group) => ({ ...group, items: group.items.filter((item) => activeImpact.value === null || item.impact === activeImpact.value) }))
    .filter((group) => group.items.length > 0),
)
const lede = computed(() => {
  const counts = (data.value?.groups ?? []).filter((group) => group.items.length > 0).map((group) => ({ name: group.status.name, n: group.items.length }))
  return counts.length ? c.lede(counts) : c.none
})

// --- the callout
const facts = computed(() => data.value?.facts)

// --- the side panel
const listRoute = (): RouteLocationRaw => ({ path: '/initiatives', query: filters.query() })
const toInitiative = (id: number): RouteLocationRaw => ({ path: `/initiatives/${id}`, query: filters.query() })
const selected = computed(() => (props.id ? all.value.find((item) => String(item.id) === props.id) ?? null : null))
// the last one shown stays in the panel while it slides out
const shown = ref<Initiative | null>(null)
watch(selected, (item) => { if (item) shown.value = item }, { immediate: true })

watch(
  [() => props.id, data],
  () => {
    if (props.id && data.value && !selected.value) void router.replace(listRoute())
  },
  { immediate: true },
)

const open = (id: number) => void router.push(toInitiative(id))
// replace, not push: Back from the list should leave the page, not reopen the panel just closed
const close = () => void router.replace(listRoute())

// Closing puts the focus back on the row that opened the panel.
async function restoreFocus(event: Event) {
  const id = shown.value?.id
  if (id === undefined) return
  event.preventDefault()
  await nextTick()
  document.querySelector<HTMLElement>(`[data-initiative-link="${id}"]`)?.focus()
}
</script>

<template>
  <div>
    <div class="flex flex-wrap items-end justify-between gap-6">
      <div>
        <h1 class="text-[30px] leading-[1.15] font-semibold tracking-[-0.02em]">{{ copy.pages.initiatives }}</h1>
        <p v-if="data && visible" class="mt-2 max-w-[70ch] text-[15.5px] text-ink-2">{{ lede }}</p>
      </div>
      <div v-if="visible && impacts.length" data-testid="impact-chips" role="group" :aria-label="c.impact.label" class="flex flex-wrap gap-1.5">
        <button
          v-for="name in [null, ...impacts]"
          :key="name ?? 'all'"
          type="button"
          :aria-pressed="activeImpact === name"
          class="cursor-pointer rounded-full border border-line-2 bg-white px-[11px] py-1 text-[12.5px] font-medium aria-pressed:border-ink aria-pressed:bg-ink aria-pressed:text-white"
          @click="impact = name"
        >{{ name ?? c.impact.all }}</button>
      </div>
    </div>

    <p v-if="data && !visible" data-testid="cannot-open" class="mt-6 max-w-[52ch] text-[15px] text-ink-2">{{ c.cantOpen }}</p>

    <template v-else-if="data && facts">
      <div
        v-if="facts.total > 0"
        data-testid="callout"
        class="mt-[26px] grid gap-x-10 gap-y-5 rounded-[18px] bg-wash px-5 py-6 sm:px-7 min-[1000px]:grid-cols-2"
      >
        <div class="flex flex-col items-start gap-2 sm:flex-row sm:items-center sm:gap-5">
          <span class="num text-[44px] leading-none whitespace-nowrap">{{ facts.active > 0 ? `${fmt(facts.late_active)} of ${fmt(facts.active)}` : '–' }}</span>
          <p v-if="facts.active === 0" class="m-0 max-w-[44ch] text-ink-2">{{ c.callout.noActive }}</p>
          <p v-else class="m-0 max-w-[44ch] text-ink-2">
            <strong class="font-semibold text-ink">{{ c.callout.late(facts.active) }}</strong><template v-if="facts.late_active > 0">{{ c.callout.lateHealthy(facts.late_active, facts.late_healthy) }}</template><template v-else>.</template>
          </p>
        </div>
        <div class="flex flex-col items-start gap-2 sm:flex-row sm:items-center sm:gap-5">
          <span class="num text-[44px] leading-none whitespace-nowrap">{{ fmt(facts.with_subs) }} of {{ fmt(facts.total) }}</span>
          <p class="m-0 max-w-[44ch] text-ink-2">
            <strong class="font-semibold text-ink">{{ c.callout.subs(facts.with_subs) }}</strong><template v-if="facts.with_subs < facts.total">{{ c.callout.subsRest }}</template>
          </p>
        </div>
      </div>

      <BucketLegend v-if="groups.length" :order="LEGEND" class="mt-7 max-sm:hidden" />
      <section
        v-for="group in groups"
        :key="group.status.id"
        :data-group="group.status.name"
        :aria-labelledby="`group-${group.status.id}`"
        class="mt-9"
      >
        <h2 :id="`group-${group.status.id}`" class="flex items-baseline gap-2.5 text-[17px] font-semibold tracking-[-0.005em]">
          {{ group.status.name }}
          <span data-testid="group-count" class="text-sm font-medium text-ink-3">{{ group.items.length }}</span>
        </h2>
        <InitiativeTable :status="group.status.name" :items="group.items" :days="days" :to="toInitiative" @open="open" />
      </section>
    </template>

    <InitiativePanel v-if="shown && data && visible" :initiative="shown" :open="!!selected" :days="days" @close="close" @close-focus="restoreFocus" />
  </div>
</template>

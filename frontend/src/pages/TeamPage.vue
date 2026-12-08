<script setup lang="ts">
import { computed, watch } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import type { Person } from '@/api/types'
import BucketLegend from '@/components/BucketLegend.vue'
import PeopleTable from '@/components/PeopleTable.vue'
import RoleFilter from '@/components/RoleFilter.vue'
import RoleTotals from '@/components/RoleTotals.vue'
import { useFilters } from '@/composables/useFilters'
import { usePageData } from '@/composables/usePageData'
import { copy } from '@/copy'
import type { Part } from '@/lib/buckets'

const { data } = usePageData('team')
const filters = useFilters()
const route = useRoute()
const router = useRouter()
const c = copy.team

const LEGEND: Part[] = ['working', 'waiting', 'done', 'new']
const OTHER = 'other'

const roles = computed(() => data.value?.roles ?? [])
const days = computed(() => data.value?.meta.days ?? filters.days)

// The chosen role is the address's `role` if the payload knows it. An unknown key (an old link, a role since removed)
// is Everyone, and the key leaves the address (replaced, so Back does not return to it).
const role = computed(() => (filters.role && roles.value.some((r) => r.key === filters.role) ? filters.role : null))
watch([data, () => filters.role], () => {
  if (data.value && filters.role && !role.value) void router.replace({ path: route.path, query: filters.query({ role: null }) })
}, { immediate: true })

const selected = computed(() => roles.value.find((r) => r.key === role.value) ?? null)
const sum = (pick: (r: (typeof roles.value)[number]) => number) => roles.value.reduce((total, r) => total + pick(r), 0)
const totals = computed(() => {
  const r = selected.value
  return r
    ? { working: r.counts.working ?? 0, waiting: r.counts.waiting ?? 0, finished: r.finished, stale: r.stale_30d }
    : { working: sum((x) => x.counts.working ?? 0), waiting: sum((x) => x.counts.waiting ?? 0), finished: sum((x) => x.finished), stale: sum((x) => x.stale_30d) }
})

// The payload comes most worked on first; sorted again here (stable) so the order holds whatever the server does.
const people = computed<Person[]>(() =>
  (data.value?.people ?? [])
    .filter((person) => role.value === null || person.role === role.value)
    .sort((a, b) => b.working.n - a.working.n),
)
const roleLabels = computed(() => Object.fromEntries(roles.value.map((r) => [r.key, r.label])))
const unmapped = computed(() => data.value?.unmapped ?? 0)
const showNote = computed(() => unmapped.value > 0 && (role.value === null || role.value === OTHER))
const note = computed(() => c.unmapped(unmapped.value))
</script>

<template>
  <div>
    <h1 class="text-[30px] leading-[1.15] font-semibold tracking-[-0.02em]">{{ copy.pages.team }}</h1>

    <template v-if="data">
      <p data-testid="role-lede" class="mt-2 mb-0 max-w-[70ch] text-[15.5px] text-ink-2">{{ c.lede(people.length, selected?.label ?? null) }}</p>
      <div class="mt-[22px]">
        <RoleFilter :roles="roles" :model-value="role" @update:model-value="(key) => filters.set({ role: key })" />
      </div>
      <RoleTotals v-bind="totals" :days="days" />

      <template v-if="people.length">
        <BucketLegend :order="LEGEND" class="mt-[30px]" />
        <PeopleTable :people="people" :role-labels="roleLabels" :days="days" />
      </template>
      <p v-else data-testid="people-empty" class="mt-8 max-w-[52ch] text-[15px] text-ink-2">{{ c.empty(selected?.label ?? null) }}</p>

      <p v-if="showNote" data-testid="unmapped-note" class="mt-[18px] max-w-[70ch] text-[13px] text-ink-2">
        <strong class="font-semibold text-ink">{{ note.strong }}</strong>{{ note.rest }}
      </p>
    </template>
  </div>
</template>

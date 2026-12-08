<script setup lang="ts">
import { computed, onBeforeUnmount, ref, watchEffect } from 'vue'
import { RouterLink } from 'vue-router'
import type { PageName } from '@/api/client'
import type { Meta } from '@/api/types'
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from '@/components/ui/select'
import { TabsList, TabsTrigger } from '@/components/ui/tabs'
import { Tooltip, TooltipContent, TooltipTrigger } from '@/components/ui/tooltip'
import { useFilters } from '@/composables/useFilters'
import { copy } from '@/copy'
import GlanceMark from './GlanceMark.vue'

const props = defineProps<{
  home: string
  page: PageName
  meta: Meta | null
  refreshing: boolean
}>()
const emit = defineEmits<{ refresh: [] }>()

const filters = useFilters()
const tabs = ['overview', 'initiatives', 'team'] as const
const paths: Record<PageName, string> = { overview: '/', initiatives: '/initiatives', team: '/team' }

// --- project filter: the root first (one entry for "everything"), then the nested projects ---
const ROOT = '__root__'
const projectOptions = computed(() => {
  const list = props.meta?.projects ?? []
  // a viewer who cannot open the root has no entry for it: "everything" is then named by the generic label
  const rootName = list[0]?.depth === 0 ? list[0].name : copy.filters.allProjects
  const below = list.filter((p) => p.depth > 0)
  return [{ value: ROOT, label: rootName, depth: 0 }, ...below.map((p) => ({ value: p.identifier, label: p.name, depth: p.depth }))]
})
const projectValue = computed(() => filters.project ?? ROOT)
// Initiatives are cross-project (v1): the filter does not apply there.
const projectFixed = computed(() => props.page === 'initiatives')
function chooseProject(value: unknown) {
  filters.set({ project: value === ROOT ? null : String(value) })
}
function choosePeriod(value: unknown) {
  filters.set({ days: value === '30' ? 30 : 7 })
}

// --- "Updated N min ago": a recount is possible once the server says so (meta.refresh_after) ---
const now = ref(Date.now())
const timer = window.setInterval(() => { now.value = Date.now() }, 15_000)
onBeforeUnmount(() => window.clearInterval(timer))
// wake up exactly when the recount becomes possible, not up to 15 s later
watchEffect((onCleanup) => {
  const at = props.meta?.refresh_after ? Date.parse(props.meta.refresh_after) : null
  if (at === null || at <= Date.now()) return
  const wake = window.setTimeout(() => { now.value = Date.now() }, at - Date.now() + 50)
  onCleanup(() => window.clearTimeout(wake))
})
const canRefresh = computed(() => {
  const at = props.meta?.refresh_after ? Date.parse(props.meta.refresh_after) : null
  return !props.refreshing && props.meta !== null && (at === null || now.value >= at)
})
const stamp = computed(() => {
  if (!props.meta) return ''
  const minutes = Math.max(0, Math.floor((now.value - Date.parse(props.meta.computed_at)) / 60_000))
  if (minutes < 1) return copy.stamp.now
  return minutes < 60 ? copy.stamp.minutes(minutes) : copy.stamp.hours(Math.floor(minutes / 60))
})
function recount() {
  if (canRefresh.value) emit('refresh')
}

const pill = 'h-auto min-w-0 rounded-full border-line-2 bg-white py-1.5 pr-2.5 pl-3.5 text-[13px] font-medium text-ink'
</script>

<template>
  <header class="sticky top-0 z-10 border-b border-line bg-white/92 backdrop-blur-sm">
    <div class="mx-auto flex max-w-[1240px] flex-wrap items-center gap-x-9 gap-y-1 px-4 sm:px-8 md:h-[60px] md:flex-nowrap">
      <div class="flex h-[52px] items-center md:h-full">
        <GlanceMark :home="home" />
      </div>

      <!-- the tabs are links (shareable, new tab works) that the Tabs root in AppShell marks as the selected page -->
      <div class="order-3 h-[44px] w-full overflow-x-auto overflow-y-hidden md:order-none md:h-full md:w-auto">
        <TabsList variant="line" :aria-label="copy.navLabel" class="h-full w-fit gap-1 p-0">
          <TabsTrigger v-for="tab in tabs" :key="tab" :value="tab" as-child>
            <RouterLink :to="{ path: paths[tab], query: filters.query() }">{{ copy.tabs[tab] }}</RouterLink>
          </TabsTrigger>
        </TabsList>
      </div>

      <div class="order-2 ml-auto flex flex-wrap items-center justify-end gap-2 md:order-none">
        <Select v-if="meta" :model-value="projectValue" :disabled="projectFixed" @update:model-value="chooseProject">
          <span :title="projectFixed ? copy.filters.projectsFixed : undefined">
            <SelectTrigger :aria-label="copy.filters.project" :class="[pill, 'max-w-[220px]']"><SelectValue /></SelectTrigger>
          </span>
          <SelectContent position="popper" align="end" :side-offset="6">
            <SelectItem v-for="o in projectOptions" :key="o.value" :value="o.value" :style="{ paddingLeft: `${0.5 + o.depth * 0.9}rem` }">
              {{ o.label }}
            </SelectItem>
          </SelectContent>
        </Select>

        <Select :model-value="String(filters.days)" @update:model-value="choosePeriod">
          <SelectTrigger :aria-label="copy.filters.period" :class="pill"><SelectValue /></SelectTrigger>
          <SelectContent position="popper" align="end" :side-offset="6">
            <SelectItem value="7">{{ copy.filters.days[7] }}</SelectItem>
            <SelectItem value="30">{{ copy.filters.days[30] }}</SelectItem>
          </SelectContent>
        </Select>

        <Tooltip v-if="meta">
          <TooltipTrigger as-child>
            <button
              type="button"
              class="inline-flex items-center gap-1.5 rounded-md px-1.5 py-1 text-[12.5px] text-ink-3 hover:bg-wash hover:text-ink aria-disabled:cursor-default aria-disabled:hover:bg-transparent aria-disabled:hover:text-ink-3"
              :aria-disabled="!canRefresh"
              :aria-busy="refreshing"
              data-testid="stamp"
              @click="recount"
            >
              <svg width="13" height="13" viewBox="0 0 16 16" aria-hidden="true">
                <path d="M13.5 8a5.5 5.5 0 1 1-1.6-3.9M13.5 2.5v3h-3" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round" />
              </svg>
              {{ stamp }}
            </button>
          </TooltipTrigger>
          <TooltipContent side="bottom" align="end">{{ canRefresh ? copy.stamp.tip(meta.cache_minutes) : copy.stamp.tipWait }}</TooltipContent>
        </Tooltip>
      </div>
    </div>
  </header>
</template>

<script setup lang="ts">
import { computed } from 'vue'
import { RouterLink } from 'vue-router'
import BucketBars, { type BarRow } from '@/components/BucketBars.vue'
import BucketLegend from '@/components/BucketLegend.vue'
import GaugeRing from '@/components/GaugeRing.vue'
import NumLink from '@/components/NumLink.vue'
import PipelineBand from '@/components/PipelineBand.vue'
import SecurityNote from '@/components/SecurityNote.vue'
import TrendChart from '@/components/TrendChart.vue'
import { useFilters } from '@/composables/useFilters'
import { usePageData } from '@/composables/usePageData'
import { copy } from '@/copy'
import type { Part } from '@/lib/buckets'
import { fmt, percent } from '@/lib/format'

const { data } = usePageData('overview')
const filters = useFilters()
const o = computed(() => copy.overview)

// What the bars draw, left to right. Hold is drawn inside Not started (one grey); anything else is only counted.
const ORDER: Part[] = ['working', 'waiting', 'done', 'new']

const days = computed(() => data.value?.meta.days ?? filters.days)
// Everything being worked on: the open tickets of every tracker (the rows add up to all of them)
const working = computed(() => (data.value?.trackers ?? []).reduce((sum, t) => sum + (t.counts.working ?? 0), 0))

interface Gauge { id: string; value: number | null; max: number; mark?: number; label: string; title: string; text: string; tip: string }

const gauges = computed<Gauge[]>(() => {
  const g = data.value?.gauges
  if (!g) return []
  const closing = percent(g.closed, g.opened)
  const fresh = percent(g.fresh, g.open)
  const started = percent(g.security_started, g.security_open)
  const list: Gauge[] = [
    {
      id: 'closing', value: closing, max: 200, mark: 100, label: `${closing}%`, title: o.value.gauges.closing.title,
      text: o.value.gauges.closing.text(fmt(g.closed), fmt(g.opened)), tip: o.value.gauges.closing.tip(days.value),
    },
    {
      id: 'fresh', value: fresh, max: 100, mark: undefined, label: `${fresh}%`, title: o.value.gauges.fresh.title,
      text: o.value.gauges.fresh.text(fmt(g.fresh), fmt(g.open)), tip: o.value.gauges.fresh.tip,
    },
    {
      id: 'security', value: started, max: 100, mark: undefined, label: `${started}%`, title: o.value.gauges.security.title,
      text: o.value.gauges.security.text(fmt(g.security_open - g.security_started), fmt(g.security_open), fmt(g.security_new_urgent)),
      tip: o.value.gauges.security.tip,
    },
  ]
  // the Initiatives gauge is for viewers who can open the Initiatives project
  if (g.initiatives_on_time !== null && g.initiatives_active !== null) {
    const ratio = percent(g.initiatives_on_time, g.initiatives_active)
    list.push({
      id: 'initiatives', value: ratio, max: 100, mark: undefined, label: `${g.initiatives_on_time}/${g.initiatives_active}`,
      title: o.value.gauges.initiatives.title, text: o.value.gauges.initiatives.text(g.initiatives_active - g.initiatives_on_time),
      tip: o.value.gauges.initiatives.tip,
    })
  }
  return list
})

const trackerRows = computed<BarRow[]>(() =>
  (data.value?.trackers ?? []).map((t) => ({
    key: t.id ?? 'other', label: t.name, counts: t.counts, total: t.total,
    note: data.value?.security?.tracker_id === t.id && t.id !== null,
  })),
)
// The Security task facts go under its row; when the tracker is not among the rows (a small one is folded into
// "Other"), they stand alone under the list.
const securityInRows = computed(() => trackerRows.value.some((r) => r.note))

const roleRows = computed<BarRow[]>(() =>
  (data.value?.roles ?? []).map((r) => ({
    key: r.key, label: r.label, sublabel: o.value.roleSub(r.people, r.finished), counts: r.counts, total: r.total,
    to: { path: '/team', query: filters.query({ role: r.key }) },
  })),
)
</script>

<template>
  <div>
    <h1 class="text-[30px] leading-[1.15] font-semibold tracking-[-0.02em]">{{ copy.pages.overview }}</h1>

    <template v-if="data">
      <p data-testid="lede" class="mt-2 mb-0 max-w-[70ch] text-[15.5px] text-ink-2">
        <strong class="font-semibold text-ink"><NumLink :num="data.closed" /> {{ o.lede.closed(data.closed.n) }}</strong> and
        <NumLink :num="data.opened" /> {{ o.lede.opened(days) }}
        <strong class="font-semibold text-ink">{{ fmt(working) }} {{ o.lede.working }}</strong>{{ ' ' }}
        <NumLink :num="data.waiting" /> {{ o.lede.waiting(data.waiting.n) }}
      </p>

      <PipelineBand :stages="data.pipeline" :waiting="data.waiting" :waiting-stale="data.waiting_stale" :hold="data.hold" :days="days" />

      <div class="mt-11 grid items-start gap-12 min-[1001px]:grid-cols-[1.35fr_1fr]">
        <section aria-labelledby="health-title">
          <h2 id="health-title" class="text-[17px] font-semibold tracking-[-0.005em]">{{ o.health }}</h2>
          <div data-testid="gauges" class="mt-3.5 grid grid-cols-2 gap-5 sm:grid-cols-4">
            <GaugeRing v-for="g in gauges" :key="g.id" v-bind="g" />
          </div>
        </section>
        <section aria-labelledby="trend-title">
          <h2 id="trend-title" class="text-[17px] font-semibold tracking-[-0.005em]">{{ o.trend.title }}</h2>
          <TrendChart :weeks="data.weeks" />
        </section>
      </div>

      <BucketLegend :order="ORDER" class="mt-[52px]" />
      <div class="mt-3.5 grid gap-14 min-[1001px]:grid-cols-2">
        <section aria-labelledby="trackers-title">
          <h2 id="trackers-title" class="text-[17px] font-semibold tracking-[-0.005em]">{{ o.byTracker }}</h2>
          <BucketBars data-testid="trackers" class="mt-3.5" :rows="trackerRows" :order="ORDER" :empty="o.noTickets">
            <template #note="{ row }"><SecurityNote v-if="row.note && data.security" :security="data.security" :days="days" /></template>
          </BucketBars>
          <SecurityNote v-if="data.security && !securityInRows && data.security.open.n > 0" :security="data.security" :days="days" standalone class="mt-2" />
        </section>
        <section aria-labelledby="teams-title">
          <div class="flex items-baseline justify-between gap-3">
            <h2 id="teams-title" class="text-[17px] font-semibold tracking-[-0.005em]">{{ o.byTeam }}</h2>
            <RouterLink :to="{ path: '/team', query: filters.query() }" class="text-[13px] text-ink-2 no-underline hover:text-ink hover:underline">{{ o.people }}</RouterLink>
          </div>
          <BucketBars data-testid="roles" class="mt-3.5" :rows="roleRows" :order="ORDER" :empty="o.noTickets" />
        </section>
      </div>
    </template>
  </div>
</template>

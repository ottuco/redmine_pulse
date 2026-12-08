<script setup lang="ts">
import type { Overview } from '@/api/types'
import { copy } from '@/copy'
import NumLink from './NumLink.vue'

// The Security task facts: never started, urgent, how old the oldest open one is, closed in the period. Under its row
// in By tracker, or on its own line under the rows when the tracker is not one of them.
defineProps<{ security: NonNullable<Overview['security']>; days: number; standalone?: boolean }>()
const s = copy.overview.security
</script>

<template>
  <p data-testid="security-note" class="m-0 text-[12.5px] text-ink-2">
    <template v-if="standalone"><span class="font-medium text-ink">{{ security.tracker_name }}</span>: </template>
    <b class="font-semibold text-critical"><NumLink :num="security.never_started" /> {{ s.never }}</b>, <NumLink :num="security.urgent" /> {{ s.urgent }}<template v-if="security.oldest_days !== null">, {{ s.oldest(security.oldest_days) }}</template>. {{ s.closed(security.closed, days) }}.
  </p>
</template>

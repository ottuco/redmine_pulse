<script setup lang="ts">
import type { Initiative } from '@/api/types'
import { copy } from '@/copy'

// An initiative's health: an icon and its name, never the colour alone. Not set says so in grey.
defineProps<{ health: Initiative['health'] }>()

const LOOK = {
  healthy: { path: 'M3 7l3 3 6-6', tone: 'text-ok' },
  at_risk: { path: 'M7.5 3v5M7.5 11v.5', tone: 'text-risk' },
  critical: { path: 'M4 4l7 7M11 4l-7 7', tone: 'text-critical' },
} as const
</script>

<template>
  <span v-if="!health" data-testid="initiative-health" class="text-[12.5px] text-ink-3">{{ copy.health.none }}</span>
  <span v-else data-testid="initiative-health" class="inline-flex items-center gap-1.5 whitespace-nowrap" :class="LOOK[health].tone">
    <svg width="15" height="15" viewBox="0 0 15 15" aria-hidden="true" class="shrink-0">
      <circle cx="7.5" cy="7.5" r="7" fill="currentColor" opacity=".12" />
      <path :d="LOOK[health].path" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 .5)" />
    </svg>
    {{ copy.health[health] }}
  </span>
</template>

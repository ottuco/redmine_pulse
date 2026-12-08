<script setup lang="ts">
import { computed } from 'vue'
import { copy } from '@/copy'
import { shortDate, span } from '@/lib/format'

// The target date, and for an active initiative how far it is: "6 weeks late" in red, or "in 4 weeks". `lateDays` is
// days past the target (negative: still ahead); null when there is no target or the status is a closed one, which
// shows the date only.
const props = defineProps<{ target: string | null; lateDays: number | null }>()
const date = computed(() => (props.target ? shortDate(props.target) : ''))
</script>

<template>
  <span v-if="!target" data-testid="initiative-target" class="text-[12.5px] text-ink-3">{{ copy.initiatives.noTarget }}</span>
  <span v-else data-testid="initiative-target">
    <span class="block">{{ date }}</span>
    <span v-if="lateDays !== null && lateDays > 0" data-testid="target-late" class="block text-[12.5px] font-semibold text-critical">{{ copy.initiatives.late(span(lateDays)) }}</span>
    <span v-else-if="lateDays !== null && lateDays < 0" data-testid="target-ahead" class="block text-[12.5px] text-ink-2">{{ copy.initiatives.ahead(span(lateDays)) }}</span>
    <span v-else-if="lateDays === 0" data-testid="target-ahead" class="block text-[12.5px] text-ink-2">{{ copy.initiatives.dueToday }}</span>
  </span>
</template>

<script setup lang="ts">
import { computed } from 'vue'
import { copy } from '@/copy'
import { PART_COLOR, type Part } from '@/lib/buckets'

// The colours of the stacked bars: one swatch and name per part the bars draw, in the bars' order. Not started and
// On hold share a colour, so a bar that folds hold into Not started is named for both.
const props = defineProps<{ order: readonly Part[] }>()
const items = computed(() =>
  props.order.map((part) => ({
    part,
    label: part === 'new' && !props.order.includes('hold') ? copy.legendNew : copy.buckets[part],
  })),
)
</script>

<template>
  <ul data-testid="bucket-legend" class="m-0 flex list-none flex-wrap gap-x-4 gap-y-1 p-0 text-[12.5px] text-ink-2">
    <li v-for="item in items" :key="item.part" class="flex items-center gap-1.5">
      <span class="inline-block size-2.5 rounded-[3px]" :style="{ background: PART_COLOR[item.part] }" aria-hidden="true" />{{ item.label }}
    </li>
  </ul>
</template>

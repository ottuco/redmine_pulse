<script setup lang="ts">
import { copy } from '@/copy'

// What is wrong with the settings (a deleted status, group or field): the server sends it to administrators only.
defineProps<{ warnings: string[] }>()
</script>

<template>
  <section v-if="warnings.length" role="status" :aria-label="copy.warnings.label" class="mb-6 rounded-2xl bg-wash px-5 py-4 text-[13px]">
    <p class="font-semibold">{{ copy.warnings.title }}</p>
    <ul class="mt-1.5 list-disc pl-5 text-ink-2">
      <li v-for="warning in warnings" :key="warning">{{ warning }}</li>
    </ul>
  </section>
</template>

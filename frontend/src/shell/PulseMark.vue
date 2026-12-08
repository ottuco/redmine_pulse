<script setup lang="ts">
import { copy } from '@/copy'

// The Pulse mark: a ring with one red dot (the only place the brand red appears). Links back to Redmine.
defineProps<{ home: string }>()
</script>

<template>
  <a :href="home" :aria-label="copy.back" class="flex items-center gap-2.5 rounded-md no-underline">
    <svg width="26" height="26" viewBox="0 0 26 26" aria-hidden="true">
      <circle cx="13" cy="13" r="9" fill="none" stroke="#302F37" stroke-width="1.6" />
      <circle cx="20.3" cy="7.4" r="3.2" fill="#ED2833" />
    </svg>
    <b class="text-base font-semibold tracking-[-0.01em]">{{ copy.name }}</b>
  </a>
</template>

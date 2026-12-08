<script setup lang="ts">
import { copy } from '@/copy'

// `minutes` is how long the server keeps figures (the meta says); unknown until the first answer.
defineProps<{ minutes?: number }>()
</script>

<template>
  <footer class="mt-16 flex flex-wrap justify-between gap-x-6 gap-y-1 border-t border-line pt-4 text-[12.5px] text-ink-2">
    <span>{{ copy.footer.visibility }}</span>
    <span v-if="minutes">{{ copy.footer.interval(minutes) }}</span>
  </footer>
</template>

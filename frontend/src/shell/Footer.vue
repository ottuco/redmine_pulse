<script setup lang="ts">
import { copy } from '@/copy'
</script>

<template>
  <footer class="mt-16 flex flex-wrap justify-between gap-x-6 gap-y-1 border-t border-line pt-4 text-[12.5px] text-ink-2">
    <span>{{ copy.footer.visibility }}</span>
    <span>{{ copy.footer.interval }}</span>
  </footer>
</template>

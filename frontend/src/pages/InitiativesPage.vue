<script setup lang="ts">
import { copy } from '@/copy'

// `id` is the open initiative of /initiatives/:id (its side panel).
defineProps<{ id?: string }>()
</script>

<template>
  <div>
    <h1 class="text-[30px] leading-[1.15] font-semibold tracking-[-0.02em]">{{ copy.pages.initiatives }}</h1>
  </div>
</template>

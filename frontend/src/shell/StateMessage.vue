<script setup lang="ts">
// A full-width message in place of the page: not set up, project missing, failed.
defineProps<{ title: string; body: string; action?: string }>()
defineEmits<{ action: [] }>()
</script>

<template>
  <section role="alert" class="mt-16 max-w-[52ch]">
    <h1 class="text-[22px] leading-tight font-semibold tracking-[-0.01em]">{{ title }}</h1>
    <p class="mt-2 text-[15px] text-ink-2">{{ body }}</p>
    <button
      v-if="action"
      type="button"
      class="mt-5 rounded-full border border-line-2 bg-white px-4 py-1.5 text-[13px] font-medium hover:bg-wash"
      @click="$emit('action')"
    >
      {{ action }}
    </button>
  </section>
</template>

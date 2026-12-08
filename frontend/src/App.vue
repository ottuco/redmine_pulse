<script setup lang="ts">
import AppShell from '@/AppShell.vue'
import type { AppConfig } from '@/config'

defineProps<{ config: AppConfig }>()
</script>

<template>
  <AppShell :config="config" />
</template>

<script setup lang="ts">
import { copy } from '@/copy'
import { fmt } from '@/lib/format'

// The four totals of the selected role (the role rows carry no list link for these, so they are plain numbers).
defineProps<{ working: number; waiting: number; finished: number; stale: number; days: number }>()
const t = copy.team.totals
</script>

<template>
  <dl data-testid="role-totals" class="m-0 mt-[22px] flex flex-wrap gap-x-11 gap-y-4">
    <div v-for="item in [
      { key: 'working', n: working, text: t.working },
      { key: 'waiting', n: waiting, text: t.waiting },
      { key: 'finished', n: finished, text: t.finished(days) },
      { key: 'stale', n: stale, text: t.stale },
    ]" :key="item.key" :data-total="item.key" class="flex flex-col">
      <dd class="num m-0 order-first text-[32px] leading-[1.05]">{{ fmt(item.n) }}</dd>
      <dt class="text-[12.5px] font-normal text-ink-2">{{ item.text }}</dt>
    </div>
  </dl>
</template>

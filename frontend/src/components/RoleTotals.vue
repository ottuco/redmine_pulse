<script setup lang="ts">
import type { RoleRow } from '@/api/types'
import { copy } from '@/copy'
import NumLink from './NumLink.vue'

// The four totals of the selected role (or of Everyone): each a link to the Redmine list behind it, Finished the
// nearest list and says so.
defineProps<{ row: RoleRow; days: number }>()
const t = copy.team.totals
</script>

<template>
  <dl data-testid="role-totals" class="m-0 mt-[22px] flex flex-wrap gap-x-11 gap-y-4">
    <div
      v-for="item in [
        { key: 'working', num: row.working, text: t.working },
        { key: 'waiting', num: row.waiting, text: t.waiting },
        { key: 'finished', num: row.finished, text: t.finished(days) },
        { key: 'stale', num: row.stale_30d, text: t.stale },
      ]"
      :key="item.key"
      :data-total="item.key"
      class="flex flex-col-reverse justify-end"
    >
      <dt class="text-[12.5px] font-normal text-ink-2">{{ item.text }}</dt>
      <dd class="num m-0 text-[32px] leading-[1.05]"><NumLink :num="item.num" /></dd>
    </div>
  </dl>
</template>

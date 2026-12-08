<script setup lang="ts">
import type { Num } from '@/api/types'
import { Tooltip, TooltipContent, TooltipTrigger } from '@/components/ui/tooltip'
import { copy } from '@/copy'
import { fmt } from '@/lib/format'

// A number that opens the Redmine list behind it in a new tab. A number with no exact list says so in a tooltip
// (hover and keyboard focus); a number with no list at all is plain text. The default slot replaces the digits
// (for example "+13").
defineProps<{ num: Num }>()
const link = 'rounded-sm text-inherit no-underline underline-offset-[3px] hover:underline'
</script>

<template>
  <Tooltip v-if="num.url && !num.exact">
    <TooltipTrigger as-child>
      <a :href="num.url" target="_blank" rel="noopener" :class="link"><slot>{{ fmt(num.n) }}</slot></a>
    </TooltipTrigger>
    <TooltipContent side="top">{{ copy.approx }}</TooltipContent>
  </Tooltip>
  <a v-else-if="num.url" :href="num.url" target="_blank" rel="noopener" :class="link"><slot>{{ fmt(num.n) }}</slot></a>
  <span v-else><slot>{{ fmt(num.n) }}</slot></span>
</template>

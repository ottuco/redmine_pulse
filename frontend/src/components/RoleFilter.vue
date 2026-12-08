<script setup lang="ts">
import type { RoleRow } from '@/api/types'
import { ToggleGroup, ToggleGroupItem } from '@/components/ui/toggle-group'
import { copy } from '@/copy'
import { fmt } from '@/lib/format'

// The role filter: Everyone, then the roles in the payload's order, each with its people count. One role is always
// chosen (choosing the chosen one again keeps it). `modelValue` is the role's key, or null for Everyone.
const props = defineProps<{ roles: RoleRow[]; modelValue: string | null }>()
const emit = defineEmits<{ 'update:modelValue': [key: string | null] }>()

const EVERYONE = 'everyone'
const everyone = () => props.roles.reduce((sum, role) => sum + role.people, 0)

function choose(value: unknown) {
  if (typeof value !== 'string' || !value) return
  emit('update:modelValue', value === EVERYONE ? null : value)
}

const item =
  'h-auto min-w-0 cursor-pointer gap-[7px] rounded-[9px]! border-0 bg-transparent px-3.5 py-[7px] text-[15px] font-[550] text-ink-2 ' +
  'hover:bg-transparent hover:text-ink data-[state=on]:bg-white data-[state=on]:text-ink data-[state=on]:ring-1 data-[state=on]:ring-line-2 ' +
  'focus-visible:ring-2 focus-visible:ring-working focus-visible:data-[state=on]:ring-2 focus-visible:data-[state=on]:ring-working'
</script>

<template>
  <ToggleGroup
    type="single"
    data-testid="role-filter"
    :aria-label="copy.team.filter"
    :model-value="modelValue ?? EVERYONE"
    class="flex-wrap gap-0.5 rounded-xl bg-wash p-[3px]"
    @update:model-value="choose"
  >
    <ToggleGroupItem :value="EVERYONE" :class="item">
      {{ copy.team.everyone }} <b class="text-xs font-medium text-ink-3 tabular-nums">{{ fmt(everyone()) }}</b>
    </ToggleGroupItem>
    <ToggleGroupItem v-for="role in roles" :key="role.key" :value="role.key" :class="item">
      {{ role.label }} <b class="text-xs font-medium text-ink-3 tabular-nums">{{ fmt(role.people) }}</b>
    </ToggleGroupItem>
  </ToggleGroup>
</template>

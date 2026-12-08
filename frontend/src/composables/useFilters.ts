import { computed, reactive } from 'vue'
import type { LocationQuery } from 'vue-router'
import { useRoute, useRouter } from 'vue-router'

export type Days = 7 | 30
export interface FilterPatch { days?: Days; project?: string | null; role?: string | null }

function one(value: LocationQuery[string]): string | undefined {
  const first = Array.isArray(value) ? value[0] : value
  return first ? first : undefined
}

// The filters live in the address (`?days=30&project=api&role=qa`), so a link shares them and the three
// tabs keep them. A filter at its default (7 days, all projects, Everyone) is left out of the address.
export function useFilters() {
  const route = useRoute()
  const router = useRouter()

  const days = computed<Days>(() => (one(route.query.days) === '30' ? 30 : 7))
  const project = computed(() => one(route.query.project))
  const role = computed(() => one(route.query.role))

  // The address's query for the current filters (what a tab link carries), with changes applied; always in
  // the same order, so one filter state has one address.
  function query(patch: FilterPatch = {}): LocationQuery {
    const pick = (key: string, change: string | null | undefined, now: string | undefined) => {
      const value = change === undefined ? now : change
      return value ? { [key]: value } : {}
    }
    const nextDays = patch.days === undefined ? undefined : patch.days === 7 ? null : String(patch.days)
    return {
      ...pick('days', nextDays, days.value === 30 ? '30' : undefined),
      ...pick('project', patch.project, project.value),
      ...pick('role', patch.role, role.value),
    }
  }

  function set(patch: FilterPatch): void {
    void router.push({ path: route.path, query: query(patch) })
  }

  return reactive({ days, project, role, query, set })
}

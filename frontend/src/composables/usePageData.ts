import type { InjectionKey, Ref } from 'vue'
import { inject } from 'vue'
import type { Pages, PageName } from '@/api/client'

// What the shell hands to the page under it: the page's payload for the current filters.
export interface PageData<T> {
  data: Ref<T | null>              // null until the first answer; the previous answer stays while new filters load
  loading: Ref<boolean>            // a request is running (first load, new filters or a recount)
}

export const pageDataKey: InjectionKey<PageData<unknown>> = Symbol('glance page data')

// In a page: `const { data, loading } = usePageData('overview')`. `data` is null while the first answer is on its way.
export function usePageData<P extends PageName>(_page: P): PageData<Pages[P]> {
  const found = inject(pageDataKey)
  if (!found) throw new Error('usePageData must be used under <AppShell>')
  return found as PageData<Pages[P]>
}

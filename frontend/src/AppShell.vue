<script setup lang="ts">
import { computed, provide, ref, watch } from 'vue'
import { RouterView, useRoute } from 'vue-router'
import { api, ApiError } from '@/api/client'
import type { PageName } from '@/api/client'
import type { Meta } from '@/api/types'
import { Tabs, TabsContent } from '@/components/ui/tabs'
import { TooltipProvider } from '@/components/ui/tooltip'
import { pageDataKey } from '@/composables/usePageData'
import { useFilters } from '@/composables/useFilters'
import type { AppConfig } from '@/config'
import { copy } from '@/copy'
import Footer from '@/shell/Footer.vue'
import StateMessage from '@/shell/StateMessage.vue'
import TopBar from '@/shell/TopBar.vue'
import Warnings from '@/shell/Warnings.vue'

const props = defineProps<{ config: AppConfig }>()

const route = useRoute()
const filters = useFilters()
const page = computed<PageName>(() => route.meta.page ?? 'overview')

// The shell loads the page's data for the current filters and hands it to the page under it (see usePageData).
const data = ref<{ meta: Meta } | null>(null)
const meta = ref<Meta | null>(null)         // the last meta seen: the filters stay filled while a page loads
const loading = ref(false)
const refreshing = ref(false)
const failure = ref<ApiError | null>(null)
let latest = 0

async function load(recount: boolean) {
  const mine = ++latest
  loading.value = true
  refreshing.value = recount
  failure.value = null
  try {
    // Initiatives are cross-project: the project filter does not apply to them
    const project = page.value === 'initiatives' ? undefined : filters.project
    const answer = await api.get(page.value, { days: filters.days, project, refresh: recount })
    if (mine !== latest) return
    data.value = answer
    meta.value = answer.meta
  } catch (error) {
    if (mine !== latest) return
    failure.value = error instanceof ApiError ? error : new ApiError('failed')
  } finally {
    if (mine === latest) {
      loading.value = false
      refreshing.value = false
    }
  }
}

watch(
  () => [page.value, filters.days, filters.project] as const,
  ([next], previous) => {
    if (previous && next !== previous[0]) data.value = null     // another page: its numbers are not this page's
    void load(false)
  },
  { immediate: true },
)

provide(pageDataKey, { data, loading })

const message = computed(() => {
  switch (failure.value?.kind) {
    case 'login': return { ...copy.state.failed, title: copy.state.login, body: '', action: undefined }
    case 'not_configured': return { ...copy.state.notConfigured, action: undefined }
    case 'not_found': return copy.state.notFound
    case 'failed': return copy.state.failed
    default: return null
  }
})
function onAction() {
  if (failure.value?.kind === 'not_found') filters.set({ project: null })
  else void load(false)
}
</script>

<template>
  <TooltipProvider :delay-duration="150">
    <Tabs :model-value="page" activation-mode="manual" class="block">
      <TopBar :home="props.config.home" :page="page" :meta="meta" :refreshing="refreshing" @refresh="load(true)" />
      <main class="mx-auto max-w-[1240px] px-4 pt-9 pb-24 sm:px-8" :aria-busy="loading">
        <!-- the selected tab's panel sits inside <main>, so <main> stays a landmark; the panel is not a tab stop -->
        <TabsContent :value="page" tabindex="-1" class="outline-none">
          <StateMessage v-if="message" :title="message.title" :body="message.body" :action="message.action" @action="onAction" />
          <template v-else>
            <Warnings v-if="meta?.viewer.admin" :warnings="meta.warnings" />
            <RouterView />
            <p v-if="loading && !data" role="status" class="mt-6 text-ink-3">{{ copy.state.loading }}</p>
          </template>
        </TabsContent>
        <Footer :minutes="meta?.cache_minutes" />
      </main>
    </Tabs>
  </TooltipProvider>
</template>

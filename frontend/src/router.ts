import { createRouter, createWebHistory } from 'vue-router'
import type { PageName } from '@/api/client'
import InitiativesPage from '@/pages/InitiativesPage.vue'
import OverviewPage from '@/pages/OverviewPage.vue'
import TeamPage from '@/pages/TeamPage.vue'

declare module 'vue-router' {
  interface RouteMeta {
    page: PageName                       // which data the route shows
  }
}

// `/` Overview, `/initiatives` and `/initiatives/:id` (its side panel) Initiatives, `/team` Team, all under the
// plugin's path ("<relative_url_root>/pulse").
export function createPulseRouter(base: string) {
  return createRouter({
    history: createWebHistory(base),
    routes: [
      { path: '/', name: 'overview', component: OverviewPage, meta: { page: 'overview' } },
      { path: '/initiatives', name: 'initiatives', component: InitiativesPage, meta: { page: 'initiatives' } },
      { path: '/initiatives/:id(\\d+)', name: 'initiative', component: InitiativesPage, props: true, meta: { page: 'initiatives' } },
      { path: '/team', name: 'team', component: TeamPage, meta: { page: 'team' } },
      { path: '/:rest(.*)*', redirect: { name: 'overview' } },
    ],
  })
}

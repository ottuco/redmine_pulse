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
// plugin's path ("<relative_url_root>/glance").
export function createGlanceRouter(base: string) {
  const router = createRouter({
    history: createWebHistory(base),
    routes: [
      { path: '/', name: 'overview', component: OverviewPage, meta: { page: 'overview' } },
      { path: '/initiatives', name: 'initiatives', component: InitiativesPage, meta: { page: 'initiatives' } },
      { path: '/initiatives/:id(\\d+)', name: 'initiative', component: InitiativesPage, props: true, meta: { page: 'initiatives' } },
      { path: '/team', name: 'team', component: TeamPage, meta: { page: 'team' } },
      { path: '/:rest(.*)*', redirect: { name: 'overview' } },
    ],
  })
  // The period is 7 (the default, left out of the address) or 30; any other `days` in a typed or old link is dropped.
  router.beforeEach((to) => {
    const { days, ...rest } = to.query
    if (days !== undefined && days !== '30') return { path: to.path, query: rest, hash: to.hash, replace: true }
  })
  return router
}

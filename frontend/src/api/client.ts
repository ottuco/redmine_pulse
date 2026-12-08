import type { Initiatives, Overview, Team } from './types'
import type { Paths } from '@/config'

export type PageName = 'overview' | 'initiatives' | 'team'
export interface Pages { overview: Overview; initiatives: Initiatives; team: Team }

export interface Params {
  days: 7 | 30
  project?: string
  refresh?: boolean                   // recount now (the server allows it once a minute)
}

// login: not logged in (or Redmine asked for a new login); not_configured: the settings are not ready;
// not_found: the project is outside the tree or not visible; failed: anything else.
export type ErrorKind = 'login' | 'not_configured' | 'not_found' | 'failed'

export class ApiError extends Error {
  constructor(readonly kind: ErrorKind, message?: string) {
    super(message ?? kind)
    this.name = 'ApiError'
  }
}

export interface Client {
  get<T extends PageName>(page: T, params: Params): Promise<Pages[T]>
}

function isJson(res: Response): boolean {
  return (res.headers.get('content-type') ?? '').includes('json')
}

export function createClient(
  api: string,
  paths: Paths,
  // a seam for the tests of the page's own address: where to send someone who must log in again
  goTo: (url: string) => void = (url) => { window.location.assign(url) },
): Client {
  function login(): never {
    goTo(`${paths.root}/login?back_url=${encodeURIComponent(window.location.href)}`)
    throw new ApiError('login')
  }

  return {
    async get(page, params) {
      const query = new URLSearchParams({ days: String(params.days) })
      if (params.project) query.set('project', params.project)
      if (params.refresh) query.set('refresh', '1')

      let res: Response
      try {
        res = await fetch(`${api}/${page}?${query}`, { credentials: 'same-origin', headers: { Accept: 'application/json' } })
      } catch {
        throw new ApiError('failed', 'network')
      }

      if (res.status === 401) login()
      if (!isJson(res)) {
        // Redmine answers some checks (an expired session, a forced password change, two-factor) with an HTML
        // redirect to its own page, which fetch follows: any HTML that is not an error page means "log in again".
        if (res.ok || res.redirected) login()
        throw new ApiError('failed', `HTTP ${res.status}`)
      }
      if (res.status === 503) throw new ApiError('not_configured')
      if (res.status === 404) throw new ApiError('not_found')
      if (!res.ok) throw new ApiError('failed', `HTTP ${res.status}`)
      return (await res.json()) as Pages[typeof page]
    },
  }
}

// One client for the app, made when it starts (main.ts); pages and the shell use `api.get`.
let current: Client | null = null

export function configureApi(client: Client): void {
  current = client
}

export const api: Client = {
  get(page, params) {
    if (!current) throw new Error('the api client is not configured')
    return current.get(page, params)
  },
}

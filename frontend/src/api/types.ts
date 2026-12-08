// The API contract, shared with the Ruby payload classes (lib/glance/*): the same keys, snake_case.
// All dates are ISO YYYY-MM-DD in the viewer's time zone; times are ISO 8601 UTC.
// Additions to the plan's contract: `projects[].identifier`, the value the `project` query parameter takes;
// `security.tracker_id` and `security.tracker_name`, to put the Security task facts under its row; `meta.cache_minutes`;
// `stage.kind` and `stage.tag_new`; `working`; `meta.team_min_open`; role rows carry `working`, `waiting`, `finished` and `stale_30d` as Nums, and the Team has `everyone` (a role row over all roles).

export type Bucket = 'working' | 'waiting' | 'done' | 'new' | 'hold' | 'other'
export type Counts = Partial<Record<Bucket | 'closed', number>>
export interface Num { n: number; url: string | null; exact: boolean }
export interface Meta {
  computed_at: string; refresh_after: string | null; days: 7 | 30; today: string
  team_min_open: number                                      // open tickets a person needs to be listed on the Team page
  cache_minutes: number                                      // how long figures are kept before a recount
  project: { id: number; name: string; identifier: string }
  projects: { id: number; name: string; identifier: string; depth: number }[]   // the filter's nested list
  viewer: { id: number; name: string; admin: boolean }
  warnings: string[]                                          // non-empty only for admins
}
export interface Stage {
  label: string; kind: Bucket | 'released'; tag_new: boolean      // kind: the stage's colour; tag_new: the settings mark it new to the team
  now: Num; moved_in: Num | null; reopened: number | null
}
export interface RoleRow { key: string; label: string; people: number; counts: Counts; total: Num; working: Num; waiting: Num; finished: Num; stale_30d: Num }
export interface Overview {
  meta: Meta
  pipeline: Stage[]                    // settings.pipeline order; last = released (now = moves in period)
  working: Num; waiting: Num; waiting_stale: Num; hold: Num; opened: Num; closed: Num
  gauges: { closed: number; opened: number; fresh: number; open: number
            security_started: number; security_open: number; security_new_urgent: number
            initiatives_on_time: number | null; initiatives_active: number | null
            initiatives_late: number | null; initiatives_no_target: number | null }   // active initiatives: past the target / with none
  weeks: { start: string; opened: number; closed: number; partial: boolean }[]   // 8, oldest first
  trackers: { id: number | null; name: string; counts: Counts; total: Num }[]     // top 7 + "Other N" (id null)
  security: { tracker_id: number; tracker_name: string | null; open: Num; never_started: Num; urgent: Num; oldest_days: number | null; closed: number } | null
  roles: RoleRow[]
}
export interface Initiative {
  id: number; subject: string; url: string; status: { id: number; name: string }
  owner: string | null; impact: string | null; stage: string | null; next_stage: string | null
  health: 'healthy' | 'at_risk' | 'critical' | null; target: string | null; late_days: number | null
  subs: { total: number; counts: Counts }; updates: number; last_activity: string | null; projects: string[]
}
export interface Initiatives {
  meta: Meta; visible: boolean
  groups: { status: { id: number; name: string }; items: Initiative[] }[]
  impacts: string[]
  facts: { active: number; late_active: number; late_healthy: number; with_subs: number; total: number }
}
export interface Person { id: number; name: string; role: string; me: boolean; counts: Counts
                          working: Num; waiting: Num; finished: Num; stale_30d: Num }
export interface Team { meta: Meta; roles: RoleRow[]; everyone: RoleRow; people: Person[]; unmapped: number }

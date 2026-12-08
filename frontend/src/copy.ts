// Every word the app shows. Sentence case, plain words. The server's own text is in config/locales/en.yml.
export const copy = {
  name: 'Pulse',
  back: 'Back to Redmine',
  skip: 'Skip to the numbers',
  navLabel: 'Pulse pages',
  tabs: { overview: 'Overview', initiatives: 'Initiatives', team: 'Team' },
  filters: {
    project: 'Project',
    period: 'Period',
    days: { 7: 'Last 7 days', 30: 'Last 30 days' },
    projectsFixed: 'Initiatives are counted across all projects, so the project filter does not apply here.',
  },
  stamp: {
    now: 'Updated just now',
    minutes: (n: number) => `Updated ${n} min ago`,
    hours: (n: number) => `Updated ${n} h ago`,
    tip: 'Figures are kept for 5 minutes, then recounted. Click to recount now (once a minute).',
    tipWait: 'Just recounted. You can recount again in a minute.',
    working: 'Recounting',
  },
  warnings: {
    title: 'Pulse needs attention. Only administrators see this.',
  },
  footer: {
    visibility: 'You see only tickets you can open in Redmine.',
    interval: 'Counted from Redmine every 5 minutes.',
  },
  state: {
    loading: 'Counting…',
    login: 'Signing you in again…',
    notConfigured: { title: 'Pulse is not set up yet', body: 'A Redmine administrator has to finish its settings first.' },
    notFound: { title: 'That project is not available', body: 'It may have been archived, or you cannot open it.', action: 'Show all projects' },
    failed: { title: 'Pulse could not load the numbers', body: 'Check your connection and try again.', action: 'Try again' },
  },
  pages: {
    overview: 'Overview',
    initiatives: 'Initiatives',
    team: 'Team',
  },
} as const

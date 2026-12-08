// What the page's layout hands to the app: <div id="glance" data-config='{"api", "home", "viewer"}'>.
export interface AppConfig {
  api: string                                   // "<relative_url_root>/glance/api"
  home: string                                  // Redmine's home page
  viewer: { id: number; name: string }
}

export interface Paths {
  base: string                                  // "<relative_url_root>/glance": the router's base
  root: string                                  // "<relative_url_root>", "" when Redmine is at the site root
}

export function readConfig(el: HTMLElement): AppConfig {
  return JSON.parse(el.dataset.config ?? '{}') as AppConfig
}

// The app lives under <relative_url_root>/glance, and its data under <relative_url_root>/glance/api, so the
// base path (and the Redmine login page) follow from where the data is.
export function pathsFor(config: AppConfig): Paths {
  const base = config.api.replace(/\/api\/?$/, '')
  return { base, root: base.replace(/\/glance$/, '') }
}

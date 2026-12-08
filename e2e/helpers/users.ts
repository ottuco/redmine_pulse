// The demo people of test/e2e_seed.rb (fictional; the password exists only in the throwaway test database).
export const PASSWORD = 'demo-pass-123';

export const USERS = {
  mira: { login: 'mira', name: 'Mira Lund', role: 'lead', admin: true },
  teo: { login: 'teo', name: 'Teo Marin', role: 'developer', admin: false },
  ines: { login: 'ines', name: 'Ines Duarte', role: 'qa', admin: false },
  rafa: { login: 'rafa', name: 'Rafa Okoye', role: 'csd', admin: false },
  noor: { login: 'noor', name: 'Noor Haddad', role: 'pm', admin: false },
  zed: { login: 'zed', name: 'Zed Quill', role: 'none: active, member of no project', admin: false },
} as const;

export type UserKey = keyof typeof USERS;

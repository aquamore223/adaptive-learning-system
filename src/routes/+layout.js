// Client-side only: Supabase auth is stored in the browser and the app uses
// adapter-static. Disabling SSR keeps the Supabase client simple and avoids
// leaking sessions between requests.
export const ssr = false;
export const prerender = false;

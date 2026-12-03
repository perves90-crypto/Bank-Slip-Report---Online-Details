// Public browser configuration only. Supabase publishable keys are designed for client use.
// Data access must always be protected by PostgreSQL Row Level Security (RLS).
window.SUPABASE_URL = "https://bgdynpjfozkcdxdllela.supabase.co";
window.SUPABASE_PUBLISHABLE_KEY = "sb_publishable_jHYeOskjE7ccFqbOsTDCKA_VPKOeErW";
window.supabaseClient = null;
if (window.supabase?.createClient) {
  window.supabaseClient = window.supabase.createClient(
    window.SUPABASE_URL,
    window.SUPABASE_PUBLISHABLE_KEY,
    {
      auth: {
        persistSession: true,
        autoRefreshToken: true,
        detectSessionInUrl: true
      }
    }
  );
}

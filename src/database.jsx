import { createClient } from '@neon/neon-js/supabase';

const dataUrl = import.meta.env.NEON_DATA_API_URL || '';

// Without this setting the home page still opens, and sign in says what is missing.
export const isConnected = dataUrl !== '';

// Sign in goes through this site's own address (see vercel.json and vite.config.js).
// Safari drops the cookie when it comes from another domain.
export const db = createClient({
    auth: { url: `${window.location.origin}/neon-auth` },
    dataApi: { url: dataUrl || 'https://not-connected.invalid' },
});

export const account = db.auth.getBetterAuthInstance();

import { createClient } from '@supabase/supabase-js';

const url = import.meta.env.VITE_SUPABASE_URL || '';
const key = import.meta.env.VITE_SUPABASE_ANON_KEY || '';

// Without both settings the home page still opens, and sign in says what is missing.
export const isConnected = /^https?:\/\//.test(url) && key !== '';

export const supabase = createClient(isConnected ? url : 'https://not-connected.invalid', key || 'none');

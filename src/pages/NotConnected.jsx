import React from 'react';
import { Link } from 'react-router-dom';

const NotConnected = () => (
    <main className="min-h-screen bg-slate-50 flex items-center justify-center px-6">
        <div className="max-w-lg">
            <h1 className="text-3xl font-bold text-slate-900 mb-4">Sign in is not open yet</h1>
            <p className="text-slate-600 leading-relaxed mb-4">This site has no database connected, so accounts can't be created or opened.</p>
            <p className="text-slate-600 leading-relaxed mb-8">Site owner: set <code className="font-semibold">VITE_SUPABASE_URL</code> and <code className="font-semibold">VITE_SUPABASE_ANON_KEY</code> in the hosting settings, then deploy again.</p>
            <Link to="/" className="font-semibold text-blue-600 hover:text-blue-700 underline">Back to the home page</Link>
        </div>
    </main>
);

export default NotConnected;

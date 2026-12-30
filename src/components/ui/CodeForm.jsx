import React, { useState } from 'react';
import { authButton, authInput } from './AuthCard';

// Asks for the 6-digit code from the email. `onCode` and `onResend` return a problem, or nothing.
const CodeForm = ({ email, action, onCode, onResend, children }) => {
    const [code, setCode] = useState('');
    const [error, setError] = useState('');
    const [note, setNote] = useState('');
    const [loading, setLoading] = useState(false);

    const run = async (work, done) => {
        setLoading(true);
        setError('');
        setNote('');
        const problem = await work();
        setLoading(false);
        if (problem) setError(problem.message);
        else if (done) setNote(done);
    };

    return (
        <form className="space-y-6" onSubmit={(e) => { e.preventDefault(); run(() => onCode(code)); }}>
            <p className="text-sm text-slate-700">We sent a 6-digit code to <b>{email}</b>. Check the spam folder too.</p>
            {error && <p className="bg-red-50 border-l-4 border-red-500 p-4 rounded-md text-sm text-red-700" role="alert">{error}</p>}
            {note && <p className="bg-emerald-50 border-l-4 border-emerald-500 p-4 rounded-md text-sm text-emerald-800" role="status">{note}</p>}
            <label className="block text-sm font-medium text-slate-700">
                Code from the email
                <input inputMode="numeric" autoComplete="one-time-code" required autoFocus pattern="[0-9]{6}" maxLength={6} title="6 digits"
                    className={`${authInput} text-lg tracking-[0.4em]`} value={code} onChange={(e) => setCode(e.target.value.replace(/\D/g, ''))} />
            </label>
            {children}
            <button type="submit" disabled={loading} className={authButton}>{loading ? 'One moment...' : action}</button>
            <button type="button" disabled={loading} onClick={() => run(onResend, 'A new code is on its way.')} className="w-full text-sm font-medium text-blue-600 hover:text-blue-500 disabled:opacity-60">Send a new code</button>
        </form>
    );
};

export default CodeForm;

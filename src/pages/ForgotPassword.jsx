import React, { useState } from 'react';
import { useAuth } from '../context/AuthContext';
import AuthCard, { authButton, authInput } from '../components/ui/AuthCard';

const ForgotPassword = () => {
    const { sendPasswordReset } = useAuth();
    const [email, setEmail] = useState('');
    const [sent, setSent] = useState(false);
    const [error, setError] = useState('');
    const [loading, setLoading] = useState(false);

    const handleSubmit = async (e) => {
        e.preventDefault();
        setLoading(true);
        setError('');
        const { error: sendError } = await sendPasswordReset(email.trim());
        setLoading(false);
        if (sendError) {
            setError(sendError.status === 429 ? 'Too many requests. Wait a few minutes and try again.' : 'The email could not be sent. Check your internet connection and try again.');
        } else {
            setSent(true);
        }
    };

    if (sent) {
        return (
            <AuthCard title="Check your email">
                <p className="text-sm text-slate-700" role="status">If an account uses <b>{email.trim()}</b>, a link to set a new password is on its way. Check the spam folder too.</p>
            </AuthCard>
        );
    }

    return (
        <AuthCard title="Reset your password" subtitle="We'll email you a link to set a new one.">
            <form className="space-y-6" onSubmit={handleSubmit}>
                {error && <p className="bg-red-50 border-l-4 border-red-500 p-4 rounded-md text-sm text-red-700" role="alert">{error}</p>}
                <label className="block text-sm font-medium text-slate-700">
                    Email address
                    <input type="email" required autoComplete="email" className={authInput} value={email} onChange={(e) => setEmail(e.target.value)} />
                </label>
                <button type="submit" disabled={loading} className={authButton}>{loading ? 'Sending...' : 'Send reset link'}</button>
            </form>
        </AuthCard>
    );
};

export default ForgotPassword;

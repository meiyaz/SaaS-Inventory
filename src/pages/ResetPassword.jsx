import React, { useState } from 'react';
import { Link, useNavigate } from 'react-router-dom';
import { useAuth } from '../context/AuthContext';
import { useToast } from '../context/ToastContext';
import AuthCard, { authButton, authInput } from '../components/ui/AuthCard';

// Opened from the link in the reset email. The link signs the person in, so `user` is set when it is valid.
const ResetPassword = () => {
    const { user, updatePassword } = useAuth();
    const toast = useToast();
    const navigate = useNavigate();
    const [password, setPassword] = useState('');
    const [again, setAgain] = useState('');
    const [error, setError] = useState('');
    const [loading, setLoading] = useState(false);

    if (!user) {
        return (
            <AuthCard title="This link has expired">
                <p className="text-sm text-slate-700">Reset links work once and for a short time. <Link to="/forgot-password" className="font-medium text-blue-600 hover:text-blue-500">Get a new link</Link></p>
            </AuthCard>
        );
    }

    const handleSubmit = async (e) => {
        e.preventDefault();
        if (password !== again) {
            setError('The two passwords are not the same.');
            return;
        }
        setLoading(true);
        setError('');
        const { error: updateError } = await updatePassword(password);
        setLoading(false);
        if (updateError) {
            setError(updateError.message || 'The password could not be changed. Try again.');
            return;
        }
        toast('Password changed', 'success');
        navigate('/dashboard');
    };

    return (
        <AuthCard title="Set a new password" subtitle={user.email}>
            <form className="space-y-6" onSubmit={handleSubmit}>
                {error && <p className="bg-red-50 border-l-4 border-red-500 p-4 rounded-md text-sm text-red-700" role="alert">{error}</p>}
                <label className="block text-sm font-medium text-slate-700">
                    New password (8 or more characters)
                    <input type="password" required minLength={8} autoComplete="new-password" className={authInput} value={password} onChange={(e) => setPassword(e.target.value)} />
                </label>
                <label className="block text-sm font-medium text-slate-700">
                    Type it again
                    <input type="password" required minLength={8} autoComplete="new-password" className={authInput} value={again} onChange={(e) => setAgain(e.target.value)} />
                </label>
                <button type="submit" disabled={loading} className={authButton}>{loading ? 'Saving...' : 'Save password'}</button>
            </form>
        </AuthCard>
    );
};

export default ResetPassword;

import React, { useState } from 'react';
import { useNavigate } from 'react-router-dom';
import { useAuth } from '../context/AuthContext';
import { useToast } from '../context/ToastContext';
import AuthCard, { authButton, authInput } from '../components/ui/AuthCard';
import CodeForm from '../components/ui/CodeForm';

const ForgotPassword = () => {
    const { sendCode, resetPassword, login, refresh } = useAuth();
    const toast = useToast();
    const navigate = useNavigate();
    const [email, setEmail] = useState('');
    const [password, setPassword] = useState('');
    const [sent, setSent] = useState(false);
    const [error, setError] = useState('');
    const [loading, setLoading] = useState(false);

    const send = () => sendCode(email, 'forget-password');

    const handleSubmit = async (e) => {
        e.preventDefault();
        setLoading(true);
        setError('');
        const problem = await send();
        setLoading(false);
        if (problem) setError(problem.message);
        else setSent(true);
    };

    const save = async (code) => {
        const problem = (await resetPassword(email, code, password)) || (await login(email, password));
        if (problem) return problem;
        await refresh();
        toast('Password changed', 'success');
        navigate('/dashboard');
    };

    if (sent) {
        return (
            <AuthCard title="Set a new password" subtitle="The code comes only if this email has an account.">
                <CodeForm email={email} action="Save password" onCode={save} onResend={send}>
                    <label className="block text-sm font-medium text-slate-700">
                        New password (8 or more characters)
                        <input type="password" required minLength={8} autoComplete="new-password" className={authInput} value={password} onChange={(e) => setPassword(e.target.value)} />
                    </label>
                </CodeForm>
            </AuthCard>
        );
    }

    return (
        <AuthCard title="Reset your password" subtitle="We'll email you a code to set a new one.">
            <form className="space-y-6" onSubmit={handleSubmit}>
                {error && <p className="bg-red-50 border-l-4 border-red-500 p-4 rounded-md text-sm text-red-700" role="alert">{error}</p>}
                <label className="block text-sm font-medium text-slate-700">
                    Email address
                    <input type="email" required autoComplete="email" className={authInput} value={email} onChange={(e) => setEmail(e.target.value.trim())} />
                </label>
                <button type="submit" disabled={loading} className={authButton}>{loading ? 'Sending...' : 'Send code'}</button>
            </form>
        </AuthCard>
    );
};

export default ForgotPassword;

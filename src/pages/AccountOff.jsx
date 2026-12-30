import React from 'react';
import { useAuth } from '../context/AuthContext';
import AuthCard, { authButton } from '../components/ui/AuthCard';

const AccountOff = () => {
    const { user, logout } = useAuth();
    return (
        <AuthCard title="Your access is switched off" subtitle={user.email}>
            <p className="text-sm text-slate-700 mb-6">An admin of your workspace turned off this account. Ask them to switch it on again.</p>
            <button type="button" onClick={logout} className={authButton}>Sign out</button>
        </AuthCard>
    );
};

export default AccountOff;

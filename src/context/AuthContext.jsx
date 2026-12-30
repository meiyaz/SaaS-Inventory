import React, { createContext, useCallback, useContext, useEffect, useRef, useState } from 'react';
import { account, db } from '../database';

const AuthContext = createContext({});

export const useAuth = () => useContext(AuthContext);

const NOBODY = { role: null, orgId: null, orgName: null, permissions: [], disabled: false };

// The sign-in service names most problems by code. Problems with an emailed code only differ in their text.
const MESSAGES = {
    invalid_credentials: 'Wrong email or password.',
    user_already_exists: 'This email has an account already. Sign in instead.',
    email_exists: 'This email has an account already. Sign in instead.',
    weak_password: 'Use a longer password, with 8 or more characters.',
    email_address_invalid: 'This email address does not look right.',
    'invalid otp': 'This code is not right. Check the newest email.',
    'otp expired': 'This code is too old. Send a new one.',
    'too many attempts': 'Too many wrong codes. Send a new one.',
};

// Runs one sign-in step. Returns nothing when it worked, or the code and text of the problem.
async function attempt(step) {
    let problem;
    try {
        problem = (await step()).error;
    } catch (error) {
        problem = error;
    }
    if (!problem) return null;
    const { code } = problem;
    if (problem.status === 429) return { code, message: 'Too many tries. Wait a few minutes and try again.' };
    return { code, message: MESSAGES[code] || MESSAGES[problem.message?.toLowerCase()] || problem.message || 'That did not work. Check your internet connection and try again.' };
}

export const AuthProvider = ({ children }) => {
    const [user, setUser] = useState(null);
    const [workspace, setWorkspace] = useState(NOBODY);
    const [loading, setLoading] = useState(true);
    const current = useRef(undefined);

    // Joins the workspace the person was invited to, then reads their role
    const loadWorkspace = useCallback(async (userId) => {
        const { error: openError } = await db.rpc('open_workspace');
        if (openError) throw new Error(openError.message);
        const { data, error } = await db
            .from('organization_members')
            .select('role, is_active, organization_id, organizations(role_settings, name)')
            .eq('user_id', userId)
            .maybeSingle();
        if (error) throw new Error(error.message);

        const next = !data ? NOBODY
            : !data.is_active ? { ...NOBODY, disabled: true }
                : {
                    role: data.role,
                    orgId: data.organization_id,
                    orgName: data.organizations?.name || null,
                    permissions: data.role === 'ADMIN' ? ['ADMIN_ALL'] : (data.organizations?.role_settings || {})[data.role] || [],
                    disabled: false,
                };
        setWorkspace(next);
        return next;
    }, []);

    const enter = useCallback(async (nextUser) => {
        const id = nextUser?.id ?? null;
        if (current.current === id) return;
        current.current = id;
        setLoading(true);
        setUser(nextUser ?? null);
        try {
            if (id) await loadWorkspace(id);
            else setWorkspace(NOBODY);
        } catch (error) {
            console.warn('Could not open the workspace:', error.message);
            setWorkspace(NOBODY);
        } finally {
            setLoading(false);
        }
    }, [loadWorkspace]);

    useEffect(() => {
        db.auth.getSession().then(({ data }) => enter(data?.session?.user), () => enter(null));
        const { data: { subscription } } = db.auth.onAuthStateChange((event, session) => {
            if (event !== 'INITIAL_SESSION') enter(session?.user);
        });
        return () => subscription.unsubscribe();
    }, [enter]);

    // Used after a step that signs the person in, so the next screen knows them
    const refresh = async () => {
        const { data } = await db.auth.getSession({ forceFetch: true });
        const nextUser = data?.session?.user ?? null;
        current.current = nextUser?.id ?? null;
        setUser(nextUser);
        return nextUser ? loadWorkspace(nextUser.id) : null;
    };

    const value = {
        user,
        confirmed: Boolean(user?.email_confirmed_at),
        ...workspace,
        loading,
        refresh,
        login: (email, password) => attempt(() => account.signIn.email({ email, password })),
        register: (email, password) => attempt(() => account.signUp.email({ email, password, name: email.split('@')[0] })),
        sendCode: (email, type) => attempt(() => account.emailOtp.sendVerificationOtp({ email, type })),
        confirmEmail: (email, otp) => attempt(() => account.emailOtp.verifyEmail({ email, otp })),
        resetPassword: (email, otp, password) => attempt(() => account.emailOtp.resetPassword({ email, otp, password })),
        logout: async () => {
            await db.auth.signOut();
            await enter(null);
        },
    };

    return <AuthContext.Provider value={value}>{children}</AuthContext.Provider>;
};

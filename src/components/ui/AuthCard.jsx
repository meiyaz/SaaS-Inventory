import React from 'react';
import { Link } from 'react-router-dom';
import { Lock } from 'lucide-react';

export const authInput = "mt-1 block w-full px-3 sm:text-sm border-slate-300 rounded-lg py-3 bg-slate-50 border transition-colors outline-none hover:bg-white focus:ring-blue-500 focus:border-blue-500";
export const authButton = "w-full flex justify-center py-3 px-4 rounded-lg shadow-sm text-sm font-medium text-white bg-blue-600 hover:bg-blue-700 focus:outline-none focus:ring-2 focus:ring-offset-2 focus:ring-blue-500 transition-all disabled:opacity-70 disabled:cursor-not-allowed";

const AuthCard = ({ title, subtitle, children }) => (
    <div className="min-h-screen bg-slate-50 flex flex-col justify-center py-12 px-4 sm:px-6">
        <div className="mx-auto w-full max-w-md text-center">
            <div className="mx-auto h-16 w-16 bg-blue-600 rounded-2xl flex items-center justify-center shadow-lg shadow-blue-500/30">
                <Lock className="text-white h-8 w-8" />
            </div>
            <h1 className="mt-6 text-3xl font-extrabold text-slate-900 tracking-tight">{title}</h1>
            {subtitle && <p className="mt-2 text-sm text-slate-500">{subtitle}</p>}
        </div>
        <div className="mt-8 mx-auto w-full max-w-md bg-white py-8 px-4 shadow-xl shadow-slate-200/50 rounded-2xl sm:px-10 border border-slate-100">
            {children}
            <p className="mt-6 text-center text-sm">
                <Link to="/login" className="font-medium text-blue-600 hover:text-blue-500">Back to sign in</Link>
            </p>
        </div>
    </div>
);

export default AuthCard;

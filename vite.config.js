import { defineConfig, loadEnv } from 'vite';
import react from '@vitejs/plugin-react';

// https://vitejs.dev/config/
export default defineConfig(({ mode }) => {
  const { NEON_AUTH_BASE_URL } = loadEnv(mode, process.cwd(), '');
  return {
    plugins: [react()],
    // Only the public address of the data service reaches the browser
    envPrefix: ['VITE_', 'NEON_DATA_API_URL'],
    server: {
      // On Vercel, api/neon-auth.js does this
      proxy: NEON_AUTH_BASE_URL && {
        '/neon-auth': { target: NEON_AUTH_BASE_URL, changeOrigin: true, rewrite: (path) => path.replace('/neon-auth', '') },
      },
    },
  };
});

// Sends sign-in requests on to Neon. The browser only talks to this site, so its cookies also work in Safari.
const FORWARD = ['authorization', 'content-type', 'referer', 'user-agent', 'x-neon-client-info'];
const RETURN = ['content-type', 'set-auth-jwt', 'set-auth-token', 'retry-after', 'x-retry-after'];

async function forward(request) {
  const base = process.env.NEON_AUTH_BASE_URL?.replace(/\/$/, '');
  if (!base) return Response.json({ message: 'No database is connected.' }, { status: 503 });

  const from = new URL(request.url, 'http://localhost');
  const to = new URL(`${base}/${from.searchParams.get('path') ?? ''}`);
  if (!to.href.startsWith(`${base}/`)) return Response.json({ message: 'Not found.' }, { status: 404 });
  from.searchParams.delete('path');
  to.search = from.search;

  const headers = new Headers({ origin: request.headers.get('origin') || `https://${request.headers.get('host')}` });
  for (const name of FORWARD) if (request.headers.has(name)) headers.set(name, request.headers.get(name));
  // Other cookies of this site are none of Neon's business
  const cookies = (request.headers.get('cookie') || '').split('; ').filter((cookie) => /^(__(Secure|Host)-)?(neon-?auth|better-auth)/i.test(cookie));
  if (cookies.length) headers.set('cookie', cookies.join('; '));

  let answer;
  try {
    const body = request.method === 'GET' ? undefined : await request.text();
    answer = await fetch(to, { method: request.method, headers, body, redirect: 'manual', signal: AbortSignal.timeout(20000) });
  } catch (error) {
    console.error('Neon did not answer:', error.message);
    return Response.json({ message: 'The sign-in service does not answer. Try again in a minute.' }, { status: 502 });
  }
  const back = new Headers({ 'cache-control': 'no-store' });
  for (const name of RETURN) if (answer.headers.has(name)) back.set(name, answer.headers.get(name));
  for (const cookie of answer.headers.getSetCookie()) back.append('set-cookie', cookie);
  return new Response(answer.body, { status: answer.status, headers: back });
}

export { forward as GET, forward as POST };

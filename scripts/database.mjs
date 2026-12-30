// Prepares the database. Runs before every build, and does nothing when the tables are there already.
import { readFile } from 'node:fs/promises';
import postgres from 'postgres';

const url = process.env.DATABASE_URL;
const [task, email] = process.argv.slice(2);
const file = (name) => readFile(new URL(`../sql/${name}`, import.meta.url), 'utf8');

if (!url) {
  console.log('DATABASE_URL is not set, so no database was prepared.');
  process.exit(0);
}
if (process.env.VERCEL_ENV === 'preview') {
  console.log('A preview build does not change the database.');
  process.exit(0);
}

const local = ['localhost', '127.0.0.1'].includes(new URL(url).hostname);
const sql = postgres(url, { ssl: local ? false : 'require', prepare: false, max: 1, onnotice: () => {} });
try {
  await sql.begin(async (tx) => {
    // Two builds at once wait for each other
    await tx`select pg_advisory_xact_lock(515151)`;
    const [has] = await tx`
      select to_regclass('public.organizations') is not null as tables,
             to_regclass('neon_auth."user"') is not null as auth,
             to_regprocedure('auth.user_id()') is not null as data_api`;
    if (!has.auth || !has.data_api) {
      throw new Error('Auth or the Data API is off for this database. Switch both on in the Neon console, then build again.');
    }
    if (!has.tables) {
      await tx.unsafe(await file('001_schema.sql'));
      console.log('Made the tables.');
    } else {
      console.log('The tables are there already.');
    }
    if (task === 'demo') {
      await tx.unsafe(await file('demo_data.sql'));
      const added = await tx`
        with me as (
          insert into public.users (id, email) select id, lower(email) from neon_auth."user" where lower(email) = ${String(email).toLowerCase()}
          on conflict (id) do update set email = excluded.email returning id)
        insert into public.organization_members (organization_id, user_id, role)
        select '99999999-0000-0000-0000-000000000001', id, 'ADMIN' from me
        on conflict (user_id) do nothing returning user_id`;
      console.log(added.length ? `Example companies added, and ${email} manages the first one.` : 'Example companies added. No workspace was changed: sign up first, with an email that has none yet.');
    }
  });
} finally {
  await sql.end();
}

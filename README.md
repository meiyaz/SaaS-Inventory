# SaaS Inventory Manager

Stock and project tracking for companies that install hardware. Each company gets its own workspace.

Live: https://saa-s-inventory.vercel.app

## Built with

- React, Vite, Tailwind CSS, React Router
- [Neon](https://neon.com): Postgres, sign-in (Neon Auth) and the Data API

## How it fits together

- The browser reads and writes data through the Neon Data API. Row level security in `sql/001_schema.sql` keeps every company's data apart, so the rules hold even if someone calls the API by hand.
- Sign-in goes through this site's own address (`api/neon-auth.js`), because Safari drops cookies from other domains.
- A person belongs to one workspace. The first person makes it and is its admin. Everyone else is invited by email on the Team page, signs up with that email, and picks their own password.
- Emails are confirmed with a 6-digit code before a workspace can be made or joined.

## Local setup

You need Node 20 or newer.

```bash
git clone https://github.com/meiyaz/saas-inventory.git
cd saas-inventory
npm install
```

Make a project on Neon, switch on **Auth** and the **Data API** for it, and put its three addresses in `.env.local`:

```bash
DATABASE_URL=postgresql://...
NEON_AUTH_BASE_URL=https://...neonauth.../neondb/auth
NEON_DATA_API_URL=https://...apirest.../neondb/rest/v1
```

Then make the tables and start:

```bash
node --env-file=.env.local scripts/database.mjs
npm run dev
```

To try it with two example companies, sign up first and then run this with your email:

```bash
node --env-file=.env.local scripts/database.mjs demo you@example.com
```

## Hosting on Vercel

1. In the Vercel project open **Storage**, create a Neon database with Auth on, and connect it to the project. Vercel then sets all three addresses.
2. Deploy. The build makes the tables the first time and leaves them alone after that.

Neon trusts the project's production address by itself. For another domain, add it in the Neon console under **Auth > Configuration > Domains**.

Codes are sent from Neon's shared address. For real use, set your own email server in the Neon console under **Auth**.

## Tests

```bash
npm test
```

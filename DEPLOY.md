# MOVO — Go Live Guide (VS Code → GitHub → Supabase → Vercel)

Everything below is **free tier**. Total cost: **R0**. Time: about **45–60 minutes**.

You will end with:
- a **GitHub repo** holding the code
- a **Supabase project** with the database, auth and realtime
- a **live Vercel URL** (e.g. `movo-xyz.vercel.app`) that anyone can open
- two real browsers (customer + driver) doing a real live job against each other

---

## PART 0 — Get the three free accounts (10 min)

| # | Service | What for | Free tier |
|---|---------|----------|-----------|
| 1 | **GitHub** | store the code | unlimited public/private repos |
| 2 | **Supabase** | database + login + realtime | 500 MB DB, 1 GB storage, 5 GB bandwidth, 200 MAU |
| 3 | **Vercel** | host the website | unlimited deploys, 100 GB bandwidth |

Sign up with Google if you like — same account for all three is fine.

---

## PART 1 — Open the project in VS Code (5 min)

1. Download/copy the `movo` folder from this workspace to your computer (e.g. `C:\movo` or `~/movo`).
2. Open **VS Code** → `File` → `Open Folder…` → select the `movo` folder.
3. Open the terminal in VS Code: `` Ctrl + ` `` (Windows) / `` ⌃` `` (Mac).
4. Install the recommended extensions (click the Extensions icon → "Install All"):
   - **ESLint** → `dbaeumer.vscode-eslint`
   - **Prettier** → `esbenp.prettier-vscode`
   - **Supabase** (optional, for browsing your DB) → `Supabase.vscode-supabase`

### Run it right now (demo mode — no backend needed)

```bash
npm install
npm run dev
```

Open **http://localhost:5173** → the app boots in **demo mode** (fake drivers, fake quotes, works offline).
This proves your setup is good before you touch the cloud.

---

## PART 2 — Push it to GitHub (10 min)

**A. Create the repo**
1. Go to https://github.com/new
2. Owner: your account · Name: `movo` · Visibility: **Private** (or Public) · ☑ *Add a README* → **Create repository**

**B. Connect it from VS Code's terminal**

```bash
cd movo
git init
git add .
git commit -m "MOVO v1 — Uber-style mover marketplace"
git branch -M main
git remote add origin https://github.com/YOUR_USERNAME/movo.git
git push -u origin main
```

> If git asks for credentials: username = your GitHub username, password = a **Personal Access Token**
> (GitHub → Settings → Developer settings → Personal access tokens → *Generate* → tick `repo`).
> Or use the **GitHub CLI**: `gh auth login` then `gh repo create movo --private --source=. --push`.

> Your `.gitignore` already excludes `.env.local`, so your Supabase keys are never committed.

---

## PART 3 — Create the Supabase database (20 min)

1. Go to https://supabase.com → **New project**
   - Organisation: your name · Project name: `movo` · Database password: **invent one and save it** · Region: **Johannesburg (af-1)** if offered, else closest
   - Wait ~2 minutes while it provisions.

2. **Run the schema**
   - Open **SQL Editor** → **New query**
   - Open the file `supabase/schema.sql` from this project, copy **everything**, paste it in, press **Run**.
   - You should see no red errors. It creates 6 tables, RLS policies, realtime publication, a photo bucket and 5 seeded drivers.

3. **Turn on email login**
   - **Authentication → Providers → Email** → enable it.
   - (Optional) **Authentication → Sign In / Providers → Email → Confirm email**: turn **off** if you want instant sign-up without checking an inbox. Turn it **on** for production.

4. **Grab your keys**
   - **Project Settings → API** (or **Settings → API Keys** on the new UI)
   - Copy **Project URL** and the **anon / publishable** key.

---

## PART 4 — Connect the app to Supabase (5 min)

In the VS Code terminal at the project root:

```bash
cp .env.example .env.local
```

Open `.env.local` and paste your values:

```env
VITE_SUPABASE_URL=https://YOUR-PROJECT-REF.supabase.co
VITE_SUPABASE_ANON_KEY=eyJhbGciOi...your-anon-key...
```

Restart the dev server (`Ctrl+C` then `npm run dev`).

**Now the app is live-mode:** you get a sign-up screen, accounts are stored in Supabase, quotes/trips sync in realtime.
> `VITE_` variables are public by design — the *anon* key is safe in the browser. Never put the `service_role` key in the frontend.

---

## PART 5 — Deploy to Vercel (10 min)

1. Go to https://vercel.com → **Add New… → Project** → **Import** the `movo` repo.
2. Framework preset: **Vite** (auto-detected) · Build command: `npm run build` · Output: `dist` → **Deploy**.
3. Add the environment variables (vercel dashboard → your project → **Settings → Environment Variables**):
   - `VITE_SUPABASE_URL` → your project URL
   - `VITE_SUPABASE_ANON_KEY` → your anon key
   - Tick **Production**, **Preview** and **Development**, then **Save** and redeploy.
4. Deploy again (**Deployments → ⋯ → Redeploy**) so the env vars take effect.

**You now have a live URL** 🎉 — e.g. `https://movo.vercel.app`

5. Tell Supabase about it: **Authentication → URL Configuration → Site URL** = `https://movo.vercel.app`
   and add it under **Redirect URLs**.

---

## PART 6 — Test the real marketplace (10 min)

1. Open the live URL in **Chrome** (customer) and **Incognito / another browser** (driver) — or use a phone on mobile data for the driver.
2. **Customer tab** → Sign up (choose *I want to move*) → Get mover quotes → *Get quotes*.
3. **Driver tab** → Sign up (choose *Drive & earn*) → you get a **NEW REQUEST** card instantly (realtime) → **Send price** → e.g. R480.
4. Back in the **customer** tab: the driver's quote appears in the list with **"Your bid"** — no refresh needed.
5. Customer taps **Select** → the driver tab flips straight to **New job accepted** with the pickup/drop-off.
6. Driver taps **Start navigation → I've arrived → Load & secure items → confirm → Let's drive → Arrived → Unload complete**.
7. The customer sees the trip timeline advance live and lands on the receipt → rate + tip.
8. Check **Supabase → Table Editor → jobs / quotes / job_events / reviews** — your data is really there.

---

## PART 7 — Production checklist

- [ ] **Custom domain** — Vercel → Settings → Domains → add `yourdomain.co.za`
- [ ] **Email confirmation ON** in Supabase for real sign-ups
- [ ] **Password reset / Google login** — Supabase → Authentication → Providers
- [ ] **Rate limits** — Supabase → Authentication → Rate Limits (protects you from abuse on the free tier)
- [ ] **Storage bucket limits** — bucket `job-photos` is public for now; make it private + signed URLs for production
- [ ] **Monitoring** — Vercel Analytics (free) + Supabase logs
- [ ] **Backups** — Supabase → Database → Backups (free tier: 7 days)

---

## Troubleshooting

| Symptom | Fix |
|---|---|
| "Sign in to request a mover" toast | You are in demo mode — `.env.local` is missing or the dev server wasn't restarted |
| Sign-up works but no profile | Run `supabase/schema.sql` again (it is idempotent) |
| Driver never sees the new request | Realtime not enabled → run the SQL, then confirm **quotes/jobs/job_events/messages** are in `supabase_realtime` (Dashboard → Database → Replication) |
| "duplicate key value violates unique constraint quotes_job_id_driver_id" | Driver bid twice — the code upserts, so just refresh |
| Vercel shows a blank page | Env vars missing → add them and **Redeploy** (not just restart) |
| CORS error | Supabase → Settings → API → add your Vercel URL to **Allowed Origins** |
| 404 on refresh | `vercel.json` rewrites handle this — make sure it deployed |

---

## What's next (production roadmap)

1. **Real GPS** — driver app posts `lat/lng` every 10 s to a `driver_locations` table; customer map follows it
2. **Push notifications** — Supabase Edge Function + FCM/APNs for "new job near you"
3. **Payments** — Yoco/PayFast/Stripe checkout + `payment_intent` on the job
4. **In-app chat** — the `messages` table and realtime channel are already wired; build the bubbles UI
5. **Native apps** — wrap the same Vite build with Capacitor for Android/iOS
6. **Fare rules** — move the pricing engine from `src/lib/geo.ts` into a Postgres function so the server is the source of truth

---

## Command cheat-sheet

```bash
npm install          # install deps
npm run dev          # local dev server (demo mode without .env.local)
npm run build        # production build → dist/
npm run preview      # preview the production build locally
git add . && git commit -m "wip"
git push             # pushes to GitHub → Vercel auto-deploys
```

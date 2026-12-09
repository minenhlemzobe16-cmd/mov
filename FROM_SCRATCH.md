# MOVO — Build It From Scratch (VS Code)

Every file, in the order you should create it, with **what goes where** and **why**.
Two ways to use this guide:

- **Path A — 60 seconds (recommended):** paste `bootstrap-movo.sh` into the VS Code terminal. It writes all 41 files for you, installs the deps and builds.
- **Path B — learn it:** create each file yourself in the order below. Each entry says the exact path to create, what to paste, and what it does.

---

## PATH A — the 60-second build

**1.** Open VS Code → `File ▸ Open Folder…` → pick an empty parent folder (e.g. `~/`).

**2.** Open the terminal (`` Ctrl + ` `` / `` ⌃` ``) and create the builder file:

```bash
curl -o bootstrap-movo.sh https://YOUR-LINK/bootstrap-movo.sh   # or paste the file you downloaded
```

**3.** Run it:

```bash
bash bootstrap-movo.sh
```

> **Windows users:** don't use PowerShell for this one. Right-click inside the folder →
> **Open in Git Bash** (install Git for Windows if needed), or use WSL. Then run
> `bash bootstrap-movo.sh`. Everything after this works fine in PowerShell too.

It prints exactly what it does and ends with:

```
  MOVO is ready.
  Start it:      cd ~/movo && npm run dev
  Then open:     http://localhost:5173
```

**4.** Start it:

```bash
cd ~/movo
npm run dev
```

🎉 You now have the whole MOVO app running in **demo mode** (no backend needed yet).
Then continue with **PART 2 → 5** below to connect Supabase, GitHub and Vercel.

---

## PATH B — create every file yourself

### STEP 1 — Project skeleton

**Terminal (in VS Code):**

```bash
npm create vite@latest movo -- --template react-ts
cd movo
npm install
npm i @supabase/supabase-js lucide-react
npm i -D tailwindcss @tailwindcss/vite
```

Then delete the template files you won't use:

```bash
rm src/App.css src/assets/react.svg
```

**`vite.config.ts`** — *replace the whole file* (adds React + Tailwind plugins, opens the dev server on all interfaces so Vercel & your phone can reach it):

```ts
import { defineConfig } from 'vite'
import react from '@vitejs/plugin-react'
import tailwindcss from '@tailwindcss/vite'

export default defineConfig({
  plugins: [react(), tailwindcss()],
  server: {
    host: '0.0.0.0',
    port: 5173,
    allowedHosts: true,
  },
})
```

**`index.html`** — *replace the whole file* (sets the app title + mobile viewport):

```html
<!doctype html>
<html lang="en">
  <head>
    <meta charset="UTF-8" />
    <meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0, user-scalable=no" />
    <meta name="theme-color" content="#0B5FD6" />
    <title>MOVO — Move anything, like Uber</title>
  </head>
  <body>
    <div id="root"></div>
    <script type="module" src="/src/main.tsx"></script>
  </body>
</html>
```

**`src/index.css`** — *replace the whole file*. This is the **blue & white theme**: all brand colours, the phone-frame styles and every animation.

```css
@import "tailwindcss";

@theme {
  --font-sans: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, "Helvetica Neue",
    "Noto Sans", Arial, sans-serif;

  --color-brand-50: #eff5ff;
  --color-brand-100: #dbe9ff;
  --color-brand-200: #bfd7ff;
  --color-brand-300: #93bbff;
  --color-brand-400: #5f98ff;
  --color-brand-500: #3479ff;
  --color-brand-600: #0b5fd6;
  --color-brand-700: #0a4ca8;
  --color-brand-800: #0d3f84;
  --color-brand-900: #10356b;
  --color-brand-950: #081f41;

  --color-ink: #0b1524;
  --color-ink-2: #1b2a3d;
  --color-muted: #64748b;
  --color-line: #e6edf6;

  --color-mint: #00c2a8;
  --color-amber: #ffb020;
  --color-coral: #f2506e;
}

@layer base {
  * { -webkit-tap-highlight-color: transparent; }
  html, body, #root { height: 100%; }
  body {
    margin: 0;
    background: #eaf0fa;
    color: var(--color-ink);
    font-family: var(--font-sans);
    -webkit-font-smoothing: antialiased;
    overscroll-behavior: none;
  }
  button { font-family: inherit; }
  input, select, textarea { font-family: inherit; }
  ::-webkit-scrollbar { width: 0; height: 0; }
}

@layer components {
  .card {
    border-radius: 1.25rem;
    background: #fff;
    box-shadow: 0 1px 2px rgba(8,31,65,.04), 0 8px 24px -12px rgba(8,31,65,.18);
  }
  .card-soft { border-radius: 1.25rem; background: #fff; border: 1px solid var(--color-line); }
  .hairline { border-bottom: 1px solid var(--color-line); }
  .press { transition: transform .12s ease, opacity .12s ease; }
  .press:active { transform: scale(.97); opacity: .92; }
  .btn-primary {
    background-image: linear-gradient(135deg, #3479ff 0%, #0b5fd6 55%, #0a4ca8 100%);
    color: #fff;
    box-shadow: 0 10px 22px -10px rgba(11,95,214,.75);
  }
  .btn-dark { background: #0b1524; color: #fff; }
  .input-field {
    width: 100%; border-radius: .875rem; border: 1px solid var(--color-line);
    background: #f6f9fe; padding: .75rem .875rem; font-size: .9375rem;
    color: var(--color-ink); outline: none;
  }
  .input-field:focus {
    border-color: var(--color-brand-400); background: #fff;
    box-shadow: 0 0 0 3px rgba(52,121,255,.12);
  }
  .sheet-shadow { box-shadow: 0 -12px 40px -12px rgba(8,31,65,.35); }
  .scroll-x { display: flex; gap: .625rem; overflow-x: auto; scrollbar-width: none; }
  .no-scrollbar::-webkit-scrollbar { display: none; }
}

@layer utilities {
  .tnum { font-variant-numeric: tabular-nums; }
  .safe-b { padding-bottom: env(safe-area-inset-bottom, 0px); }
}

@media (max-width: 640px) {
  .phone-shell { padding: 0 !important; }
  .phone-screen { border-radius: 0 !important; }
}

@keyframes pulse-ring {
  0%   { transform: scale(.6); opacity: .55; }
  70%  { transform: scale(2.1); opacity: 0; }
  100% { transform: scale(2.1); opacity: 0; }
}
.animate-pulse-ring { animation: pulse-ring 2s cubic-bezier(.22,.61,.36,1) infinite; transform-origin: center; }

@keyframes slide-up {
  from { transform: translateY(14px); opacity: 0; }
  to   { transform: translateY(0); opacity: 1; }
}
.animate-slide-up { animation: slide-up .32s cubic-bezier(.22,.61,.36,1) both; }

@keyframes pop-in {
  0%   { transform: scale(.85); opacity: 0; }
  60%  { transform: scale(1.03); }
  100% { transform: scale(1); opacity: 1; }
}
.animate-pop-in { animation: pop-in .34s cubic-bezier(.22,.61,.36,1) both; }

@keyframes dash { to { stroke-dashoffset: -40; } }
.animate-dash { animation: dash 1.1s linear infinite; }

@keyframes toast-in {
  from { transform: translate(-50%, 24px); opacity: 0; }
  to   { transform: translate(-50%, 0); opacity: 1; }
}
.animate-toast-in { animation: toast-in .28s cubic-bezier(.22,.61,.36,1) both; }

@keyframes shimmer { 100% { transform: translateX(100%); } }
.shimmer { position: relative; overflow: hidden; }
.shimmer::after {
  content: ""; position: absolute; inset: 0; transform: translateX(-100%);
  background: linear-gradient(90deg, rgba(255,255,255,0) 0%, rgba(255,255,255,.55) 50%, rgba(255,255,255,0) 100%);
  animation: shimmer 1.4s infinite;
}
```

> The full theme file (with every keyframe) is in `src/index.css` of this project — copy it wholesale if you prefer.

**`src/main.tsx`** — *replace the whole file* (mounts React, loads the theme):

```tsx
import { StrictMode } from 'react'
import { createRoot } from 'react-dom/client'
import './index.css'
import App from './App.tsx'

createRoot(document.getElementById('root')!).render(
  <StrictMode>
    <App />
  </StrictMode>,
)
```

**`src/vite-env.d.ts`** — *replace* (adds the Supabase env variables to TypeScript):

```ts
/// <reference types="vite/client" />

interface ImportMetaEnv {
  readonly VITE_SUPABASE_URL?: string
  readonly VITE_SUPABASE_ANON_KEY?: string
  readonly VITE_DEMO_MODE?: string
}

interface ImportMeta {
  readonly env: ImportMetaEnv
}
```

---

### STEP 2 — The data layer (`src/lib/`)

Create these files in order. They are pure TypeScript — no UI.

| # | File | Paste | What it does |
|---|------|-------|--------------|
| 1 | `src/lib/types.ts` | from this project | Every type: `Place`, `VehicleDef`, `ItemDef`, `JobRequest`, `Quote`, `TripStage`, `BidRequest` |
| 2 | `src/lib/db.types.ts` | from this project | The Supabase **row** types (snake_case) |
| 3 | `src/lib/data.ts` | from this project | All content: 12 Durban places, 5 vehicles, 12 item types, 6 extras, mock drivers, earnings history |
| 4 | `src/lib/geo.ts` | from this project | **The pricing engine** — distance + load units + vehicle rate + demand surge → `estimate()` |
| 5 | `src/lib/flow.ts` | from this project | The trip stage machine (`accepted → enroute → arrived → loading → onway → arrivedDest → complete`) |
| 6 | `src/lib/supabase.ts` | below | Creates the Supabase client + the demo/live switch |

**`src/lib/supabase.ts`** — *paste this whole file*:

```ts
import { createClient } from '@supabase/supabase-js'

const url = (import.meta.env.VITE_SUPABASE_URL ?? '').trim()
const anonKey = (import.meta.env.VITE_SUPABASE_ANON_KEY ?? '').trim()

/** True when real Supabase credentials are present in .env.local */
export const isSupabaseConfigured = url.length > 0 && anonKey.length > 0

/** Set VITE_DEMO_MODE=true to run fully offline with fake data. */
export const isDemoMode = import.meta.env.VITE_DEMO_MODE === 'true' || !isSupabaseConfigured

export const supabase = createClient(
  url || 'https://demo.supabase.co',
  anonKey || 'demo-anon-key',
  {
    auth: {
      persistSession: true,
      autoRefreshToken: true,
      detectSessionInUrl: true,
      flowType: 'implicit',
    },
  },
)
```

---

### STEP 3 — The backend (`src/lib/db.ts` + `src/lib/backend.ts`)

| # | File | Paste | What it does |
|---|------|-------|--------------|
| 7 | `src/lib/db.ts` | from this project | Typed Supabase queries: `createJob`, `listQuotes`, `sendQuote`, `acceptQuote`, `setJobStage`, `rateJob`, `listOpenJobs`, `listMessages`, `sendMessage`, `uploadJobPhoto` |
| 8 | `src/lib/backend.ts` | from this project | **One interface, two implementations** — a fake demo backend and the real Supabase backend, plus the realtime subscriptions (`subscribeQuotes`, `subscribeJob`, `subscribeOpenJobs`, `subscribeMessages`) |

---

### STEP 4 — Shared state & auth

| # | File | Paste | What it does |
|---|------|-------|--------------|
| 9 | `src/store.tsx` | from this project | The app's brain. Holds the request, quotes, trip stage, driver profile — **and** all the live actions: `submitRequest()`, `acceptQuote()`, `sendBid()`, `advanceStage()`, `rateDriver()`, `refreshOpenJobs()` |
| 10 | `src/hooks/useAuth.tsx` | from this project | Supabase session: sign up, sign in, sign out, keeps your profile in sync, `setOnline()` |

---

### STEP 5 — Reusable UI (`src/components/`)

| # | File | Paste | What it does |
|---|------|-------|--------------|
| 11 | `src/components/UI.tsx` | from this project | Buttons, chips, sheets (bottom modals), stars, avatars, badges, steppers, segmented controls, and the hand-drawn **vehicle glyphs** |
| 12 | `src/components/MapCanvas.tsx` | from this project | The **entire map**: hand-built vector city (streets, blocks, river, ocean, suburb labels), the blue route, the animated truck, pickup/drop-off markers |
| 13 | `src/components/BottomNav.tsx` | from this project | The tab bar at the bottom |
| 14 | `src/components/PlacePicker.tsx` | from this project | Search + pick a suburb/address |

---

### STEP 6 — Screens (`src/screens/`)

Build the customer side first, then the driver side.

| # | File | Paste | Screen |
|---|------|-------|--------|
| 15 | `src/screens/CustomerApp.tsx` | from this project | Router for the customer side |
| 16 | `src/screens/CustomerHome.tsx` | from this project | Home + **Activity** + **Messages** + **Account** tabs |
| 17 | `src/screens/CustomerRequest.tsx` | from this project | Book a mover (items, vehicle, extras, budget slider) |
| 18 | `src/screens/CustomerOffers.tsx` | from this project | Compare & choose (quotes arrive live) + mover profile sheet |
| 19 | `src/screens/CustomerTracking.tsx` | from this project | The live trip (map, progress bar, timeline, SOS) |
| 20 | `src/screens/CustomerComplete.tsx` | from this project | Rating, tip, receipt |
| 21 | `src/screens/DriverApp.tsx` | from this project | Router for the driver side + live open-job sync |
| 22 | `src/screens/DriverHome.tsx` | from this project | Requests feed, online toggle, earnings chart + Earnings/Profile tabs |
| 23 | `src/screens/DriverBid.tsx` | from this project | Send your price (market hint, quick chips, helper toggle) |
| 24 | `src/screens/DriverWaiting.tsx` | from this project | Waiting for the customer |
| 25 | `src/screens/DriverJob.tsx` | from this project | The job: navigate → arrived → **condition photos** → drive → unload → payout |
| 26 | `src/screens/AuthScreen.tsx` | from this project | Sign up / sign in (only shown in live mode) |

**`src/App.tsx`** — *replace the whole file*. This is the shell: the phone frame, the Customer/Driver switch and the auth gate.

```tsx
import { useEffect, useState } from 'react'
import { BatteryMedium, Signal, Wifi } from 'lucide-react'
import { StoreProvider, useStore } from './store'
import { AuthProvider, useAuth } from './hooks/useAuth'
import { CustomerApp } from './screens/CustomerApp'
import { DriverApp } from './screens/DriverApp'
import { AuthScreen } from './screens/AuthScreen'
import { Toast } from './components/UI'
import { isLive } from './lib/backend'

function StatusBar() {
  const [time, setTime] = useState(() =>
    new Date().toLocaleTimeString('en-ZA', { hour: '2-digit', minute: '2-digit', hour12: false }),
  )
  useEffect(() => {
    const t = setInterval(
      () =>
        setTime(
          new Date().toLocaleTimeString('en-ZA', {
            hour: '2-digit', minute: '2-digit', hour12: false,
          }),
        ),
      20000,
    )
    return () => clearInterval(t)
  }, [])
  return (
    <div className="flex h-9 shrink-0 items-center justify-between px-6 text-[12.5px] font-semibold text-ink">
      <span className="tnum">{time}</span>
      <span className="flex items-center gap-1.5 opacity-90">
        <Signal size={13} strokeWidth={2.6} />
        <Wifi size={13} strokeWidth={2.6} />
        <BatteryMedium size={15} strokeWidth={2.2} />
      </span>
    </div>
  )
}
```

> The rest of `App.tsx` (the RoleToggle + phone frame) is in this project — copy it wholesale.

---

### STEP 7 — Supabase files

**`supabase/schema.sql`** — create the folder `supabase/` and paste the file from this project.
It contains: tables, indexes, the auto-profile trigger, `accept_quote()`, `set_job_stage()`, `rate_job()`, RLS policies, realtime publication, storage bucket and seeded drivers.

---

### STEP 8 — Deploy files

| File | Paste | Why |
|------|-------|-----|
| `.env.example` | from this project | Template for your keys |
| `.gitignore` | from this project | **Blocks `.env.local` from being committed** — critical |
| `vercel.json` | from this project | SPA rewrites + long-lived asset caching |
| `.github/workflows/ci.yml` | from this project | Builds on every push (free GitHub Actions) |

---

## PART 2 — Supabase (the database)

1. https://supabase.com → **New project** → name `movo` → region **Johannesburg (af-1)** → save the DB password.
2. **SQL Editor → New query** → open `supabase/schema.sql` → **copy everything** → paste → **Run**.
3. **Authentication → Providers → Email** → enable.
4. **Project Settings → API** → copy **Project URL** + **anon key**.

## PART 3 — Environment file

Create **`.env.local`** in the project root (same level as `package.json`):

```env
VITE_SUPABASE_URL=https://YOUR-PROJECT-REF.supabase.co
VITE_SUPABASE_ANON_KEY=eyJhbGciOi...your-anon-key...
```

Restart `npm run dev`. The app now shows the **sign-up screen** and talks to your database.

## PART 4 — GitHub

```bash
cd movo
git init
git add .
git commit -m "MOVO v1"
git branch -M main
git remote add origin https://github.com/YOUR_USERNAME/movo.git
git push -u origin main
```

## PART 5 — Vercel

1. https://vercel.com → **Add New → Project → Import** `movo`.
2. Framework **Vite** · Build `npm run build` · Output `dist` → **Deploy**.
3. **Settings → Environment Variables** → add `VITE_SUPABASE_URL` and `VITE_SUPABASE_ANON_KEY` → **Deploy** again.
4. Supabase → **Authentication → URL Configuration → Site URL** = your Vercel URL (+ add it to Redirect URLs).

---

## Where each file lives — quick map

```
movo/
├─ .env.local              ← YOUR KEYS (never commit)
├─ .env.example            ← template
├─ .gitignore              ← keeps .env.local out of git
├─ vercel.json             ← Vercel SPA config
├─ index.html
├─ package.json
├─ vite.config.ts
├─ tsconfig*.json
├─ supabase/
│  └─ schema.sql           ← paste into Supabase SQL Editor
├─ .github/workflows/ci.yml
└─ src/
   ├─ main.tsx             ← entry
   ├─ index.css            ← blue & white theme + animations
   ├─ App.tsx              ← phone frame + role switch + auth gate
   ├─ vite-env.d.ts
   ├─ store.tsx            ← app state + live actions
   ├─ hooks/useAuth.tsx
   ├─ lib/                 ← types, data, geo, flow, supabase, db, backend
   ├─ components/          ← UI, MapCanvas, BottomNav, PlacePicker
   └─ screens/             ← Customer* and Driver* screens
```

## Debugging cheat-sheet

| Problem | Fix |
|---|---|
| `npm run dev` says "command not found" | you skipped `npm install` |
| Blank white page | open the browser console — usually a typo in a pasted file; `npm run build` shows the exact file + line |
| Tailwind classes do nothing | `@import "tailwindcss";` missing in `index.css`, or the `@tailwindcss/vite` plugin missing from `vite.config.ts` |
| "Sign in to request a mover" | no `.env.local` → you're in demo mode (that is fine) |
| Sign-up fails | email provider not enabled in Supabase → Authentication → Providers |
| Driver never sees the job | realtime not enabled → re-run `supabase/schema.sql` |
| Vercel blank page | env vars not added → add them and **Redeploy** |

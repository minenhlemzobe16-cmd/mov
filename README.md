# MOVO — Move anything. Like Uber.

A working prototype of **MOVO**: an Uber-style marketplace for moving furniture, hardware,
rubble and big packages. Customers post a job, set their own budget, nearby drivers send their
own price, and the customer compares and picks the one they want. From then on it behaves
exactly like an Uber trip: live tracking, ETA, arrival, rating and receipt.

Theme: **blue & white**, Uber-inspired (big pill CTAs, sheet-based flows, live progress bar,
dark map with a blue route).

---

## Two run modes

| Mode | When | Backend |
|---|---|---|
| **Demo** | no `.env.local` | fake drivers/quotes, everything in-browser, works offline |
| **Live** | `.env.local` has your Supabase keys | real accounts, real DB, **Supabase Realtime** pushes bids and trip updates between two browsers |

👉 **Go-live instructions: [`DEPLOY.md`](./DEPLOY.md)** (VS Code → GitHub → Supabase → Vercel)

---

## Run it

```bash
npm install
npm run dev      # http://localhost:5173  (demo mode)
```

Live mode:

```bash
cp .env.example .env.local     # paste your Supabase URL + anon key
npm run dev
```

Production build:

```bash
npm run build && npm run preview
```


---

## The two sides (they talk to each other)

Use the **Customer / Driver** switch at the top (desktop: left panel, mobile: top bar).

**Customer flow**
1. **Home** — set pickup & drop-off (Durban suburbs), see a live price estimate.
2. **Book a mover** — pick items (sofa, fridge, rubble load, boxes…), quantity steppers,
   vehicle size (bakkie → 14m truck), extras (straps, blankets, extra helper, hoist, stairs),
   timing, payment method, notes + photos, and a **budget slider** with a suggested market range.
3. **Compare & choose** — quotes arrive one by one (like real driver pings). Sort by
   recommended / cheapest / fastest. See each mover's rating, badge, vehicle, ETA, price and
   whether they are over your budget. Tap **Profile** for on-time %, damage-free %, reviews,
   verification and insurance.
4. **Live trip** — animated map with the truck moving along the route, Uber-style progress bar,
   step timeline (Confirmed → On the way → Arrived → Loading → On the way → Arrived), live ETA,
   call / message / share trip / SOS.
5. **Receipt** — breakdown, tip the driver, rate 1–5 stars.

**Driver flow**
1. **Requests** — go online, see the earnings card, and a live **NEW REQUEST** card with a
   30-second countdown (this is the customer's actual request).
2. **Send your price** — market-rate hint, one-tap price chips, bring-a-helper toggle, note to
   the customer.
3. **Waiting** — your bid is with the customer (there is a demo button to simulate their answer).
4. **The job** — start navigation → arrived → **condition check photos** (load protection) →
   driving → unload → payout screen with the 12% MOVO fee breakdown.

**The magic bit:** create a job as the customer, flip to *Driver*, send a price, flip back to
*Customer* — your bid appears in their quote list as "Your bid". If they pick you, your driver
screen jumps straight into the live job.

---

## Features beyond the brief

| Feature | Where |
|---|---|
| Demand-based pricing (surge) + market range | Request screen |
| Load-unit pricing model (items → tonnage) | `src/lib/geo.ts` |
| Vehicle sizing & capacity matching | Request screen |
| Condition-check photos (damage protection) | Driver job flow |
| Mover profiles: on-time %, damage-free %, reviews | Customer quote sheet |
| Driver verification + cargo insurance badges | Profile sheet, driver profile |
| Live demand countdown + radius widening | Offers / driver home |
| Eco (electric) vehicle option, zero-emission badge | Request screen |
| Tips, driver earnings chart, Friday payouts | Receipt / earnings tab |
| SOS + share-trip + insured-move messaging | Live trip |
| Custom animated vector map (no external tiles) | `src/components/MapCanvas.tsx` |

---

## Project layout

```
src/
  App.tsx                 shell: phone frame, role switcher, status bar
  store.tsx               shared app state + all live actions (submit/accept/bid/stage/rate)
  hooks/useAuth.tsx       Supabase session + profile (sign up, sign in, sign out)
  lib/
    supabase.ts           client + demo/live switch
    backend.ts            demo backend vs live backend (same interface) + realtime
    db.ts                 typed Supabase queries
    db.types.ts           row types
    types.ts              domain types
    data.ts               places, vehicles, items, extras, mock drivers
    geo.ts                distance + price estimation engine
    flow.ts               trip stage machine
  components/
    MapCanvas.tsx         hand-built vector city map + route + animated truck
    UI.tsx                buttons, chips, sheets, stars, avatars, vehicle glyphs
    BottomNav.tsx         tab bar
    PlacePicker.tsx       address picker sheet
  screens/
    AuthScreen.tsx        sign up / sign in (live mode only)
    CustomerApp.tsx  CustomerHome.tsx  CustomerRequest.tsx
    CustomerOffers.tsx  CustomerTracking.tsx  CustomerComplete.tsx
    DriverApp.tsx    DriverHome.tsx    DriverBid.tsx
    DriverWaiting.tsx  DriverJob.tsx

supabase/schema.sql       tables, RLS, realtime, storage bucket, seed drivers
vercel.json               SPA rewrites + asset caching
.github/workflows/ci.yml  type-check & build on every push
```

## Stack

React 19 · TypeScript · Vite · Tailwind CSS v4 · **Supabase** (Postgres + Auth + Realtime + Storage) ·
**Vercel** hosting · lucide-react icons.
No external assets — the map, icons and avatars are all generated in-app.

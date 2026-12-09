-- =============================================================
--  MOVO — Supabase schema  (free tier)
--  Run this in: Supabase Dashboard → SQL Editor → New query → Run
--  Safe to re-run: every statement is idempotent.
-- =============================================================

create extension if not exists "pgcrypto";

-- ---------------------------------------------------------------
-- 1. TYPES
-- ---------------------------------------------------------------
do $$ begin
  create type public.user_role as enum ('customer', 'driver');
exception when duplicate_object then null; end $$;

do $$ begin
  create type public.job_status as enum (
    'requested', 'quoted', 'booked', 'enroute', 'arrived',
    'loading', 'onway', 'arrived_dest', 'complete', 'cancelled'
  );
exception when duplicate_object then null; end $$;

do $$ begin
  create type public.quote_status as enum ('pending', 'accepted', 'declined', 'withdrawn');
exception when duplicate_object then null; end $$;

do $$ begin
  create type public.payment_method as enum ('cash', 'card', 'eft');
exception when duplicate_object then null; end $$;

-- ---------------------------------------------------------------
-- 2. TABLES
-- ---------------------------------------------------------------
create table if not exists public.profiles (
  id             uuid primary key references auth.users on delete cascade,
  role           public.user_role not null default 'customer',
  full_name      text,
  phone          text,
  avatar_url     text,
  rating         numeric(2,1) not null default 5.0,
  trips_count    integer not null default 0,
  vehicle        text,
  plate          text,
  verified       boolean not null default false,
  online         boolean not null default false,
  earnings_today numeric(10,2) not null default 0,
  created_at     timestamptz not null default now()
);

create table if not exists public.jobs (
  id             uuid primary key default gen_random_uuid(),
  customer_id    uuid not null references public.profiles(id) on delete cascade,
  driver_id      uuid references public.profiles(id) on delete set null,
  pickup         jsonb not null,
  dropoff        jsonb not null,
  items          jsonb not null default '[]'::jsonb,
  vehicle_id     text not null,
  extras         jsonb not null default '[]'::jsonb,
  scheduled_for  timestamptz,
  payment_method public.payment_method not null default 'cash',
  budget         numeric(10,2) not null default 0,
  notes          text,
  photos         text[] not null default '{}',
  status         public.job_status not null default 'requested',
  agreed_price   numeric(10,2),
  tip            numeric(10,2) not null default 0,
  distance_km    numeric(6,2),
  created_at     timestamptz not null default now()
);

create table if not exists public.quotes (
  id           uuid primary key default gen_random_uuid(),
  job_id       uuid not null references public.jobs(id) on delete cascade,
  driver_id    uuid not null references public.profiles(id) on delete cascade,
  price        numeric(10,2) not null check (price > 0),
  eta_minutes  integer not null default 5,
  note         text,
  helpers      integer not null default 0,
  status       public.quote_status not null default 'pending',
  created_at   timestamptz not null default now(),
  unique (job_id, driver_id)
);

create table if not exists public.job_events (
  id         bigserial primary key,
  job_id     uuid not null references public.jobs(id) on delete cascade,
  actor_id   uuid references public.profiles(id) on delete set null,
  stage      text not null,
  note       text,
  created_at timestamptz not null default now()
);

create table if not exists public.messages (
  id         uuid primary key default gen_random_uuid(),
  job_id     uuid not null references public.jobs(id) on delete cascade,
  sender_id  uuid not null references public.profiles(id) on delete cascade,
  body       text not null check (length(body) between 1 and 2000),
  created_at timestamptz not null default now()
);

create table if not exists public.reviews (
  id           uuid primary key default gen_random_uuid(),
  job_id       uuid not null references public.jobs(id) on delete cascade,
  reviewer_id  uuid not null references public.profiles(id) on delete cascade,
  reviewee_id  uuid not null references public.profiles(id) on delete cascade,
  rating       integer not null check (rating between 1 and 5),
  comment      text,
  created_at   timestamptz not null default now(),
  unique (job_id, reviewer_id)
);

create index if not exists jobs_customer_idx on public.jobs (customer_id, created_at desc);
create index if not exists jobs_driver_idx   on public.jobs (driver_id, created_at desc);
create index if not exists jobs_status_idx   on public.jobs (status, created_at desc);
create index if not exists quotes_job_idx    on public.quotes (job_id, price);
create index if not exists events_job_idx    on public.job_events (job_id, created_at);
create index if not exists messages_job_idx  on public.messages (job_id, created_at);

-- ---------------------------------------------------------------
-- 3. AUTO PROFILE ON SIGN-UP
-- ---------------------------------------------------------------
create or replace function public.handle_new_user()
returns trigger
language plpgsql security definer set search_path = public
as $$
begin
  insert into public.profiles (id, full_name, role, vehicle, plate)
  values (
    new.id,
    coalesce(new.raw_user_meta_data->>'full_name', split_part(new.email, '@', 1)),
    coalesce((new.raw_user_meta_data->>'role')::public.user_role, 'customer'),
    new.raw_user_meta_data->>'vehicle',
    new.raw_user_meta_data->>'plate'
  )
  on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- ---------------------------------------------------------------
-- 4. FUNCTIONS (atomic quote acceptance + trip completion)
-- ---------------------------------------------------------------
create or replace function public.accept_quote(p_quote uuid)
returns public.jobs
language plpgsql security definer set search_path = public
as $$
declare
  q public.quotes;
  j public.jobs;
begin
  select * into q from public.quotes where id = p_quote for update;
  if q is null then raise exception 'quote not found'; end if;

  select * into j from public.jobs where id = q.job_id for update;
  if auth.uid() is distinct from j.customer_id then
    raise exception 'only the customer can accept a quote';
  end if;

  -- first accepted quote wins, everyone else is declined
  update public.quotes set status = 'declined'
    where job_id = j.id and id <> p_quote and status = 'pending';

  update public.quotes set status = 'accepted' where id = p_quote;
  update public.jobs
    set driver_id = q.driver_id, agreed_price = q.price, status = 'booked'
    where id = j.id;

  insert into public.job_events (job_id, actor_id, stage, note)
  values (j.id, auth.uid(), 'accepted', 'Customer booked ' || q.price::text);

  return j;
end;
$$;

create or replace function public.set_job_stage(p_job uuid, p_stage text)
returns public.jobs
language plpgsql security definer set search_path = public
as $$
declare
  j public.jobs;
  allowed text[] := array['enroute','arrived','loading','onway','arrived_dest','complete','cancelled'];
begin
  select * into j from public.jobs where id = p_job for update;
  if j is null then raise exception 'job not found'; end if;
  if auth.uid() is distinct from j.customer_id and auth.uid() is distinct from j.driver_id then
    raise exception 'not your job';
  end if;
  if not (p_stage = any(allowed)) then raise exception 'bad stage'; end if;

  update public.jobs set status = p_stage::public.job_status where id = j.id;
  insert into public.job_events (job_id, actor_id, stage, note)
  values (j.id, auth.uid(), p_stage, null);

  return j;
end;
$$;

create or replace function public.rate_job(
  p_job uuid, p_reviewee uuid, p_rating integer, p_comment text
)
returns public.reviews
language plpgsql security definer set search_path = public
as $$
declare
  j public.jobs;
  r public.reviews;
begin
  select * into j from public.jobs where id = p_job;
  if j is null then raise exception 'job not found'; end if;
  if auth.uid() is distinct from j.customer_id and auth.uid() is distinct from j.driver_id then
    raise exception 'not your job';
  end if;

  insert into public.reviews (job_id, reviewer_id, reviewee_id, rating, comment)
  values (p_job, auth.uid(), p_reviewee, p_rating, p_comment)
  on conflict (job_id, reviewer_id) do update
    set rating = excluded.rating, comment = excluded.comment
  returning * into r;

  update public.profiles
    set rating = (select round(avg(rating)::numeric, 1) from public.reviews where reviewee_id = p_reviewee)
    where id = p_reviewee;

  return r;
end;
$$;

-- driver earnings + trip count when a job completes
create or replace function public.on_job_complete()
returns trigger
language plpgsql security definer set search_path = public
as $$
begin
  if new.status = 'complete' and old.status is distinct from 'complete' then
    update public.profiles
      set trips_count = trips_count + 1,
          earnings_today = earnings_today + coalesce(new.agreed_price, 0) * 0.88
      where id = new.driver_id;
  end if;
  return new;
end;
$$;

drop trigger if exists job_complete_trg on public.jobs;
create trigger job_complete_trg
  after update on public.jobs
  for each row execute function public.on_job_complete();

-- ---------------------------------------------------------------
-- 5. ROW LEVEL SECURITY
-- ---------------------------------------------------------------
alter table public.profiles  enable row level security;
alter table public.jobs      enable row level security;
alter table public.quotes    enable row level security;
alter table public.job_events enable row level security;
alter table public.messages  enable row level security;
alter table public.reviews   enable row level security;

-- profiles: everyone can read, you can update your own
drop policy if exists "profiles are public" on public.profiles;
create policy "profiles are public" on public.profiles
  for select using (true);

drop policy if exists "update own profile" on public.profiles;
create policy "update own profile" on public.profiles
  for update using (auth.uid() = id) with check (auth.uid() = id);

-- jobs: customer sees own, driver sees own + open jobs
drop policy if exists "read my jobs" on public.jobs;
create policy "read my jobs" on public.jobs
  for select using (
    customer_id = auth.uid()
    or driver_id = auth.uid()
    or status in ('requested', 'quoted')
  );

drop policy if exists "customer creates jobs" on public.jobs;
create policy "customer creates jobs" on public.jobs
  for insert with check (customer_id = auth.uid());

drop policy if exists "drivers update jobs" on public.jobs;
create policy "drivers update jobs" on public.jobs
  for update using (driver_id = auth.uid() or customer_id = auth.uid());

-- quotes: customer reads quotes on their job, drivers manage their own
drop policy if exists "read quotes on my job" on public.quotes;
create policy "read quotes on my job" on public.quotes
  for select using (
    exists (select 1 from public.jobs j where j.id = job_id and j.customer_id = auth.uid())
    or driver_id = auth.uid()
  );

drop policy if exists "drivers send quotes" on public.quotes;
create policy "drivers send quotes" on public.quotes
  for insert with check (driver_id = auth.uid());

drop policy if exists "drivers update own quote" on public.quotes;
create policy "drivers update own quote" on public.quotes
  for update using (driver_id = auth.uid());

-- job events: both parties on the job
drop policy if exists "read events on my job" on public.job_events;
create policy "read events on my job" on public.job_events
  for select using (
    exists (select 1 from public.jobs j where j.id = job_id
            and (j.customer_id = auth.uid() or j.driver_id = auth.uid()))
  );

drop policy if exists "write events on my job" on public.job_events;
create policy "write events on my job" on public.job_events
  for insert with check (
    exists (select 1 from public.jobs j where j.id = job_id
            and (j.customer_id = auth.uid() or j.driver_id = auth.uid()))
  );

-- messages: both parties
drop policy if exists "read messages on my job" on public.messages;
create policy "read messages on my job" on public.messages
  for select using (
    exists (select 1 from public.jobs j where j.id = job_id
            and (j.customer_id = auth.uid() or j.driver_id = auth.uid()))
  );

drop policy if exists "send messages on my job" on public.messages;
create policy "send messages on my job" on public.messages
  for insert with check (
    sender_id = auth.uid()
    and exists (select 1 from public.jobs j where j.id = job_id
                and (j.customer_id = auth.uid() or j.driver_id = auth.uid()))
  );

-- reviews: public read, parties write
drop policy if exists "reviews are public" on public.reviews;
create policy "reviews are public" on public.reviews for select using (true);

drop policy if exists "write own review" on public.reviews;
create policy "write own review" on public.reviews
  for insert with check (reviewer_id = auth.uid());

-- ---------------------------------------------------------------
-- 6. REALTIME (live driver bids + live trip updates)
-- ---------------------------------------------------------------
do $$
declare t text;
begin
  foreach t in array array['quotes','jobs','job_events','messages'] loop
    begin
      execute format('alter publication supabase_realtime add table public.%I', t);
    exception when duplicate_object then null;
    end;
  end loop;
end $$;

-- ---------------------------------------------------------------
-- 7. STORAGE (job photos) — public bucket
-- ---------------------------------------------------------------
insert into storage.buckets (id, name, public)
values ('job-photos', 'job-photos', true)
on conflict (id) do nothing;

drop policy if exists "public read job photos" on storage.objects;
create policy "public read job photos" on storage.objects
  for select using (bucket_id = 'job-photos');

drop policy if exists "auth upload job photos" on storage.objects;
create policy "auth upload job photos" on storage.objects
  for insert with check (bucket_id = 'job-photos' and auth.uid() is not null);

-- ---------------------------------------------------------------
-- 8. SEED: a few verified drivers so the marketplace isn't empty
-- ---------------------------------------------------------------
insert into public.profiles (id, full_name, role, rating, trips_count, vehicle, plate, verified)
values
  ('11111111-1111-1111-1111-111111111111', 'Sipho N.',  'driver', 4.9, 1240, '8m truck',  'CA 482 921', true),
  ('22222222-2222-2222-2222-222222222222', 'Andile M.', 'driver', 4.9,  612, 'Panel van',  'CJ 117 443', true),
  ('33333333-3333-3333-3333-333333333333', 'Riaan V.', 'driver', 5.0,   87, 'Bakkie',    'CA 903 118', true),
  ('44444444-4444-4444-4444-444444444444', 'Zanele K.', 'driver', 4.8, 2030, '14m truck', 'CA 220 776', true),
  ('55555555-5555-5555-5555-555555555555', 'Ethan P.',  'driver', 4.9,  455, 'Eco van',   'CJ 660 204', true)
on conflict (id) do nothing;

-- =============================================================
--  DONE. Now: Authentication → Providers → Email (enable)
--  and Authentication → URL Configuration → set your Site URL.
-- =============================================================

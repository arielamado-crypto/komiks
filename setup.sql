-- =====================================================================
--  KOMIKS SHOP - database setup
--  Paste this whole file into Supabase -> SQL Editor -> Run.
--  Safe to run again later: it does not delete your data.
--  Developer: Sir Ariel L. Amado
-- =====================================================================

create extension if not exists pgcrypto with schema extensions;

-- ---------------------------------------------------------------------
--  TABLES
-- ---------------------------------------------------------------------
create table if not exists public.admins (
  email text primary key
);

create table if not exists public.settings (
  id            int primary key default 1 check (id = 1),
  site_title    text default 'My Komiks',
  tagline       text default 'Pay per episode via GCash',
  gcash_name    text default '',
  gcash_number  text default '',
  gcash_qr_path text,
  max_devices   int  default 3,
  updated_at    timestamptz default now()
);
insert into public.settings (id) values (1) on conflict (id) do nothing;

create table if not exists public.comics (
  id          uuid primary key default gen_random_uuid(),
  title       text not null,
  description text default '',
  cover_path  text,
  sort        int  default 0,
  created_at  timestamptz default now()
);

create table if not exists public.episodes (
  id               uuid primary key default gen_random_uuid(),
  comic_id         uuid references public.comics(id) on delete cascade,
  number           int  not null default 1,
  title            text not null default '',
  description      text default '',
  price            numeric(10,2) not null default 0,
  cover_path       text,
  page_count       int  not null default 0,
  preview_count    int  not null default 2,
  preview_uploaded int  not null default 0,
  version          int  not null default 1,
  published        boolean not null default false,
  created_at       timestamptz default now()
);

-- Secret key used to encrypt each episode's pages (admins only)
create table if not exists public.episode_keys (
  episode_id uuid primary key references public.episodes(id) on delete cascade,
  key_b64    text not null
);

-- Buyer payment requests. When approved, a code is assigned.
create table if not exists public.requests (
  id          uuid primary key default gen_random_uuid(),
  ticket      text unique not null,
  episode_id  uuid references public.episodes(id) on delete set null,
  buyer_name  text not null,
  contact     text default '',
  gcash_ref   text default '',
  amount      numeric(10,2) default 0,
  status      text not null default 'pending'
              check (status in ('pending','approved','rejected')),
  code        text unique,
  note        text default '',
  created_at  timestamptz default now(),
  decided_at  timestamptz
);
create index if not exists requests_status_idx on public.requests (status, created_at);

-- Which devices used which code (for the device limit)
create table if not exists public.redemptions (
  code       text not null,
  device_id  text not null,
  created_at timestamptz default now(),
  primary key (code, device_id)
);

-- ---------------------------------------------------------------------
--  HELPERS
-- ---------------------------------------------------------------------
create or replace function public.is_admin()
returns boolean language sql stable security definer
set search_path = public as $$
  select exists (
    select 1 from public.admins
    where lower(email) = lower(coalesce(auth.jwt() ->> 'email', ''))
  );
$$;

create or replace function public.gen_code()
returns text language plpgsql
set search_path = public, extensions as $$
declare
  chars text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  b     bytea := gen_random_bytes(8);
  res   text := '';
  i     int;
begin
  for i in 0..7 loop
    res := res || substr(chars, (get_byte(b, i) % 32) + 1, 1);
  end loop;
  return substr(res, 1, 4) || '-' || substr(res, 5, 4);
end $$;

-- ---------------------------------------------------------------------
--  ROW LEVEL SECURITY
-- ---------------------------------------------------------------------
alter table public.admins       enable row level security;
alter table public.settings     enable row level security;
alter table public.comics       enable row level security;
alter table public.episodes     enable row level security;
alter table public.episode_keys enable row level security;
alter table public.requests     enable row level security;
alter table public.redemptions  enable row level security;

drop policy if exists "admins self"      on public.admins;
create policy "admins self" on public.admins for select using (public.is_admin());

drop policy if exists "settings read"    on public.settings;
drop policy if exists "settings admin"   on public.settings;
create policy "settings read"  on public.settings for select using (true);
create policy "settings admin" on public.settings for update
  using (public.is_admin()) with check (public.is_admin());

drop policy if exists "comics read"      on public.comics;
drop policy if exists "comics admin"     on public.comics;
create policy "comics read"  on public.comics for select using (true);
create policy "comics admin" on public.comics for all
  using (public.is_admin()) with check (public.is_admin());

drop policy if exists "episodes read"    on public.episodes;
drop policy if exists "episodes admin"   on public.episodes;
create policy "episodes read"  on public.episodes for select
  using (published or public.is_admin());
create policy "episodes admin" on public.episodes for all
  using (public.is_admin()) with check (public.is_admin());

drop policy if exists "keys admin"       on public.episode_keys;
create policy "keys admin" on public.episode_keys for all
  using (public.is_admin()) with check (public.is_admin());

drop policy if exists "requests admin"   on public.requests;
create policy "requests admin" on public.requests for all
  using (public.is_admin()) with check (public.is_admin());

drop policy if exists "redemptions admin" on public.redemptions;
create policy "redemptions admin" on public.redemptions for all
  using (public.is_admin()) with check (public.is_admin());

-- ---------------------------------------------------------------------
--  BUYER FUNCTIONS (called from the public site)
-- ---------------------------------------------------------------------

-- Buyer submits name + GCash reference number. Returns a private ticket.
create or replace function public.submit_request(
  p_episode uuid, p_name text, p_contact text, p_ref text)
returns text language plpgsql security definer
set search_path = public, extensions as $$
declare
  v_price  numeric;
  v_ticket text;
begin
  select price into v_price from episodes where id = p_episode and published;
  if v_price is null then raise exception 'Episode not found.'; end if;
  if coalesce(trim(p_name), '') = '' then raise exception 'Please enter your name.'; end if;
  p_ref := regexp_replace(coalesce(p_ref, ''), '\s', '', 'g');
  if length(p_ref) < 6 then raise exception 'Please enter the GCash reference number.'; end if;
  if exists (select 1 from requests r where r.gcash_ref = p_ref and r.status <> 'rejected') then
    raise exception 'This reference number was already submitted.';
  end if;
  if (select count(*) from requests r
      where r.status = 'pending' and r.created_at > now() - interval '1 hour') > 300 then
    raise exception 'Too many requests right now. Please try again later.';
  end if;
  v_ticket := encode(gen_random_bytes(16), 'hex');
  insert into requests (ticket, episode_id, buyer_name, contact, gcash_ref, amount)
  values (v_ticket, p_episode, left(trim(p_name), 80),
          left(trim(coalesce(p_contact, '')), 120), left(p_ref, 40), v_price);
  return v_ticket;
end $$;

-- Buyer's page checks if the request was approved (code is only shown when approved)
create or replace function public.check_request(p_ticket text)
returns table (status text, code text, episode_id uuid, note text)
language sql security definer set search_path = public as $$
  select r.status,
         case when r.status = 'approved' then r.code end,
         r.episode_id,
         case when r.status = 'rejected' then r.note else '' end
  from requests r where r.ticket = p_ticket;
$$;

-- Buyer uses a code: returns the episode key if valid (with device limit)
create or replace function public.redeem_code(p_code text, p_device text)
returns table (episode_id uuid, key_b64 text)
language plpgsql security definer set search_path = public as $$
#variable_conflict use_column
declare
  v_req  requests%rowtype;
  v_max  int;
  v_used int;
begin
  p_code := upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g'));
  if length(p_code) < 6 then raise exception 'Please type the full code.'; end if;
  select * into v_req from requests r
   where replace(r.code, '-', '') = p_code and r.status = 'approved';
  if not found then raise exception 'Invalid code, or it is not approved yet.'; end if;
  if coalesce(length(p_device), 0) < 8 then raise exception 'Invalid device.'; end if;

  if not exists (select 1 from redemptions d where d.code = v_req.code and d.device_id = p_device) then
    select s.max_devices into v_max from settings s where s.id = 1;
    select count(*) into v_used from redemptions d where d.code = v_req.code;
    if v_used >= coalesce(v_max, 3) then
      raise exception 'This code was already used on the maximum number of devices. Please contact the admin.';
    end if;
    insert into redemptions (code, device_id) values (v_req.code, p_device);
  end if;

  return query
    select k.episode_id, k.key_b64 from episode_keys k where k.episode_id = v_req.episode_id;
end $$;

-- Free episodes (price 0) can be opened by anyone
create or replace function public.free_key(p_episode uuid)
returns text language sql security definer set search_path = public as $$
  select k.key_b64 from episode_keys k
  join episodes e on e.id = k.episode_id
  where e.id = p_episode and e.published and e.price <= 0;
$$;

-- ---------------------------------------------------------------------
--  ADMIN FUNCTIONS
-- ---------------------------------------------------------------------
create or replace function public.approve_request(p_id uuid)
returns text language plpgsql security definer
set search_path = public, extensions as $$
declare v_code text;
begin
  if not public.is_admin() then raise exception 'Not allowed.'; end if;
  select r.code into v_code from requests r where r.id = p_id;
  if not found then raise exception 'Request not found.'; end if;
  if v_code is null then
    loop
      v_code := public.gen_code();
      exit when not exists (select 1 from requests r where r.code = v_code);
    end loop;
  end if;
  update requests set status = 'approved', code = v_code, note = '', decided_at = now()
   where id = p_id;
  return v_code;
end $$;

-- ---------------------------------------------------------------------
--  STORAGE (pages are uploaded ENCRYPTED, so a public bucket is safe)
-- ---------------------------------------------------------------------
insert into storage.buckets (id, name, public)
values ('komiks', 'komiks', true)
on conflict (id) do update set public = true;

drop policy if exists "komiks admin select" on storage.objects;
drop policy if exists "komiks admin insert" on storage.objects;
drop policy if exists "komiks admin update" on storage.objects;
drop policy if exists "komiks admin delete" on storage.objects;
create policy "komiks admin select" on storage.objects for select to authenticated
  using (bucket_id = 'komiks' and public.is_admin());
create policy "komiks admin insert" on storage.objects for insert to authenticated
  with check (bucket_id = 'komiks' and public.is_admin());
create policy "komiks admin update" on storage.objects for update to authenticated
  using (bucket_id = 'komiks' and public.is_admin());
create policy "komiks admin delete" on storage.objects for delete to authenticated
  using (bucket_id = 'komiks' and public.is_admin());

-- ---------------------------------------------------------------------
--  GRANTS
-- ---------------------------------------------------------------------
grant usage on schema public to anon, authenticated;
grant select on public.settings, public.comics, public.episodes to anon;
grant select, insert, update, delete on all tables in schema public to authenticated;

revoke execute on function public.gen_code() from public, anon;
grant execute on function public.is_admin()                         to anon, authenticated;
grant execute on function public.submit_request(uuid,text,text,text) to anon, authenticated;
grant execute on function public.check_request(text)                to anon, authenticated;
grant execute on function public.redeem_code(text,text)             to anon, authenticated;
grant execute on function public.free_key(uuid)                     to anon, authenticated;
grant execute on function public.approve_request(uuid)              to authenticated;

-- =====================================================================
--  LAST STEP: make yourself the admin (change the email, then run this line)
-- =====================================================================
-- insert into public.admins (email) values ('your-email@gmail.com') on conflict do nothing;

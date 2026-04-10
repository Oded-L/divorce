-- BridgeHome MVP Schema
-- Run this in your Supabase project: SQL Editor → New query → paste → Run
--
-- PREREQUISITE: In Supabase Dashboard → Authentication → Providers → Email
--   Disable "Confirm email" (we use phone-as-email mock auth)
--
-- SAFE TO RE-RUN: uses "if not exists" throughout.
-- To reset completely first, run:
--   drop table if exists messages, handoffs, events, custody_days,
--     invites, memberships, families, profiles cascade;

-- ─────────────────────────────────────────────
-- 1. PROFILES  (extends Supabase auth.users)
-- ─────────────────────────────────────────────
create table if not exists profiles (
  id         uuid primary key references auth.users on delete cascade,
  name       text not null,
  phone      text unique not null,
  created_at timestamptz default now()
);

-- ─────────────────────────────────────────────
-- 2. FAMILIES
-- ─────────────────────────────────────────────
create table if not exists families (
  id         uuid primary key default gen_random_uuid(),
  created_at timestamptz default now()
);

-- ─────────────────────────────────────────────
-- 3. MEMBERSHIPS  (user ↔ family, max 2 per family)
-- ─────────────────────────────────────────────
create table if not exists memberships (
  id        uuid primary key default gen_random_uuid(),
  family_id uuid not null references families on delete cascade,
  user_id   uuid not null references profiles on delete cascade,
  role      text not null check (role in ('parent_a', 'parent_b')),
  joined_at timestamptz default now(),
  unique(family_id, user_id),
  unique(family_id, role)   -- enforces max 1 of each role per family
);

-- ─────────────────────────────────────────────
-- 4. INVITES
-- ─────────────────────────────────────────────
create table if not exists invites (
  id             uuid primary key default gen_random_uuid(),
  family_id      uuid not null references families on delete cascade,
  invited_by     uuid not null references profiles,
  invited_phone  text not null,
  token          text unique not null default gen_random_uuid()::text,
  status         text not null default 'pending'
                   check (status in ('pending', 'accepted', 'expired')),
  created_at     timestamptz default now()
);

-- ─────────────────────────────────────────────
-- 5. CUSTODY DAYS  (which parent has each calendar day)
-- ─────────────────────────────────────────────
create table if not exists custody_days (
  id           uuid primary key default gen_random_uuid(),
  family_id    uuid not null references families on delete cascade,
  date         date not null,
  custodian_id uuid not null references profiles,
  unique(family_id, date)
);

-- ─────────────────────────────────────────────
-- 6. EVENTS  (simple calendar events, no recurrence)
-- ─────────────────────────────────────────────
create table if not exists events (
  id          uuid primary key default gen_random_uuid(),
  family_id   uuid not null references families on delete cascade,
  created_by  uuid not null references profiles,
  title       text not null,
  event_date  date not null,
  event_time  time,
  created_at  timestamptz default now()
);

-- ─────────────────────────────────────────────
-- 7. HANDOFFS  (require confirmation from both parents)
-- ─────────────────────────────────────────────
create table if not exists handoffs (
  id              uuid primary key default gen_random_uuid(),
  family_id       uuid not null references families on delete cascade,
  scheduled_at    timestamptz not null,
  location        text,
  confirmed_by_a  boolean not null default false,
  confirmed_by_b  boolean not null default false,
  status          text not null default 'pending'
                    check (status in ('pending', 'confirmed', 'missed')),
  created_by      uuid not null references profiles,
  created_at      timestamptz default now()
);

-- ─────────────────────────────────────────────
-- 8. MESSAGES  (1:1 between parents, append-only for MVP)
-- ─────────────────────────────────────────────
create table if not exists messages (
  id         uuid primary key default gen_random_uuid(),
  family_id  uuid not null references families on delete cascade,
  sender_id  uuid not null references profiles,
  content    text not null,
  created_at timestamptz default now()
);

-- ─────────────────────────────────────────────
-- REALTIME  (enable for live updates)
-- ─────────────────────────────────────────────
do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and tablename = 'messages'
  ) then
    alter publication supabase_realtime add table messages;
  end if;
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and tablename = 'handoffs'
  ) then
    alter publication supabase_realtime add table handoffs;
  end if;
end $$;

-- ─────────────────────────────────────────────
-- ROW LEVEL SECURITY
-- Disabled for MVP / local validation.
-- Re-enable before going to production:
--   alter table profiles     enable row level security; (etc.)
-- ─────────────────────────────────────────────
alter table profiles     disable row level security;
alter table families     disable row level security;
alter table memberships  disable row level security;
alter table invites      disable row level security;
alter table custody_days disable row level security;
alter table events       disable row level security;
alter table handoffs     disable row level security;
alter table messages     disable row level security;

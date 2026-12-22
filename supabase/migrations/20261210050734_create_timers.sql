-- Timers
create table public.timers (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  name text not null check (length(btrim(name)) between 1 and 80),
  color text not null check (color ~ '^#[0-9A-Fa-f]{6}$'),
  created_at timestamptz not null default now(),
  unique (id, user_id)
);

-- Sessions: a row with no ended_at means the timer is running
create table public.sessions (
  id uuid primary key default gen_random_uuid(),
  timer_id uuid not null,
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  started_at timestamptz not null default now(),
  ended_at timestamptz,
  check (ended_at is null or ended_at >= started_at),
  foreign key (timer_id, user_id) references public.timers (id, user_id) on delete cascade
);

create index timers_user_id_idx on public.timers (user_id);
create index sessions_timer_started_idx on public.sessions (timer_id, started_at desc);
create index sessions_user_started_idx on public.sessions (user_id, started_at desc);

-- A timer can only have one running session
create unique index sessions_one_running_per_timer
  on public.sessions (timer_id) where ended_at is null;

-- Each user can only reach their own rows
alter table public.timers enable row level security;
alter table public.sessions enable row level security;

create policy "Users manage their own timers" on public.timers
  for all to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

create policy "Users manage their own sessions" on public.sessions
  for all to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

grant select, insert, update, delete on public.timers, public.sessions to authenticated;

-- Start and pause use the server's clock, so devices can't disagree
create function public.start_timer(p_timer_id uuid)
returns public.sessions
language sql
set search_path = ''
as $$
  insert into public.sessions (timer_id, user_id)
  select id, user_id from public.timers where id = p_timer_id
  on conflict (timer_id) where ended_at is null do nothing
  returning *;
$$;

create function public.pause_timer(p_timer_id uuid)
returns public.sessions
language sql
set search_path = ''
as $$
  update public.sessions
  set ended_at = now()
  where timer_id = p_timer_id and ended_at is null
  returning *;
$$;

revoke execute on function public.start_timer(uuid) from public, anon;
revoke execute on function public.pause_timer(uuid) from public, anon;
grant execute on function public.start_timer(uuid) to authenticated;
grant execute on function public.pause_timer(uuid) to authenticated;

-- Live sync between phone and desktop
alter publication supabase_realtime add table public.timers, public.sessions;
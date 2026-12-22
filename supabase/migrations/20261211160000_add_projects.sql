-- Projects: paid work, at an hourly rate. A project never expires, but task_minutes
-- can limit how long each of its tasks is meant to take.
create table public.projects (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  name text not null check (length(btrim(name)) between 1 and 80),
  color text not null check (color ~ '^#[0-9A-Fa-f]{6}$'),
  hourly_rate_cents integer not null check (hourly_rate_cents between 1 and 100000000),
  task_minutes integer check (task_minutes > 0),
  created_at timestamptz not null default now(),
  unique (id, user_id)
);

-- Each project has one timer, which is used for one task after another. Its ends_at is
-- when the task it's on expires. Ordinary timers have no project.
alter table public.timers
  add column project_id uuid unique,
  add foreign key (project_id, user_id) references public.projects (id, user_id) on delete cascade;

-- Tasks: pieces of work in a project. A running task has the project's timer, and
-- stays running while that's paused. A completed task has given the timer back,
-- and keeps the time, rate and amount instead.
create table public.tasks (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  project_id uuid not null,
  timer_id uuid unique,
  status text not null default 'running' check (status in ('running', 'completed')),
  note text not null default '' check (length(note) <= 200),
  minutes integer check (minutes >= 0),
  hourly_rate_cents integer,
  amount_cents bigint check (amount_cents >= 0),
  created_at timestamptz not null default now(),
  completed_at timestamptz,
  foreign key (project_id, user_id) references public.projects (id, user_id) on delete cascade,
  foreign key (timer_id, user_id) references public.timers (id, user_id) on delete cascade,
  constraint tasks_match_status check (
    case status
      when 'running' then
        timer_id is not null
        and num_nonnulls(minutes, hourly_rate_cents, amount_cents, completed_at) = 0
      else
        timer_id is null
        and num_nulls(minutes, hourly_rate_cents, amount_cents, completed_at) = 0
    end
  )
);

-- A project can only have one running task
create unique index tasks_one_running_per_project
  on public.tasks (project_id) where status = 'running';

create index projects_user_id_idx on public.projects (user_id);
create index tasks_project_id_idx on public.tasks (project_id);
create index tasks_user_completed_idx on public.tasks (user_id, completed_at desc);

-- Each user can only reach their own rows
alter table public.projects enable row level security;
alter table public.tasks enable row level security;

create policy "Users manage their own projects" on public.projects
  for all to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

create policy "Users manage their own tasks" on public.tasks
  for all to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

grant select, insert, update, delete on public.projects, public.tasks to authenticated;

-- Creating a project creates its timer
create function public.create_project_timer()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  insert into public.timers (user_id, project_id, name, color)
  values (new.user_id, new.id, new.name, new.color);
  return null;
end;
$$;

create trigger create_project_timer
  after insert on public.projects
  for each row execute function public.create_project_timer();

-- As before, but a project's timer only starts if a task has it. Otherwise a device
-- that's out of date could start it after the task was completed, and that time
-- would belong to nothing.
create or replace function public.start_timer(p_timer_id uuid)
returns public.sessions
language plpgsql
set search_path = ''
as $$
declare
  v_session public.sessions;
begin
  -- Waits if a task is being completed at this moment, so that the check below
  -- sees the result.
  perform 1 from public.timers where id = p_timer_id for share;

  insert into public.sessions (timer_id, user_id)
  select t.id, t.user_id from public.timers t
  where t.id = p_timer_id
    and (t.project_id is null or exists (select 1 from public.tasks where timer_id = t.id))
  on conflict (timer_id) where ended_at is null do nothing
  returning * into v_session;

  return v_session;
end;
$$;

-- Creates a task, gives it the project's timer and starts that. Fails if the project
-- already has a running task, even a paused one, and leaves that task alone.
--
-- This and the next two lock the timer first, so they take turns.
create function public.start_task(p_project_id uuid)
returns void
language plpgsql
set search_path = ''
as $$
declare
  v_timer public.timers;
begin
  select * into v_timer from public.timers where project_id = p_project_id for update;
  if not found then
    raise exception 'Project not found';
  end if;

  if exists (
    select 1 from public.tasks where project_id = p_project_id and status = 'running'
  ) then
    -- The app looks for this code
    raise exception 'This project already has a running task' using errcode = 'unique_violation';
  end if;

  insert into public.tasks (user_id, project_id, timer_id)
  values (v_timer.user_id, p_project_id, v_timer.id);

  -- Counts from now, whether or not the timer is paused. Null if there's no limit.
  update public.timers
  set ends_at = now() + (
    select make_interval(mins => task_minutes) from public.projects where id = p_project_id
  )
  where id = v_timer.id;

  perform public.start_timer(v_timer.id);
end;
$$;

-- Works out what a task earned, then resets the timer and takes it off the task
create function public.complete_task(p_task_id uuid, p_note text default '')
returns void
language plpgsql
set search_path = ''
as $$
declare
  v_timer_id uuid;
  v_status text;
  v_rate integer;
  v_minutes integer;
begin
  select t.id into v_timer_id
  from public.timers t join public.tasks k on k.project_id = t.project_id
  where k.id = p_task_id
  for update of t;

  select k.status, p.hourly_rate_cents into v_status, v_rate
  from public.tasks k join public.projects p on p.id = k.project_id
  where k.id = p_task_id;
  if not found then
    raise exception 'Task not found';
  end if;
  -- Completed already, by an earlier try or another device. The timer may even be
  -- on the next task by now, so leave it alone.
  if v_status = 'completed' then
    return;
  end if;

  update public.sessions set ended_at = greatest(now(), started_at)
  where timer_id = v_timer_id and ended_at is null;

  -- All sessions together, to the nearest minute. The amount comes from that.
  select round(coalesce(sum(extract(epoch from ended_at - started_at)), 0) / 60)
  into v_minutes
  from public.sessions where timer_id = v_timer_id;

  update public.tasks
  set status = 'completed',
      timer_id = null,
      note = btrim(coalesce(p_note, '')),
      minutes = v_minutes,
      hourly_rate_cents = v_rate,
      amount_cents = round(v_minutes::numeric * v_rate / 60),
      completed_at = now()
  where id = p_task_id;

  delete from public.sessions where timer_id = v_timer_id;
  update public.timers set ends_at = null where id = v_timer_id;
end;
$$;

-- Deletes a running task and resets the timer, without earning anything
create function public.discard_task(p_task_id uuid)
returns void
language plpgsql
set search_path = ''
as $$
declare
  v_timer_id uuid;
begin
  select t.id into v_timer_id
  from public.timers t join public.tasks k on k.project_id = t.project_id
  where k.id = p_task_id
  for update of t;

  delete from public.tasks where id = p_task_id and status = 'running';
  -- Not found means it was discarded or completed elsewhere. Then the timer may be
  -- on another task.
  if found then
    delete from public.sessions where timer_id = v_timer_id;
    update public.timers set ends_at = null where id = v_timer_id;
  end if;
end;
$$;

revoke execute on function public.create_project_timer() from public, anon;
revoke execute on function public.start_task(uuid) from public, anon;
revoke execute on function public.complete_task(uuid, text) from public, anon;
revoke execute on function public.discard_task(uuid) from public, anon;
grant execute on function public.start_task(uuid) to authenticated;
grant execute on function public.complete_task(uuid, text) to authenticated;
grant execute on function public.discard_task(uuid) to authenticated;

-- Live sync between phone and desktop
alter publication supabase_realtime add table public.projects, public.tasks;

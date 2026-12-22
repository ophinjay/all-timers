-- When a timer expires, if it does. It can keep running after that, and the app
-- works out the time before and after from its sessions.
alter table public.timers add column ends_at timestamptz;

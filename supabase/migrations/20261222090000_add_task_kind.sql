-- Tells work that was tracked elsewhere before the project was added here
-- (EARLIER) from work done with this app (REGULAR). Every existing task is
-- REGULAR, which is also the default for new ones.
alter table public.tasks
  add column kind text not null default 'REGULAR'
  check (kind in ('REGULAR', 'EARLIER'));

update public.tasks set kind = 'REGULAR';

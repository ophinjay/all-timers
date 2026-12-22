-- The app only ever acts as a signed-in user. Row level security already hides
-- every row from the anonymous role (what the publishable key is without a
-- session), but it still held table privileges, so that was the only thing
-- standing in the way. Take the privileges away too, so a table added later
-- without row level security isn't open by mistake.
--
-- Signed-in users (`authenticated`) keep the grants they were given earlier.

revoke all on all tables in schema public from anon;
revoke all on all sequences in schema public from anon;
revoke all on all functions in schema public from anon;

-- Tables, sequences and functions created from now on, by the role that runs
-- these migrations, aren't given to anon either.
alter default privileges in schema public revoke all on tables from anon;
alter default privileges in schema public revoke all on sequences from anon;
alter default privileges in schema public revoke all on functions from anon;

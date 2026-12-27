-- Only approved admins can delete ended award elections.
-- Existing foreign keys cascade the election's voters and ballots;
-- Hall of Fame awards are preserved (ON DELETE SET NULL).
grant delete on table public.connect_v9_elections to authenticated;
create policy v156_elections_delete_ended_admin
on public.connect_v9_elections
for delete to authenticated
using ((select public.connect_v2_is_admin()) and (closed or closes_at <= now()));

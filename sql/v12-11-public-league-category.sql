-- Public team directory: expose only the new non-sensitive league category, under the existing active-team RLS policy.
grant select (league_category) on public.connect_teams to anon;

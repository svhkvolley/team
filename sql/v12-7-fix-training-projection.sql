CREATE OR REPLACE FUNCTION connect_public_projection.refresh_team_slots()
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
begin
  perform pg_catalog.pg_advisory_xact_lock(148,1);
  -- Only remove obsolete projection rows; keep safeupdate enabled and preserve unchanged slots.
  with trainings as (
    select t.id,t.series_id,t.hall_id,t.allowed_teams,t.access_mode,
        t.starts_at at time zone 'Europe/Berlin' as local_start,
        t.ends_at at time zone 'Europe/Berlin' as local_end
    from public.connect_trainings t
    where t.series_id is not null and not t.cancelled
      and t.ends_at >= now()-interval '90 days'
  ), eligible as (
    select distinct g.id as team_id,t.id as training_id,t.series_id,h.name hall,
      extract(isodow from t.local_start)::smallint weekday,
      to_char(t.local_start,'HH24:MI') starts,to_char(t.local_end,'HH24:MI') ends,t.local_start::date as local_day
    from trainings t
    join public.connect_halls h on h.id=t.hall_id and h.active
    join public.connect_teams g on g.archived_at is null and g.kind in ('freizeit','liga')
    left join public.connect_team_text_v7 tx on tx.team_id=g.id
    where exists (
      select 1 from public.connect_fields f where f.training_id=t.id and (
        (f.access_mode='groups' and g.id=any(f.allowed_teams))
        or (f.access_mode='inherit' and t.access_mode='groups' and g.id=any(t.allowed_teams))
        or ((f.access_mode='all' or (f.access_mode='inherit' and t.access_mode='all')) and t.series_id=any(tx.public_open_series))
      )
    ) or (
      not exists(select 1 from public.connect_fields f where f.training_id=t.id)
      and ((t.access_mode='groups' and g.id=any(t.allowed_teams)) or (t.access_mode='all' and t.series_id=any(tx.public_open_series)))
    )
  ), desired as materialized (
    select distinct team_id,weekday,hall,starts,ends,min(local_day) as valid_from,max(local_day) as valid_until
    from eligible group by team_id,series_id,weekday,hall,starts,ends
    having max(local_day)>=(now() at time zone 'Europe/Berlin')::date
  ), removed as (
    delete from public.connect_v148_team_slots as old_slot
    where not exists (
      select 1 from desired as d
      where (d.team_id,d.weekday,d.hall,d.starts,d.ends,d.valid_from,d.valid_until)
          = (old_slot.team_id,old_slot.weekday,old_slot.hall,old_slot.starts,old_slot.ends,old_slot.valid_from,old_slot.valid_until)
    )
    returning team_id
  )
  insert into public.connect_v148_team_slots(team_id,weekday,hall,starts,ends,valid_from,valid_until)
  select team_id,weekday,hall,starts,ends,valid_from,valid_until from desired
  on conflict do nothing;
end $function$
;

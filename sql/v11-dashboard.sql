begin;
create table if not exists public.connect_v11_config (
  id text primary key check(id='main'), settings jsonb not null default '{}'::jsonb
);
insert into public.connect_v11_config(id) values ('main') on conflict do nothing;
create table if not exists public.connect_v11_pins (
  kind text not null check(kind in ('match','award','role','contact','training','poll')),
  ref_id text not null check(length(ref_id) between 1 and 200),
  audience text not null default 'all' check(audience in ('all','teams','selected')),
  team_ids text[] not null default '{}', user_ids uuid[] not null default '{}',
  expires_at timestamptz, enabled boolean not null default true,
  sort_order integer not null default 0, updated_at timestamptz not null default now(),
  primary key(kind,ref_id),
  check (audience='all' or (audience='teams' and cardinality(team_ids)>0) or (audience='selected' and cardinality(user_ids)>0))
);
create table if not exists public.connect_v11_changes (
  kind text not null check (kind in ('role','contact','training','league_change')),
  ref_id text not null, changed_at timestamptz not null default now(),
  primary key(kind,ref_id)
);
alter table public.connect_v11_config enable row level security;
alter table public.connect_v11_pins enable row level security;
alter table public.connect_v11_changes enable row level security;
revoke all on public.connect_v11_config,public.connect_v11_pins,public.connect_v11_changes from anon,authenticated;
grant select,insert,update,delete on public.connect_v11_config,public.connect_v11_pins to authenticated;
grant select,insert,update on public.connect_v11_changes to authenticated;
create policy v11_config_admin on public.connect_v11_config for all to authenticated using (public.connect_v2_is_admin()) with check (public.connect_v2_is_admin());
create policy v11_config_member on public.connect_v11_config for select to authenticated using (public.connect_v2_is_approved());
create policy v11_pins_admin on public.connect_v11_pins for all to authenticated using (public.connect_v2_is_admin()) with check (public.connect_v2_is_admin());
create policy v11_pins_member on public.connect_v11_pins for select to authenticated using (
 public.connect_v2_is_approved() and enabled and (expires_at is null or expires_at>now()) and
 (audience='all' or (audience='selected' and auth.uid()=any(user_ids)) or
 (audience='teams' and exists(select 1 from public.connect_team_members tm join public.connect_profiles p on p.id=tm.profile_id where p.user_id=auth.uid() and tm.team_id=any(team_ids))))
);
create policy v11_changes_admin on public.connect_v11_changes for all to authenticated using (public.connect_v2_is_admin()) with check (public.connect_v2_is_admin());
create policy v11_changes_member on public.connect_v11_changes for select to authenticated using (public.connect_v2_is_approved() and changed_at>now()-interval '30 days');
create or replace function public.connect_v11_log_change() returns trigger
language plpgsql security invoker set search_path='' as $$
declare k text; rid text;
begin
 if tg_table_name='connect_role_assignments' then k:='role'; rid:=case when tg_op='DELETE' then old.role_id else new.role_id end;
 elsif tg_table_name='connect_team_contacts' then k:='contact'; rid:=case when tg_op='DELETE' then old.team_id else new.team_id end;
 elsif tg_table_name='connect_trainings' then
   if tg_op<>'UPDATE' or (old.title,old.hall_id,old.starts_at,old.ends_at,old.cancelled,old.cancel_reason,old.access_mode,old.allowed_teams) is not distinct from (new.title,new.hall_id,new.starts_at,new.ends_at,new.cancelled,new.cancel_reason,new.access_mode,new.allowed_teams) then return new; end if;
   k:='training';rid:=new.id::text;
 elsif tg_table_name='connect_league_v7' then
   if tg_op<>'UPDATE' or (old.starts_at,old.location) is not distinct from (new.starts_at,new.location) then return new; end if;
   k:='league_change';rid:=new.id::text;
 else return null;
 end if;
 if tg_op='UPDATE' and tg_table_name in ('connect_role_assignments','connect_team_contacts') and old is not distinct from new then return new; end if;
 insert into public.connect_v11_changes(kind,ref_id) values(k,rid) on conflict(kind,ref_id) do update set changed_at=now();
 if tg_op='DELETE' then return old; end if; return new;
end $$;
revoke all on function public.connect_v11_log_change() from public,anon,authenticated;
create trigger v11_role_change after insert or update or delete on public.connect_role_assignments for each row execute function public.connect_v11_log_change();
create trigger v11_contact_change after insert or update or delete on public.connect_team_contacts for each row execute function public.connect_v11_log_change();
create trigger v11_training_change after update on public.connect_trainings for each row execute function public.connect_v11_log_change();
create trigger v11_league_change after update on public.connect_league_v7 for each row execute function public.connect_v11_log_change();
commit;

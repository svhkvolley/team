-- Rollback-only integration test: new synthetic rows, no real election modified.
begin;
do $$
declare
  admin_id uuid;
  member_id uuid;
  closed_id uuid := gen_random_uuid();
  expired_id uuid := gen_random_uuid();
  active_id uuid := gen_random_uuid();
  award_id uuid := gen_random_uuid();
  candidates uuid[] := array[gen_random_uuid(),gen_random_uuid()];
begin
  select user_id into admin_id from public.svhk_accounts where role='admin' and status='approved' limit 1;
  select m.user_id into member_id from public.connect_members m where m.status='approved' and not exists(select 1 from public.svhk_accounts a where a.user_id=m.user_id and a.role='admin' and a.status='approved') limit 1;
  if admin_id is null or member_id is null then raise exception 'Missing admin/member test role'; end if;
  perform set_config('v156.admin_id',admin_id::text,true);
  perform set_config('v156.member_id',member_id::text,true);
  perform set_config('v156.closed_id',closed_id::text,true);
  perform set_config('v156.expired_id',expired_id::text,true);
  perform set_config('v156.active_id',active_id::text,true);
  perform set_config('v156.award_id',award_id::text,true);
  insert into public.connect_v9_elections(id,title,candidate_ids,closes_at,closed)
    values(closed_id,'Test – geschlossen',candidates,now()+interval '1 day',true),
      (expired_id,'Test – abgelaufen',candidates,now()-interval '1 day',false),
      (active_id,'Test – laufend',candidates,now()+interval '1 day',false);
  insert into public.connect_v9_voters(election_id,user_id) values(closed_id,member_id);
  insert into public.connect_v9_ballots(election_id,user_id,candidate_id) values(closed_id,member_id,null);
  insert into public.connect_awards_v7(id,title,v9_election_id) values(award_id,'Test – verliehen',closed_id);
end $$;
set local role authenticated;
do $$
declare n int;
begin
  perform set_config('request.jwt.claim.sub',current_setting('v156.member_id'),true);
  if public.connect_v2_is_admin() then raise exception 'Wrong member role'; end if;
  delete from public.connect_v9_elections where id=current_setting('v156.closed_id')::uuid;
  get diagnostics n = row_count;
  if n<>0 then raise exception 'Member deleted election'; end if;
  perform set_config('request.jwt.claim.sub',current_setting('v156.admin_id'),true);
  if not public.connect_v2_is_admin() then raise exception 'Wrong admin role'; end if;
  delete from public.connect_v9_elections where id=current_setting('v156.active_id')::uuid;
  get diagnostics n = row_count;
  if n<>0 then raise exception 'Admin deleted ongoing election'; end if;
  delete from public.connect_v9_elections where id=current_setting('v156.closed_id')::uuid;
  get diagnostics n = row_count;
  if n<>1 then raise exception 'Could not delete closed election'; end if;
  delete from public.connect_v9_elections where id=current_setting('v156.expired_id')::uuid;
  get diagnostics n = row_count;
  if n<>1 then raise exception 'Could not delete expired election'; end if;
end $$;
reset role;
do $$
begin
  if exists(select from public.connect_v9_voters where election_id=current_setting('v156.closed_id')::uuid)
  or exists(select from public.connect_v9_ballots where election_id=current_setting('v156.closed_id')::uuid)
  then raise exception 'Election child rows not removed'; end if;
  if not exists(select from public.connect_awards_v7 where id=current_setting('v156.award_id')::uuid and v9_election_id is null)
  then raise exception 'Award not preserved'; end if;
end $$;
rollback;

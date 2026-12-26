begin;
create extension if not exists http with schema extensions;
-- HTTP was newly enabled for this fixed-source import. Do not expose general HTTP functions to client roles.
do $$ declare f record; begin
 for f in select p.oid::regprocedure as signature from pg_proc p join pg_depend d on d.classid='pg_proc'::regclass and d.objid=p.oid join pg_extension e on e.oid=d.refobjid and e.extname='http' where d.deptype='e'
 loop execute format('revoke execute on function %s from public, anon, authenticated',f.signature); end loop;
end $$;
create schema if not exists connect_v11_internal;
revoke all on schema connect_v11_internal from public,anon,authenticated;
grant usage on schema connect_v11_internal to authenticated;
alter table public.connect_league_v7 add column if not exists official_source_id text;
alter table public.connect_league_v7 add column if not exists official_date_precision text check(official_date_precision in ('month','day','time'));
alter table public.connect_league_v7 add column if not exists official_missing boolean not null default false;
create unique index if not exists connect_v11_official_id on public.connect_league_v7(official_source_id) where official_source_id is not null;
alter table public.connect_v137_match_details add column if not exists official_opponent_mvp_names text not null default '';
create table if not exists public.connect_v11_liga_sync (
  id text primary key check(id='main'), season text, captured_at timestamptz,
  checked_at timestamptz, groups jsonb not null default '[]'::jsonb, error text,
  synced_count integer not null default 0
);
insert into public.connect_v11_liga_sync(id) values ('main') on conflict do nothing;
alter table public.connect_v11_liga_sync enable row level security;
revoke all on public.connect_v11_liga_sync from public,anon,authenticated;
grant select on public.connect_v11_liga_sync to authenticated;
create policy v11_liga_read on public.connect_v11_liga_sync for select to authenticated using (public.connect_v2_is_admin() or public.connect_v2_is_approved());

create or replace function connect_v11_internal.norm(v text) returns text language sql immutable set search_path='' as $$
 select regexp_replace(lower(coalesce(v,'')),'[^[:alnum:]]','','g')
$$;
create or replace function connect_v11_internal.reverse_score(v text) returns text language sql immutable set search_path='' as $$
 select split_part(v,':',2)||':'||split_part(v,':',1)
$$;
create or replace function connect_v11_internal.apply_feed(payload jsonb) returns jsonb
language plpgsql security invoker set search_path='' as $$
declare x jsonb; captured timestamptz; ss text; current_capture timestamptz;
 ht text; at text; teamid text; opp text; m public.connect_league_v7%rowtype;
 sid text; newstart timestamptz; prec text; result text; v_sets text; mvps text; oppmvps text; loc text; memo text; v_count integer:=0; matchid uuid; home_side boolean; own_name text;
begin
 perform pg_advisory_xact_lock(117711);
 if payload->>'schema'<>'1' or payload->>'source'<>'https://stadtliga-stralsund.de/' or
 jsonb_typeof(payload->'matches') is distinct from 'array' or jsonb_typeof(payload->'groups') is distinct from 'array' or
 jsonb_array_length(payload->'matches') not between 20 and 500 or jsonb_array_length(payload->'groups') not between 2 and 20 then raise exception 'Unvollständige Stadtligadaten'; end if;
 ss:=payload->>'season';captured:=(payload->>'capturedAt')::timestamptz;
 if ss !~ '^20[0-9]{2}/20[0-9]{2}$' or captured is null or captured>now()+interval '1 hour' or captured<now()-interval '30 days' then raise exception 'Ungültiger Datenstand';end if;
 select captured_at into current_capture from public.connect_v11_liga_sync where id='main';
 if current_capture is not null and captured<=current_capture then
   update public.connect_v11_liga_sync set checked_at=now(),error=case when captured<now()-interval '3 hours' then 'Datenquelle derzeit nicht aktuell.' else null end where id='main';
   return jsonb_build_object('ok',true,'unchanged',true,'captured_at',current_capture);
 end if;
 if (select count(distinct value->>'id') from jsonb_array_elements(payload->'matches'))<>jsonb_array_length(payload->'matches') then raise exception 'Doppelte Spiele';end if;
 for x in select value from jsonb_array_elements(payload->'matches') loop
  sid:=x->>'id';
  if sid is null or length(sid)>200 or sid not like replace(ss,'/','-')||'/%' or coalesce(x->>'home','')='' or coalesce(x->>'away','')='' or length(x->>'home')>120 or length(x->>'away')>120 or coalesce(x->>'score','') !~ '^([0-5]:[0-5])?$' then raise exception 'Ungültige Spielkarte';end if;
  select id into ht from public.connect_teams where kind='liga' and archived_at is null and connect_v11_internal.norm(name)=connect_v11_internal.norm(x->>'home') limit 1;
  select id into at from public.connect_teams where kind='liga' and archived_at is null and connect_v11_internal.norm(name)=connect_v11_internal.norm(x->>'away') limit 1;
  if ht is null and at is null then continue;end if;
  select * into m from public.connect_league_v7 where official_source_id=sid limit 1;
  if not found then
   -- Keep previously imported IDs (and fan/MVP references), including derbies viewed from the away team.
   select * into m from public.connect_league_v7 q where q.official_source_id is null and replace(q.season,'-','/')=ss and
    ((q.team_id=ht and connect_v11_internal.norm(q.opponent)=connect_v11_internal.norm(x->>'away')) or (q.team_id=at and connect_v11_internal.norm(q.opponent)=connect_v11_internal.norm(x->>'home'))) and
    ((coalesce(q.score,'')='' and coalesce(x->>'score','')='') or (coalesce(q.score,'')<>'' and coalesce(x->>'score','')<>'')) and
    (q.notes like '%Quelle: Stadtliga Stralsund%' or (coalesce(x->>'date','')<>'' and (q.starts_at at time zone 'Europe/Berlin')::date=(x->>'date')::date))
    order by case when q.notes like '%Quelle: Stadtliga Stralsund%' then 0 else 1 end limit 1;
  end if;
  if m.id is not null then teamid:=m.team_id;else teamid:=coalesce(ht,at);end if;
  home_side:=teamid=ht; if home_side is null then home_side:=false;end if;
  opp:=case when home_side then x->>'away' else x->>'home' end;
  result:=coalesce(x->>'score',''); if not home_side and result<>'' then result:=connect_v11_internal.reverse_score(result);end if;
  select coalesce(string_agg(case when home_side then a else connect_v11_internal.reverse_score(a) end,', ' order by n),'') into v_sets from jsonb_array_elements_text(coalesce(x->'sets','[]'::jsonb)) with ordinality t(a,n) where a ~ '^[0-9]{1,2}:[0-9]{1,2}$';
  select coalesce(string_agg(a,' / ' order by n),'') into mvps from jsonb_array_elements_text(coalesce(case when home_side then x->'homeMvp' else x->'awayMvp' end,'[]'::jsonb)) with ordinality t(a,n);
  select coalesce(string_agg(a,' / ' order by n),'') into oppmvps from jsonb_array_elements_text(coalesce(case when home_side then x->'awayMvp' else x->'homeMvp' end,'[]'::jsonb)) with ordinality t(a,n);
  if coalesce(x->>'date','') ~ '^20[0-9]{2}-[0-9]{2}-[0-9]{2}$' and coalesce(x->>'time','') ~ '^[0-2][0-9]:[0-5][0-9]$' then
    newstart:=((x->>'date')||' '||(x->>'time'))::timestamp at time zone 'Europe/Berlin';prec:='time';
  elsif result<>'' and m.id is not null and m.official_date_precision is distinct from 'month' and (coalesce(x->>'date','')='' or (m.starts_at at time zone 'Europe/Berlin')::date=(x->>'date')::date) then
    newstart:=m.starts_at;prec:=coalesce(m.official_date_precision,case when m.notes like 'Offizieller Spieltag%' then 'day' else 'time' end);
  elsif result<>'' and coalesce(x->>'date','') ~ '^20[0-9]{2}-[0-9]{2}-[0-9]{2}$' then
    newstart:=((x->>'date')||' 12:00')::timestamp at time zone 'Europe/Berlin';prec:='day';
  elsif result<>'' and coalesce(x->>'month','') ~ '^20[0-9]{2}-[0-9]{2}$' then
    newstart:=((x->>'month')||'-01 12:00')::timestamp at time zone 'Europe/Berlin';prec:='month';
  else raise exception 'Spiel ohne eindeutigem Termin';
  end if;
  loc:=coalesce(nullif(x->>'location',''),m.location,'');
  memo:=case when m.id is not null and coalesce(m.notes,'') not like '%Quelle: Stadtliga Stralsund%' then coalesce(m.notes,'') else
   case prec when 'month' then 'Offizieller Spielmonat – genauer Tag nicht veröffentlicht. ' when 'day' then 'Offizieller Spieltag – Uhrzeit nicht hinterlegt. ' else '' end||
   'Quelle: Stadtliga Stralsund.'||case when coalesce(x->>'rank','')<>'' then ' '||left(x->>'rank',160) else '' end end;
  if m.id is null then
   insert into public.connect_league_v7(team_id,opponent,starts_at,location,season,score,sets,notes,is_public,official_source_id,official_date_precision)
   values(teamid,opp,newstart,loc,ss,result,v_sets,memo,true,sid,prec) returning id into matchid;
  else
   matchid:=m.id;
   update public.connect_league_v7 set opponent=opp,starts_at=newstart,location=loc,season=ss,score=result,sets=v_sets,notes=memo,official_source_id=sid,official_date_precision=prec,official_missing=false
   where id=matchid and (opponent,starts_at,location,season,score,connect_league_v7.sets,notes,official_source_id,official_date_precision,official_missing) is distinct from (opp,newstart,loc,ss,result,v_sets,memo,sid,prec,false);
  end if;
  insert into public.connect_v137_match_details(match_id,official_mvp_names,official_opponent_mvp_names) values(matchid,left(mvps,500),left(oppmvps,500))
   on conflict(match_id) do update set official_mvp_names=excluded.official_mvp_names,official_opponent_mvp_names=excluded.official_opponent_mvp_names;
  v_count:=v_count+1;
 end loop;
 if v_count=0 then raise exception 'Keine passenden SVHK-Mannschaften gefunden';end if;
 -- Never delete a missing fixture or its local assignments. Mark it for review instead.
 with changed as (
  update public.connect_league_v7 q set official_missing=true where q.official_source_id is not null and replace(q.season,'-','/')=ss and q.starts_at>now() and coalesce(q.score,'')='' and not q.official_missing
   and not exists(select 1 from jsonb_array_elements(payload->'matches') f(value) where f.value->>'id'=q.official_source_id)
  returning id
 ) insert into public.connect_v11_changes(kind,ref_id) select 'league_change',id::text from changed on conflict(kind,ref_id) do update set changed_at=now();
 update public.connect_v11_liga_sync set season=ss,captured_at=captured,checked_at=now(),groups=payload->'groups',synced_count=v_count,error=null where id='main';
 return jsonb_build_object('ok',true,'count',v_count,'captured_at',captured);
end $$;
revoke all on function connect_v11_internal.norm(text),connect_v11_internal.reverse_score(text),connect_v11_internal.apply_feed(jsonb) from public,anon,authenticated;

create or replace function connect_v11_internal.sync_liga() returns jsonb
language plpgsql security definer set search_path='' as $$
declare resp extensions.http_response; payload jsonb;
begin
 if auth.uid() is not null then
   if not public.connect_v2_is_admin() then raise exception 'Nur Sektionsleitung';end if;
 elsif session_user not in ('postgres','supabase_admin') then raise exception 'Nur Sektionsleitung';end if;
 begin
  perform set_config('http.curlopt_timeout_ms','12000',true);
  select * into resp from extensions.http_get('https://raw.githubusercontent.com/svhkvolley/team/main/stadtliga-feed.json');
  if resp.status<>200 or octet_length(resp.content)>1500000 then raise exception 'Datenquelle nicht erreichbar';end if;
  payload:=resp.content::jsonb;
  return connect_v11_internal.apply_feed(payload);
 exception when others then
  update public.connect_v11_liga_sync set checked_at=now(),error='Abruf fehlgeschlagen. Letzter gültiger Datenstand bleibt bestehen.' where id='main';
  return jsonb_build_object('ok',false,'message','Offizielle Daten konnten nicht abgerufen werden. Letzter gültiger Stand bleibt erhalten.');
 end;
end $$;
revoke all on function connect_v11_internal.sync_liga() from public,anon,authenticated;
grant execute on function connect_v11_internal.sync_liga() to authenticated;
create or replace function public.connect_v11_sync_liga() returns jsonb
language sql security invoker set search_path='' as $$select connect_v11_internal.sync_liga()$$;
revoke all on function public.connect_v11_sync_liga() from public,anon,authenticated;
grant execute on function public.connect_v11_sync_liga() to authenticated;
commit;

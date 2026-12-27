-- Update 5: persist league categories and optional team interest for trial inquiries.
alter table public.connect_teams
  add column if not exists league_category text not null default 'mixed'
  check (league_category in ('mixed','women','men'));
update public.connect_teams set league_category='men'
where kind='liga' and archived_at is null and lower(btrim(name)) in ('männer','herren');

-- Keep the chosen public team name as a snapshot even if a team is renamed or archived.
alter table public.connect_inquiries
  add column if not exists preferred_team text check (char_length(preferred_team)<=100);

-- Preserve the existing legacy endpoint, validation, duplicate handling, and shared rate limits.
-- This is intentionally a public, write-only form endpoint; no inquiry rows are returned.
create or replace function public.connect_submit_inquiry_v153(
  p_name text, p_email text, p_phone text, p_experience text,
  p_interest text, p_day text, p_message text, p_team text, p_website text default ''
) returns void language plpgsql security definer set search_path='' as $$
declare chosen_team text;
begin
  if coalesce(p_website,'')<>'' then return; end if;
  if coalesce(char_length(btrim(p_name)),0) not between 1 and 120
    or coalesce(char_length(btrim(p_email)),0) not between 3 and 254
    or btrim(p_email) !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$'
    or coalesce(char_length(p_phone),0)>50
    or coalesce(char_length(p_message),0)>4000
    or p_experience is null or p_experience not in ('none','occasional','regular','league')
    or p_interest is null or p_interest not in ('trial','recreation','technique','league','undecided')
    or p_day is null or p_day not in ('monday','wednesday','friday','flexible')
    then raise exception 'Bitte Angaben prüfen.'; end if;
  if coalesce(p_team,'')<>'' then
    select t.name into chosen_team from public.connect_teams t
      where t.id=p_team and t.archived_at is null and t.kind in ('freizeit','liga') and t.id<>'spass';
    if not found then raise exception 'Diese Mannschaft ist nicht mehr verfügbar. Bitte Auswahl ändern.'; end if;
  end if;
  perform pg_advisory_xact_lock(81724051);
  if (select count(*) from public.connect_inquiries where created_at>now()-interval '1 hour')>=15
    or (select count(*) from public.connect_inquiries where created_at>now()-interval '1 day')>=60
    then raise exception 'Der Anfrageeingang ist vorübergehend ausgelastet. Bitte später erneut versuchen.'; end if;
  if exists(select 1 from public.connect_inquiries where lower(email)=lower(btrim(p_email)) and created_at>now()-interval '1 day') then return; end if;
  insert into public.connect_inquiries(display_name,email,phone,experience,interest,preferred_day,message,preferred_team)
    values(btrim(p_name),lower(btrim(p_email)),nullif(btrim(p_phone),''),p_experience,p_interest,p_day,coalesce(p_message,''),chosen_team);
end $$;
revoke all on function public.connect_submit_inquiry_v153(text,text,text,text,text,text,text,text,text) from public,anon,authenticated;
grant execute on function public.connect_submit_inquiry_v153(text,text,text,text,text,text,text,text,text) to anon;

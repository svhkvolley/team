CREATE OR REPLACE FUNCTION public.connect_v2_can_book_field(p_user uuid, p_training uuid, p_field uuid)
 RETURNS boolean
 LANGUAGE sql
 SET search_path TO ''
 AS $function$
 WITH own AS ( SELECT COALESCE( array_agg(tm.team_id), ARRAY[]::text[] ) AS teams FROM public.connect_profiles p JOIN public.connect_team_members tm ON tm.profile_id = p.id WHERE p.user_id = p_user ), access AS ( SELECT t.*, ( t.access_mode = 'all' OR own.teams && t.allowed_teams ) AS group_access, COALESCE( (t.release_mode = 'manual' AND t.manual_open) OR ( t.release_mode = 'auto' AND clock_timestamp() >= t.release_at AND ( SELECT count(*) FROM public.connect_bookings b WHERE b.training_id = t.id AND b.status = 'yes' AND EXISTS ( SELECT 1 FROM public.connect_profiles p JOIN public.connect_team_members tm ON tm.profile_id = p.id WHERE p.user_id = b.user_id AND tm.team_id = ANY(t.allowed_teams) ) ) < t.min_group_yes ), false ) AS fill_open, own.teams AS own_teams FROM public.connect_trainings t CROSS JOIN own WHERE t.id = p_training ) SELECT EXISTS ( SELECT 1 FROM access a JOIN public.connect_fields f ON f.training_id = a.id JOIN public.connect_halls h ON h.id = a.hall_id WHERE f.id = p_field AND h.active AND NOT a.cancelled AND a.starts_at > clock_timestamp() AND EXISTS ( SELECT 1 FROM public.connect_members m WHERE m.user_id = p_user AND m.status = 'approved' ) AND ((a.group_access AND (f.access_mode IN ('all','inherit') OR (f.access_mode='groups' AND a.own_teams && f.allowed_teams))) OR (a.fill_open AND f.allow_fill AND f.access_mode IN ('all','groups','inherit'))) );
$function$;
CREATE OR REPLACE FUNCTION public.connect_book(p_training uuid, p_answer text, p_field uuid DEFAULT NULL::uuid)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
 AS $function$
 DECLARE u uuid := auth.uid(); t public.connect_trainings%ROWTYPE; f public.connect_fields%ROWTYPE; old_booking public.connect_bookings%ROWTYPE; own_teams text[]; group_access boolean; fill_open boolean; group_yes integer; result_status text; BEGIN IF u IS NULL OR NOT public.connect_v2_is_approved() THEN RAISE EXCEPTION 'Mitgliederzugang erforderlich'; END IF; IF p_answer IS NULL OR p_answer NOT IN ('yes', 'maybe', 'no') THEN RAISE EXCEPTION 'Ungültige Rückmeldung'; END IF; SELECT * INTO t FROM public.connect_trainings WHERE id = p_training FOR UPDATE; IF NOT FOUND OR t.cancelled OR t.starts_at <= clock_timestamp() THEN RAISE EXCEPTION 'Training nicht buchbar'; END IF; SELECT * INTO old_booking FROM public.connect_bookings WHERE training_id = p_training AND user_id = u; SELECT COALESCE(array_agg(tm.team_id), ARRAY[]::text[]) INTO own_teams FROM public.connect_profiles p JOIN public.connect_team_members tm ON tm.profile_id = p.id WHERE p.user_id = u; group_access := t.access_mode = 'all' OR own_teams && t.allowed_teams; SELECT count(*) INTO group_yes FROM public.connect_bookings b WHERE b.training_id = p_training AND b.status = 'yes' AND EXISTS ( SELECT 1 FROM public.connect_profiles p JOIN public.connect_team_members tm ON tm.profile_id = p.id WHERE p.user_id = b.user_id AND tm.team_id = ANY(t.allowed_teams) ); fill_open := COALESCE( (t.release_mode = 'manual' AND t.manual_open) OR ( t.release_mode = 'auto' AND clock_timestamp() >= t.release_at AND group_yes < t.min_group_yes ), false ); IF NOT (group_access OR fill_open) AND NOT ( old_booking.user_id IS NOT NULL AND p_answer IN ('maybe', 'no') ) THEN RAISE EXCEPTION 'Dieses Training ist für deine Mannschaft nicht freigegeben'; END IF; result_status := p_answer; IF p_answer = 'yes' THEN SELECT * INTO f FROM public.connect_fields WHERE id = p_field AND training_id = p_training FOR UPDATE; IF NOT FOUND OR f.access_mode = 'closed' THEN RAISE EXCEPTION 'Spielfeld nicht verfügbar'; END IF; IF NOT public.connect_v2_can_book_field(u,p_training,p_field) THEN RAISE EXCEPTION 'Dieses Spielfeld ist deiner Mannschaft nicht zugeordnet oder nicht zum Auffüllen freigegeben'; END IF; IF ( SELECT count(*) FROM public.connect_bookings WHERE field_id = p_field AND status = 'yes' AND user_id <> u ) >= f.capacity OR EXISTS ( SELECT 1 FROM public.connect_bookings WHERE field_id = p_field AND status = 'waiting' AND user_id <> u ) THEN IF old_booking.status = 'yes' AND old_booking.field_id IS DISTINCT FROM p_field THEN RAISE EXCEPTION 'Feld nicht frei. Bisherige Zusage bleibt bestehen.'; END IF; IF NOT ( old_booking.status = 'yes' AND old_booking.field_id = p_field ) THEN result_status := 'waiting'; END IF; END IF; ELSE p_field := NULL; END IF; IF old_booking.status = result_status AND old_booking.field_id IS NOT DISTINCT FROM p_field THEN RETURN result_status; END IF; INSERT INTO public.connect_bookings (training_id, user_id, field_id, status) VALUES (p_training, u, p_field, result_status) ON CONFLICT (training_id, user_id) DO UPDATE SET field_id = EXCLUDED.field_id, status = EXCLUDED.status, updated_at = clock_timestamp(); INSERT INTO public.connect_booking_history (training_id, user_id, old_status, new_status, old_field_id, new_field_id) VALUES (p_training, u, old_booking.status, result_status, old_booking.field_id, p_field); RETURN result_status; END; 
$function$;

-- Preserve existing spectator registrations, add the two other responses.
ALTER TABLE public.connect_v137_match_fans ADD COLUMN IF NOT EXISTS status text NOT NULL DEFAULT 'fan' CHECK(status IN ('play','fan','no'));
ALTER TABLE public.connect_v137_match_fans ADD COLUMN IF NOT EXISTS updated_at timestamptz NOT NULL DEFAULT now();
DROP POLICY IF EXISTS v137_fans_read ON public.connect_v137_match_fans;
CREATE POLICY v137_fans_read ON public.connect_v137_match_fans FOR SELECT TO authenticated
 USING ((public.connect_v2_is_admin() OR public.connect_v2_is_approved()) AND (status IN ('play','fan') OR user_id=auth.uid() OR public.connect_v2_is_admin()));
DROP POLICY IF EXISTS v137_fans_insert ON public.connect_v137_match_fans;
DROP POLICY IF EXISTS v141_rsvp_update ON public.connect_v137_match_fans;
CREATE POLICY v137_fans_insert ON public.connect_v137_match_fans FOR INSERT TO authenticated WITH CHECK (
 user_id=auth.uid() AND (public.connect_v2_is_admin() OR public.connect_v2_is_approved()) AND EXISTS (
 SELECT 1 FROM public.connect_league_v7 m WHERE m.id=connect_v137_match_fans.match_id AND m.starts_at>now() AND coalesce(m.score,'')='' AND NOT coalesce(m.official_missing,false)
 AND (connect_v137_match_fans.status IN ('fan','no') OR EXISTS (
 SELECT 1 FROM public.connect_profiles p JOIN public.connect_team_members tm ON tm.profile_id=p.id
 JOIN public.connect_teams t ON t.id=tm.team_id
 WHERE p.user_id=auth.uid() AND t.kind='liga' AND t.archived_at IS NULL
 AND (t.id=m.team_id OR regexp_replace(lower(t.name),'[^a-z0-9äöüß]','','g')=regexp_replace(lower(m.opponent),'[^a-z0-9äöüß]','','g'))))));
CREATE POLICY v141_rsvp_update ON public.connect_v137_match_fans FOR UPDATE TO authenticated
 USING (user_id=auth.uid() AND (public.connect_v2_is_admin() OR public.connect_v2_is_approved()))
 WITH CHECK (user_id=auth.uid() AND (public.connect_v2_is_admin() OR public.connect_v2_is_approved()) AND EXISTS (
 SELECT 1 FROM public.connect_league_v7 m WHERE m.id=connect_v137_match_fans.match_id AND m.starts_at>now() AND coalesce(m.score,'')='' AND NOT coalesce(m.official_missing,false)
 AND (connect_v137_match_fans.status IN ('fan','no') OR EXISTS (
 SELECT 1 FROM public.connect_profiles p JOIN public.connect_team_members tm ON tm.profile_id=p.id
 JOIN public.connect_teams t ON t.id=tm.team_id
 WHERE p.user_id=auth.uid() AND t.kind='liga' AND t.archived_at IS NULL
 AND (t.id=m.team_id OR regexp_replace(lower(t.name),'[^a-z0-9äöüß]','','g')=regexp_replace(lower(m.opponent),'[^a-z0-9äöüß]','','g'))))));
GRANT UPDATE(status,updated_at) ON public.connect_v137_match_fans TO authenticated;
-- Keep identity keys immutable even if a legacy broad UPDATE grant exists.
CREATE OR REPLACE FUNCTION connect_internal.v141_match_rsvp_key() RETURNS trigger LANGUAGE plpgsql SET search_path='' AS $$
BEGIN
 IF NEW.match_id IS DISTINCT FROM OLD.match_id OR NEW.user_id IS DISTINCT FROM OLD.user_id THEN RAISE EXCEPTION 'Spiel und Mitglied dürfen nicht geändert werden'; END IF;
 NEW.updated_at=now(); RETURN NEW;
END $$;
DROP TRIGGER IF EXISTS v141_match_rsvp_key ON public.connect_v137_match_fans;
CREATE TRIGGER v141_match_rsvp_key BEFORE UPDATE ON public.connect_v137_match_fans FOR EACH ROW EXECUTE FUNCTION connect_internal.v141_match_rsvp_key();
-- Only the inspected official public fixture was incorrectly hidden.
UPDATE public.connect_league_v7 SET is_public=true
 WHERE team_id='svhk4' AND opponent='PSV I' AND starts_at='2027-01-04 19:00:00+00' AND NOT is_public AND NOT coalesce(official_missing,false) AND notes LIKE 'Quelle: Stadtliga Stralsund.%';
CREATE OR REPLACE FUNCTION connect_internal.v9_assignment_notify()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
 AS $function$
DECLARE pid uuid; uid uuid; k text; label text; detail text; nid uuid; existing_body text; title_text text;
BEGIN
 IF TG_OP='DELETE' THEN pid:=OLD.profile_id; ELSE pid:=NEW.profile_id; END IF;
 SELECT user_id INTO uid FROM public.connect_profiles WHERE id=pid;
 IF TG_TABLE_NAME='connect_team_members' THEN
   k:='team_changed'; title_text:='Mannschaftszuordnung geändert';
   SELECT name INTO label FROM public.connect_teams WHERE id=CASE WHEN TG_OP='DELETE' THEN OLD.team_id ELSE NEW.team_id END;
 ELSE
   k:='role_assigned'; title_text:='Postenbesetzung geändert';
   SELECT title INTO label FROM public.connect_roles WHERE id=CASE WHEN TG_OP='DELETE' THEN OLD.role_id ELSE NEW.role_id END;
 END IF;
 detail:=CASE WHEN TG_OP='DELETE' THEN 'Entfernt: ' ELSE 'Hinzugefügt: ' END || coalesce(label,'Zuordnung');
 IF uid IS NOT NULL AND NOT EXISTS(SELECT 1 FROM public.connect_notification_settings WHERE user_id=uid AND event_type=k AND NOT enabled) THEN
   SELECT id,body INTO nid,existing_body FROM public.connect_notifications WHERE recipient_id=uid AND event_type=k AND source_id=pid AND read_at IS NULL AND created_at>=clock_timestamp()-interval '2 minutes' AND v10_actor_id IS NOT DISTINCT FROM auth.uid() ORDER BY created_at DESC LIMIT 1 FOR UPDATE;
   IF nid IS NOT NULL THEN
     IF position(detail IN coalesce(existing_body,''))=0 THEN UPDATE public.connect_notifications SET body=left(coalesce(existing_body,'')||E'\n'||detail,2000) WHERE id=nid; END IF;
   ELSE PERFORM connect_internal.v9_emit(uid,k,title_text,detail,pid,false); END IF;
 END IF;
 IF TG_OP='DELETE' THEN RETURN OLD; END IF; RETURN NEW;
END;
$function$;

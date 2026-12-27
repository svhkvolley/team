-- SVHK Connect 12.8: limited responsibilities, wishes/feedback, private albums,
-- voluntary training days/birthdays, historical data retained.
CREATE TABLE IF NOT EXISTS public.connect_v150_permissions (
  profile_id uuid NOT NULL REFERENCES public.connect_profiles(id) ON DELETE CASCADE,
  permission text NOT NULL CHECK (permission IN ('coach_training','feedback_review','training_templates')),
  PRIMARY KEY (profile_id,permission)
);
ALTER TABLE public.connect_v150_permissions ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.connect_v150_permissions FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT, DELETE ON public.connect_v150_permissions TO authenticated;
CREATE POLICY v150_permission_read ON public.connect_v150_permissions FOR SELECT TO authenticated
 USING (public.connect_v2_is_admin() OR (public.connect_v2_is_approved() AND EXISTS(SELECT 1 FROM public.connect_profiles p WHERE p.id=profile_id AND p.user_id=auth.uid())));
CREATE POLICY v150_permission_admin ON public.connect_v150_permissions FOR ALL TO authenticated
 USING (public.connect_v2_is_admin()) WITH CHECK (public.connect_v2_is_admin());
CREATE OR REPLACE FUNCTION public.connect_v150_can(p_permission text)
 RETURNS boolean LANGUAGE sql STABLE SECURITY INVOKER SET search_path='' AS $$
 SELECT auth.uid() IS NOT NULL AND (public.connect_v2_is_admin() OR
 (public.connect_v2_is_approved() AND EXISTS(
 SELECT 1 FROM public.connect_v150_permissions g JOIN public.connect_profiles p ON p.id=g.profile_id
 WHERE p.user_id=auth.uid() AND g.permission=p_permission)))
$$;
REVOKE ALL ON FUNCTION public.connect_v150_can(text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.connect_v150_can(text) TO authenticated;
CREATE POLICY v150_templates_delegate ON public.connect_v118_training_templates FOR ALL TO authenticated
 USING (public.connect_v150_can('training_templates')) WITH CHECK (public.connect_v150_can('training_templates'));
REVOKE TRUNCATE, REFERENCES, TRIGGER ON public.connect_v118_training_templates FROM authenticated,anon;

-- Profile-based preferred days also work for prepared profiles without a login.
CREATE TABLE public.connect_v150_training_days (
 profile_id uuid PRIMARY KEY REFERENCES public.connect_profiles(id) ON DELETE CASCADE,
 days text[] NOT NULL DEFAULT '{}' CHECK (cardinality(days)<=3 AND days <@ ARRAY['mo','mi','fr']::text[] AND array_position(days,NULL::text) IS NULL)
);
ALTER TABLE public.connect_v150_training_days ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.connect_v150_training_days FROM PUBLIC,anon,authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.connect_v150_training_days TO authenticated;
CREATE POLICY v150_days_read ON public.connect_v150_training_days FOR SELECT TO authenticated
 USING (public.connect_v2_is_admin() OR (public.connect_v2_is_approved() AND EXISTS(SELECT 1 FROM public.connect_profiles p WHERE p.id=profile_id AND p.user_id=auth.uid())));
CREATE POLICY v150_days_write ON public.connect_v150_training_days FOR ALL TO authenticated
 USING (public.connect_v2_is_admin() OR (public.connect_v2_is_approved() AND EXISTS(SELECT 1 FROM public.connect_profiles p WHERE p.id=profile_id AND p.user_id=auth.uid())))
 WITH CHECK (public.connect_v2_is_admin() OR (public.connect_v2_is_approved() AND EXISTS(SELECT 1 FROM public.connect_profiles p WHERE p.id=profile_id AND p.user_id=auth.uid())));
INSERT INTO public.connect_v150_training_days(profile_id,days)
 SELECT p.id,ARRAY(SELECT DISTINCT x FROM unnest(coalesce(pref.preferred_days,'{}'::text[])||
 CASE WHEN EXISTS(SELECT 1 FROM public.connect_team_members m WHERE m.profile_id=p.id AND m.team_id='spass') THEN ARRAY['fr']::text[] ELSE '{}'::text[] END) AS x
 WHERE x IN ('mo','mi','fr') ORDER BY x)
 FROM public.connect_profiles p LEFT JOIN public.connect_v9_preferences pref ON pref.user_id=p.user_id
 WHERE pref.preferred_days IS NOT NULL OR EXISTS(SELECT 1 FROM public.connect_team_members m WHERE m.profile_id=p.id AND m.team_id='spass')
 ON CONFLICT(profile_id) DO NOTHING;
-- Keep historic team links and access rules. Existing open Friday training stays open.
UPDATE public.connect_teams SET archived_at=now() WHERE id='spass' AND archived_at IS NULL;

CREATE OR REPLACE FUNCTION public.connect_v137_save_days(p_days text[])
 RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
 DECLARE pid uuid;
 BEGIN
 IF auth.uid() IS NULL OR NOT public.connect_v2_is_approved() THEN RAISE EXCEPTION 'Mitgliederzugang erforderlich'; END IF;
 IF p_days IS NULL OR cardinality(p_days)>3 OR NOT(p_days <@ ARRAY['mo','mi','fr']::text[]) OR array_position(p_days,NULL::text) IS NOT NULL THEN RAISE EXCEPTION 'Ungültige Trainingstage'; END IF;
 SELECT id INTO pid FROM public.connect_profiles WHERE user_id=auth.uid();
 IF pid IS NOT NULL THEN
 INSERT INTO public.connect_v150_training_days(profile_id,days) VALUES(pid,p_days) ON CONFLICT(profile_id) DO UPDATE SET days=excluded.days;
 END IF;
 INSERT INTO public.connect_v9_preferences(user_id,preferred_days) VALUES(auth.uid(),p_days) ON CONFLICT(user_id) DO UPDATE SET preferred_days=excluded.preferred_days;
 END $$;
REVOKE ALL ON FUNCTION public.connect_v137_save_days(text[]) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.connect_v137_save_days(text[]) TO authenticated;

-- No year of birth is stored. Hidden values are only visible to the person.
CREATE TABLE public.connect_v150_birthdays (
 profile_id uuid PRIMARY KEY REFERENCES public.connect_profiles(id) ON DELETE CASCADE,
 month smallint NOT NULL CHECK (month BETWEEN 1 AND 12),
 day smallint NOT NULL CHECK (day BETWEEN 1 AND CASE WHEN month=2 THEN 29 WHEN month IN(4,6,9,11) THEN 30 ELSE 31 END),
 visible boolean NOT NULL DEFAULT false
);
ALTER TABLE public.connect_v150_birthdays ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.connect_v150_birthdays FROM PUBLIC,anon,authenticated;
GRANT SELECT,INSERT,UPDATE,DELETE ON public.connect_v150_birthdays TO authenticated;
CREATE POLICY v150_birthday_read ON public.connect_v150_birthdays FOR SELECT TO authenticated
 USING ((visible AND (public.connect_v2_is_admin() OR public.connect_v2_is_approved())) OR
 (public.connect_v2_is_approved() AND EXISTS(SELECT 1 FROM public.connect_profiles p WHERE p.id=profile_id AND p.user_id=auth.uid())));
CREATE POLICY v150_birthday_own ON public.connect_v150_birthdays FOR ALL TO authenticated
 USING (public.connect_v2_is_approved() AND EXISTS(SELECT 1 FROM public.connect_profiles p WHERE p.id=profile_id AND p.user_id=auth.uid()))
 WITH CHECK (public.connect_v2_is_approved() AND EXISTS(SELECT 1 FROM public.connect_profiles p WHERE p.id=profile_id AND p.user_id=auth.uid()));

-- Training wishes and feedback are not public posts. Only sender and assigned reviewers read them.
CREATE TABLE public.connect_v150_requests (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 user_id uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE CASCADE,
 kind text NOT NULL CHECK(kind IN('training','feedback')),
 topic text NOT NULL CHECK(topic IN('allgemein','basics','intensiv','idee','problem')),
 body text NOT NULL CHECK(char_length(btrim(body)) BETWEEN 1 AND 2000),
 status text NOT NULL DEFAULT 'new' CHECK(status IN('new','in_review','done')),
 review_note text NOT NULL DEFAULT '' CHECK(char_length(review_note)<=1000),
 created_at timestamptz NOT NULL DEFAULT now(),
 updated_at timestamptz NOT NULL DEFAULT now(),
 CHECK ((kind='training' AND topic IN('allgemein','basics','intensiv')) OR (kind='feedback' AND topic IN('idee','problem')))
);
CREATE INDEX connect_v150_requests_user_idx ON public.connect_v150_requests(user_id,created_at DESC);
CREATE INDEX connect_v150_requests_kind_idx ON public.connect_v150_requests(kind,status);
ALTER TABLE public.connect_v150_requests ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.connect_v150_requests FROM PUBLIC,anon,authenticated;
GRANT SELECT ON public.connect_v150_requests TO authenticated;
GRANT INSERT(kind,topic,body) ON public.connect_v150_requests TO authenticated;
GRANT UPDATE(status,review_note) ON public.connect_v150_requests TO authenticated;
CREATE POLICY v150_requests_read ON public.connect_v150_requests FOR SELECT TO authenticated
 USING ((public.connect_v2_is_approved() AND user_id=auth.uid()) OR public.connect_v150_can(CASE WHEN kind='training' THEN 'coach_training' ELSE 'feedback_review' END));
CREATE POLICY v150_requests_submit ON public.connect_v150_requests FOR INSERT TO authenticated
 WITH CHECK (public.connect_v2_is_approved() AND user_id=auth.uid() AND status='new' AND review_note='');
CREATE POLICY v150_requests_review ON public.connect_v150_requests FOR UPDATE TO authenticated
 USING (public.connect_v150_can(CASE WHEN kind='training' THEN 'coach_training' ELSE 'feedback_review' END))
 WITH CHECK (public.connect_v150_can(CASE WHEN kind='training' THEN 'coach_training' ELSE 'feedback_review' END));

CREATE OR REPLACE FUNCTION connect_internal.v150_request_notify() RETURNS trigger
 LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
 DECLARE person record; label text; typ text;
 BEGIN
 IF TG_OP='UPDATE' THEN
  NEW.updated_at=now();
  IF NEW.status IS DISTINCT FROM OLD.status OR NEW.review_note IS DISTINCT FROM OLD.review_note THEN
    PERFORM connect_internal.v9_emit(NEW.user_id,'request_update','Rückmeldung zu deiner Anfrage','Der Bearbeitungsstatus wurde aktualisiert.',NEW.id,false);
  END IF;
  RETURN NEW;
 END IF;
 label:=CASE WHEN NEW.kind='training' THEN 'Neuer Trainingswunsch' ELSE 'Neues App-Feedback' END;
 typ:=CASE WHEN NEW.kind='training' THEN 'training_wish' ELSE 'app_feedback' END;
 FOR person IN
 SELECT user_id FROM public.svhk_accounts WHERE role='admin' AND status='approved'
 UNION SELECT p.user_id FROM public.connect_v150_permissions x JOIN public.connect_profiles p ON p.id=x.profile_id
 JOIN public.connect_members m ON m.user_id=p.user_id AND m.status='approved'
 WHERE x.permission=CASE WHEN NEW.kind='training' THEN 'coach_training' ELSE 'feedback_review' END
 LOOP
 PERFORM connect_internal.v9_emit(person.user_id,typ,label,'Eine neue Rückmeldung wartet auf Bearbeitung.',NEW.id,false);
 END LOOP;
 RETURN NEW;
 END $$;
REVOKE ALL ON FUNCTION connect_internal.v150_request_notify() FROM PUBLIC,anon,authenticated;
CREATE TRIGGER v150_request_new AFTER INSERT ON public.connect_v150_requests FOR EACH ROW EXECUTE FUNCTION connect_internal.v150_request_notify();
CREATE TRIGGER v150_request_update BEFORE UPDATE OF status,review_note ON public.connect_v150_requests FOR EACH ROW EXECUTE FUNCTION connect_internal.v150_request_notify();

-- Private albums; associated photos use the existing protected storage and consent system.
CREATE TABLE public.connect_v150_albums (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 title text NOT NULL CHECK(char_length(btrim(title)) BETWEEN 1 AND 120),
 album_year smallint NOT NULL CHECK(album_year BETWEEN 1900 AND 2100),
 team_id text REFERENCES public.connect_teams(id) ON DELETE SET NULL,
 event_id uuid REFERENCES public.connect_posts(id) ON DELETE SET NULL,
 description text NOT NULL DEFAULT '' CHECK(char_length(description)<=1000),
 cover_media_id uuid REFERENCES public.connect_media(id) ON DELETE SET NULL,
 created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.connect_v150_albums ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.connect_v150_albums FROM PUBLIC,anon,authenticated;
GRANT SELECT,INSERT,UPDATE,DELETE ON public.connect_v150_albums TO authenticated;
CREATE POLICY v150_albums_read ON public.connect_v150_albums FOR SELECT TO authenticated USING(public.connect_v2_is_approved() OR public.connect_v2_is_admin());
CREATE POLICY v150_albums_admin ON public.connect_v150_albums FOR ALL TO authenticated USING(public.connect_v2_is_admin()) WITH CHECK(public.connect_v2_is_admin());
ALTER TABLE public.connect_media ADD COLUMN v150_album_id uuid REFERENCES public.connect_v150_albums(id) ON DELETE RESTRICT;
ALTER TABLE public.connect_media ADD COLUMN v150_ready boolean NOT NULL DEFAULT false;
ALTER TABLE public.connect_media ADD CONSTRAINT v150_album_media_private CHECK(v150_album_id IS NULL OR (bucket_id='connect-private' AND kind='gallery' AND num_nonnulls(post_id,team_id,profile_id)=0));
CREATE INDEX connect_v150_album_media_idx ON public.connect_media(v150_album_id) WHERE v150_album_id IS NOT NULL;
-- Read-time consent check (also used by the storage policy, which queries connect_media).
-- A private internal helper can see consent rows without exposing them to members.
CREATE OR REPLACE FUNCTION connect_internal.v150_gallery_consent(p_media uuid,p_ready boolean)
 RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path='' AS $$
 SELECT public.connect_v2_is_admin() OR (public.connect_v2_is_approved() AND p_ready AND NOT EXISTS(
   SELECT 1 FROM public.connect_v9_media_subjects s LEFT JOIN public.connect_profiles p ON p.id=s.profile_id
   LEFT JOIN public.connect_v9_preferences pref ON pref.user_id=p.user_id
   WHERE s.media_id=p_media AND pref.internal_photos IS DISTINCT FROM true))
 $$;
REVOKE ALL ON FUNCTION connect_internal.v150_gallery_consent(uuid,boolean) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION connect_internal.v150_gallery_consent(uuid,boolean) TO authenticated;
CREATE POLICY v150_media_consent ON public.connect_media AS RESTRICTIVE FOR SELECT TO authenticated
 USING (v150_album_id IS NULL OR connect_internal.v150_gallery_consent(id,v150_ready));
-- If a consent link is removed (including account deletion), hide the photo until rechecked.
CREATE OR REPLACE FUNCTION connect_internal.v150_gallery_subject_removed() RETURNS trigger
 LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
 BEGIN
 UPDATE public.connect_media SET v150_ready=false WHERE id=OLD.media_id AND v150_album_id IS NOT NULL;
 RETURN OLD;
 END $$;
REVOKE ALL ON FUNCTION connect_internal.v150_gallery_subject_removed() FROM PUBLIC,anon,authenticated;
CREATE TRIGGER v150_gallery_subject_removed AFTER DELETE ON public.connect_v9_media_subjects
 FOR EACH ROW EXECUTE FUNCTION connect_internal.v150_gallery_subject_removed();

-- Preserve existing confirmed and historical records; no new maybe/waiting responses.
CREATE OR REPLACE FUNCTION public.connect_promote_waiting(p_training uuid,p_field uuid)
 RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
 BEGIN RETURN; END $$;


-- Coach identities are visible to signed-in members, but other grants remain private.
CREATE POLICY v150_coaches_visible ON public.connect_v150_permissions FOR SELECT TO authenticated
 USING (permission='coach_training' AND public.connect_v2_is_approved());
CREATE OR REPLACE FUNCTION public.connect_v150_set_permissions(p_profile uuid,p_permissions text[])
 RETURNS void LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $$
 BEGIN
 IF auth.uid() IS NULL OR NOT public.connect_v2_is_admin() THEN RAISE EXCEPTION 'Nur Sektionsleitung'; END IF;
 IF p_permissions IS NULL OR cardinality(p_permissions)>3 OR NOT(p_permissions <@ ARRAY['coach_training','feedback_review','training_templates']::text[]) OR array_position(p_permissions,NULL::text) IS NOT NULL THEN RAISE EXCEPTION 'Ungültige Berechtigungen'; END IF;
 PERFORM 1 FROM public.connect_profiles WHERE id=p_profile;
 IF NOT FOUND THEN RAISE EXCEPTION 'Profil nicht gefunden'; END IF;
 DELETE FROM public.connect_v150_permissions WHERE profile_id=p_profile AND NOT(permission=ANY(p_permissions));
 INSERT INTO public.connect_v150_permissions(profile_id,permission) SELECT p_profile,x FROM unnest(p_permissions) AS x ON CONFLICT DO NOTHING;
 END $$;
REVOKE ALL ON FUNCTION public.connect_v150_set_permissions(uuid,text[]) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.connect_v150_set_permissions(uuid,text[]) TO authenticated;

CREATE OR REPLACE FUNCTION public.connect_book(p_training uuid, p_answer text, p_field uuid DEFAULT NULL::uuid)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
 DECLARE u uuid := auth.uid(); t public.connect_trainings%ROWTYPE; f public.connect_fields%ROWTYPE; old_booking public.connect_bookings%ROWTYPE; own_teams text[]; group_access boolean; fill_open boolean; group_yes integer; result_status text; BEGIN IF u IS NULL OR NOT public.connect_v2_is_approved() THEN RAISE EXCEPTION 'Mitgliederzugang erforderlich'; END IF; IF p_answer IS NULL OR p_answer NOT IN ('yes', 'no') THEN RAISE EXCEPTION 'Ungültige Rückmeldung'; END IF; SELECT * INTO t FROM public.connect_trainings WHERE id = p_training FOR UPDATE; IF NOT FOUND OR t.cancelled OR t.starts_at <= clock_timestamp() THEN RAISE EXCEPTION 'Training nicht buchbar'; END IF; SELECT * INTO old_booking FROM public.connect_bookings WHERE training_id = p_training AND user_id = u; SELECT COALESCE(array_agg(tm.team_id), ARRAY[]::text[]) INTO own_teams FROM public.connect_profiles p JOIN public.connect_team_members tm ON tm.profile_id = p.id WHERE p.user_id = u; group_access := t.access_mode = 'all' OR own_teams && t.allowed_teams; SELECT count(*) INTO group_yes FROM public.connect_bookings b WHERE b.training_id = p_training AND b.status = 'yes' AND EXISTS ( SELECT 1 FROM public.connect_profiles p JOIN public.connect_team_members tm ON tm.profile_id = p.id WHERE p.user_id = b.user_id AND tm.team_id = ANY(t.allowed_teams) ); fill_open := EXISTS (SELECT 1 FROM public.connect_fields cf WHERE cf.training_id=p_training AND public.connect_v2_can_book_field(u,p_training,cf.id)); IF NOT (group_access OR fill_open) AND NOT ( old_booking.user_id IS NOT NULL AND p_answer = 'no' ) THEN RAISE EXCEPTION 'Dieses Training ist für deine Mannschaft nicht freigegeben'; END IF; result_status := p_answer; IF p_answer = 'yes' THEN SELECT * INTO f FROM public.connect_fields WHERE id = p_field AND training_id = p_training FOR UPDATE; IF NOT FOUND OR f.access_mode = 'closed' THEN RAISE EXCEPTION 'Spielfeld nicht verfügbar'; END IF; IF NOT public.connect_v2_can_book_field(u,p_training,p_field) THEN RAISE EXCEPTION 'Dieses Spielfeld ist deiner Mannschaft nicht zugeordnet oder nicht zum Auffüllen freigegeben'; END IF; IF (SELECT count(*) FROM public.connect_bookings WHERE field_id=p_field AND status='yes' AND user_id<>u) >= f.capacity AND NOT (coalesce(old_booking.status,'')='yes' AND old_booking.field_id=p_field) THEN RAISE EXCEPTION 'Dieses Feld ist ausgebucht. Eine bisherige Zusage bleibt bestehen.'; END IF; ELSE p_field := NULL; END IF; IF old_booking.status = result_status AND old_booking.field_id IS NOT DISTINCT FROM p_field THEN RETURN result_status; END IF; INSERT INTO public.connect_bookings (training_id, user_id, field_id, status) VALUES (p_training, u, p_field, result_status) ON CONFLICT (training_id, user_id) DO UPDATE SET field_id = EXCLUDED.field_id, status = EXCLUDED.status, updated_at = clock_timestamp(); INSERT INTO public.connect_booking_history (training_id, user_id, old_status, new_status, old_field_id, new_field_id) VALUES (p_training, u, old_booking.status, result_status, old_booking.field_id, p_field); RETURN result_status; END; 
$function$

;
REVOKE ALL ON FUNCTION public.connect_book(uuid,text,uuid) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.connect_book(uuid,text,uuid) TO authenticated;
-- Existing event and team photos may be viewed in virtual albums only if their
-- subjects are recorded and internal consent still holds. No files are copied.
CREATE OR REPLACE FUNCTION connect_internal.v150_legacy_photo_consent(p_media uuid)
 RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path='' AS $$
 SELECT (public.connect_v2_is_approved() OR public.connect_v2_is_admin()) AND
 EXISTS(SELECT 1 FROM public.connect_v9_media_subjects s WHERE s.media_id=p_media)
 AND NOT EXISTS(SELECT 1 FROM public.connect_v9_media_subjects s
 LEFT JOIN public.connect_profiles p ON p.id=s.profile_id
 LEFT JOIN public.connect_v9_preferences pref ON pref.user_id=p.user_id
 WHERE s.media_id=p_media AND pref.internal_photos IS DISTINCT FROM true)
 $$;
REVOKE ALL ON FUNCTION connect_internal.v150_legacy_photo_consent(uuid) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION connect_internal.v150_legacy_photo_consent(uuid) TO authenticated;
CREATE OR REPLACE FUNCTION public.connect_v150_legacy_gallery_ids()
 RETURNS TABLE(media_id uuid) LANGUAGE sql STABLE SECURITY INVOKER SET search_path='' AS $$
 SELECT m.id FROM public.connect_media m
 WHERE m.v150_album_id IS NULL AND (m.kind IN ('gallery','cover','team_photo'))
 AND ((m.post_id IS NOT NULL AND EXISTS(SELECT 1 FROM public.connect_posts p
 WHERE p.id=m.post_id AND p.status IN('published','archived') AND (p.category='event' OR p.v9_kind='review')))
 OR (m.team_id IS NOT NULL AND m.kind='team_photo'))
 AND connect_internal.v150_legacy_photo_consent(m.id)
 $$;
REVOKE ALL ON FUNCTION public.connect_v150_legacy_gallery_ids() FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.connect_v150_legacy_gallery_ids() TO authenticated;

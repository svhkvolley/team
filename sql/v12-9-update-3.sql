-- Update 3: scoped Friday wishes and referenced gallery organization. No historical records removed.
CREATE TABLE public.connect_v151_coaches (
 topic text PRIMARY KEY CHECK(topic IN ('basics','intensiv')),
 profile_id uuid REFERENCES public.connect_profiles(id) ON DELETE SET NULL
);
ALTER TABLE public.connect_v151_coaches ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.connect_v151_coaches FROM PUBLIC,anon,authenticated;
GRANT SELECT,INSERT,UPDATE,DELETE ON public.connect_v151_coaches TO authenticated;
CREATE POLICY v151_coaches_read ON public.connect_v151_coaches FOR SELECT TO authenticated USING(public.connect_v2_is_approved() OR public.connect_v2_is_admin());
CREATE POLICY v151_coaches_admin ON public.connect_v151_coaches FOR ALL TO authenticated USING(public.connect_v2_is_admin()) WITH CHECK(public.connect_v2_is_admin());
-- No implicit change of membership/access; admin assigns the two roles explicitly.
CREATE FUNCTION public.connect_v151_wish_topic(p text) RETURNS text
 LANGUAGE sql IMMUTABLE SET search_path='' AS $$
 SELECT CASE WHEN p ~* 'techn(i|ik)' AND p ~* 'ren(e|é)' THEN 'basics'
             WHEN p ~* 'techn(i|ik)' AND p ~* 'felix' THEN 'intensiv' END
 $$;
CREATE TABLE public.connect_v151_wishes (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 user_id uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE CASCADE,
 training_id uuid NOT NULL REFERENCES public.connect_trainings(id) ON DELETE CASCADE,
 field_id uuid NOT NULL REFERENCES public.connect_fields(id) ON DELETE CASCADE,
 body text NOT NULL CHECK(char_length(btrim(body)) BETWEEN 1 AND 1000),
 created_at timestamptz NOT NULL DEFAULT now(),
 updated_at timestamptz NOT NULL DEFAULT now(),
 UNIQUE(user_id,training_id,field_id)
);
ALTER TABLE public.connect_v151_wishes ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.connect_v151_wishes FROM PUBLIC,anon,authenticated;
GRANT SELECT,DELETE ON public.connect_v151_wishes TO authenticated;
GRANT UPDATE(body) ON public.connect_v151_wishes TO authenticated;
GRANT INSERT(training_id,field_id,body) ON public.connect_v151_wishes TO authenticated;
CREATE INDEX v151_wishes_field ON public.connect_v151_wishes(field_id);
CREATE FUNCTION public.connect_v151_wish_eligible(p_training uuid,p_field uuid) RETURNS boolean
 LANGUAGE sql STABLE SECURITY INVOKER SET search_path='' AS $$
 SELECT public.connect_v2_is_approved() AND EXISTS(
 SELECT 1 FROM public.connect_trainings t JOIN public.connect_fields f ON f.training_id=t.id
 JOIN public.connect_bookings b ON b.training_id=t.id AND b.field_id=f.id
 WHERE t.id=p_training AND f.id=p_field AND b.user_id=auth.uid() AND b.status='yes'
 AND NOT t.cancelled AND t.starts_at>now() AND f.access_mode<>'closed'
 AND extract(isodow from t.starts_at AT TIME ZONE 'Europe/Berlin')=5
 AND public.connect_v151_wish_topic(f.purpose) IS NOT NULL)
 $$;
CREATE FUNCTION public.connect_v151_coach_for(p_field uuid) RETURNS boolean
 LANGUAGE sql STABLE SECURITY INVOKER SET search_path='' AS $$
 SELECT public.connect_v2_is_approved() AND public.connect_v150_can('coach_training') AND EXISTS(
 SELECT 1 FROM public.connect_fields f JOIN public.connect_v151_coaches c ON c.topic=public.connect_v151_wish_topic(f.purpose)
 JOIN public.connect_profiles p ON p.id=c.profile_id WHERE f.id=p_field AND p.user_id=auth.uid())
 $$;
REVOKE ALL ON FUNCTION public.connect_v151_wish_eligible(uuid,uuid),public.connect_v151_coach_for(uuid),public.connect_v151_wish_topic(text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.connect_v151_wish_eligible(uuid,uuid),public.connect_v151_coach_for(uuid),public.connect_v151_wish_topic(text) TO authenticated;
CREATE POLICY v151_wishes_read ON public.connect_v151_wishes FOR SELECT TO authenticated USING(
 public.connect_v2_is_admin() OR (public.connect_v2_is_approved() AND user_id=auth.uid())
 OR (public.connect_v151_coach_for(field_id) AND EXISTS(
 SELECT 1 FROM public.connect_bookings b JOIN public.connect_trainings t ON t.id=b.training_id
 WHERE b.user_id=connect_v151_wishes.user_id AND b.training_id=connect_v151_wishes.training_id
 AND b.field_id=connect_v151_wishes.field_id AND b.status='yes' AND NOT t.cancelled)));
CREATE POLICY v151_wishes_insert ON public.connect_v151_wishes FOR INSERT TO authenticated
 WITH CHECK(user_id=auth.uid() AND public.connect_v151_wish_eligible(training_id,field_id));
CREATE POLICY v151_wishes_update ON public.connect_v151_wishes FOR UPDATE TO authenticated
 USING(user_id=auth.uid() AND public.connect_v151_wish_eligible(training_id,field_id))
 WITH CHECK(user_id=auth.uid() AND public.connect_v151_wish_eligible(training_id,field_id));
CREATE POLICY v151_wishes_delete ON public.connect_v151_wishes FOR DELETE TO authenticated USING(user_id=auth.uid() AND public.connect_v2_is_approved());
-- Retain historical generic wishes, but no new requests through the old menu.
DROP POLICY v150_requests_submit ON public.connect_v150_requests;
CREATE POLICY v150_requests_submit ON public.connect_v150_requests FOR INSERT TO authenticated
 WITH CHECK(public.connect_v2_is_approved() AND user_id=auth.uid() AND kind='feedback' AND status='new' AND review_note='');
DROP POLICY v150_requests_read ON public.connect_v150_requests;
CREATE POLICY v150_requests_read ON public.connect_v150_requests FOR SELECT TO authenticated
 USING((public.connect_v2_is_approved() AND user_id=auth.uid()) OR public.connect_v2_is_admin() OR (kind='feedback' AND public.connect_v150_can('feedback_review')));
DROP POLICY v150_requests_review ON public.connect_v150_requests;
CREATE POLICY v150_requests_review ON public.connect_v150_requests FOR UPDATE TO authenticated
 USING(public.connect_v2_is_admin() OR (kind='feedback' AND public.connect_v150_can('feedback_review')))
 WITH CHECK(public.connect_v2_is_admin() OR (kind='feedback' AND public.connect_v150_can('feedback_review')));
CREATE FUNCTION connect_internal.v151_wish_notify() RETURNS trigger
 LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
 DECLARE uid uuid; target_topic text;
 BEGIN
 IF TG_OP='UPDATE' AND NEW.body=OLD.body THEN RETURN NEW; END IF;
 NEW.updated_at=now();
 SELECT public.connect_v151_wish_topic(f.purpose) INTO target_topic FROM public.connect_fields f WHERE f.id=NEW.field_id;
 FOR uid IN SELECT p.user_id FROM public.connect_v151_coaches c JOIN public.connect_profiles p ON p.id=c.profile_id
 JOIN public.connect_v150_permissions g ON g.profile_id=p.id AND g.permission='coach_training'
 JOIN public.connect_members m ON m.user_id=p.user_id AND m.status='approved'
 WHERE c.topic=target_topic
 UNION SELECT user_id FROM public.svhk_accounts WHERE role='admin' AND status='approved'
 LOOP
 PERFORM connect_internal.v9_emit(uid,'training_wish','Trainingswunsch für Freitag','Ein Trainingswunsch wurde eingetragen oder geändert.',NEW.training_id,false);
 END LOOP;
 RETURN NEW;
 END $$;
REVOKE ALL ON FUNCTION connect_internal.v151_wish_notify() FROM PUBLIC,anon,authenticated;
CREATE TRIGGER v151_wish_notify BEFORE INSERT OR UPDATE OF body ON public.connect_v151_wishes FOR EACH ROW EXECUTE FUNCTION connect_internal.v151_wish_notify();

-- Gallery keeps original media/storage unchanged. Automatic albums are computed from source, year, and category.
ALTER TABLE public.connect_posts ADD COLUMN v151_gallery boolean NOT NULL DEFAULT true;
ALTER TABLE public.connect_media ADD COLUMN v151_gallery_enabled boolean NOT NULL DEFAULT true;
ALTER TABLE public.connect_media ADD COLUMN v151_gallery_checked boolean NOT NULL DEFAULT false;
ALTER TABLE public.connect_media ADD COLUMN v151_gallery_destination text;
ALTER TABLE public.connect_v150_albums ADD COLUMN v151_category text CHECK(v151_category IN ('events','teams','league','club'));
CREATE TABLE public.connect_v151_gallery_settings (
 source_key text PRIMARY KEY,
 post_id uuid REFERENCES public.connect_posts(id) ON DELETE CASCADE,
 team_id text REFERENCES public.connect_teams(id) ON DELETE CASCADE,
 title text NOT NULL CHECK(char_length(btrim(title)) BETWEEN 1 AND 120),
 album_year smallint NOT NULL CHECK(album_year BETWEEN 1900 AND 2100),
 category text NOT NULL CHECK(category IN ('events','teams','league','club')),
 cover_media_id uuid REFERENCES public.connect_media(id) ON DELETE SET NULL,
 CHECK(num_nonnulls(post_id,team_id)=1)
);
ALTER TABLE public.connect_v151_gallery_settings ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.connect_v151_gallery_settings FROM PUBLIC,anon,authenticated;
GRANT SELECT,INSERT,UPDATE,DELETE ON public.connect_v151_gallery_settings TO authenticated;
CREATE POLICY v151_gallery_settings_admin ON public.connect_v151_gallery_settings FOR ALL TO authenticated
 USING(public.connect_v2_is_admin()) WITH CHECK(public.connect_v2_is_admin());
CREATE POLICY v151_gallery_settings_read ON public.connect_v151_gallery_settings FOR SELECT TO authenticated
 USING(public.connect_v2_is_approved() AND ((post_id IS NOT NULL AND EXISTS(
 SELECT 1 FROM public.connect_posts p WHERE p.id=post_id AND p.status IN('published','archived') AND p.v151_gallery))
 OR (team_id IS NOT NULL AND EXISTS(SELECT 1 FROM public.connect_teams t WHERE t.id=team_id))));
-- Eligibility is computed at read time. Legacy photos with recorded subjects retain eligibility;
-- zero-subject images require explicit verification. Existing public-photo consent alone is insufficient.
CREATE FUNCTION connect_internal.v151_source_consent(p_media uuid,p_checked boolean) RETURNS boolean
 LANGUAGE sql STABLE SECURITY DEFINER SET search_path='' AS $$
 SELECT public.connect_v2_is_approved() AND
 (p_checked OR EXISTS(SELECT 1 FROM public.connect_v9_media_subjects s WHERE s.media_id=p_media))
 AND NOT EXISTS(SELECT 1 FROM public.connect_v9_media_subjects s
 LEFT JOIN public.connect_profiles p ON p.id=s.profile_id
 LEFT JOIN public.connect_v9_preferences pref ON pref.user_id=p.user_id
 WHERE s.media_id=p_media AND pref.internal_photos IS DISTINCT FROM true)
 $$;
REVOKE ALL ON FUNCTION connect_internal.v151_source_consent(uuid,boolean) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION connect_internal.v151_source_consent(uuid,boolean) TO authenticated;
CREATE FUNCTION public.connect_v151_gallery_ids() RETURNS TABLE(media_id uuid)
 LANGUAGE sql STABLE SECURITY INVOKER SET search_path=''
 BEGIN ATOMIC
 SELECT m.id FROM public.connect_media m
 WHERE m.v151_gallery_enabled AND ((m.v150_album_id IS NOT NULL AND m.v150_ready AND connect_internal.v151_source_consent(m.id,true)) OR (m.v150_album_id IS NULL
 AND m.kind IN('cover','gallery','team_photo')
 AND ((m.post_id IS NOT NULL AND EXISTS(SELECT 1 FROM public.connect_posts p
 WHERE p.id=m.post_id AND p.status IN('published','archived') AND p.v151_gallery))
 OR (m.team_id IS NOT NULL AND m.kind='team_photo'))
 AND connect_internal.v151_source_consent(m.id,m.v151_gallery_checked)));
 END;
REVOKE ALL ON FUNCTION public.connect_v151_gallery_ids() FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.connect_v151_gallery_ids() TO authenticated;
CREATE FUNCTION connect_internal.v151_subject_removed() RETURNS trigger
 LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
 BEGIN
 UPDATE public.connect_media SET v151_gallery_checked=false,v151_gallery_enabled=false
 WHERE id=OLD.media_id AND v150_album_id IS NULL AND (post_id IS NOT NULL OR team_id IS NOT NULL);
 RETURN OLD;
 END $$;
REVOKE ALL ON FUNCTION connect_internal.v151_subject_removed() FROM PUBLIC,anon,authenticated;
CREATE TRIGGER v151_subject_removed AFTER DELETE ON public.connect_v9_media_subjects FOR EACH ROW EXECUTE FUNCTION connect_internal.v151_subject_removed();

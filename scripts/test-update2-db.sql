-- Rollback-only integration test, run as maintenance role.
BEGIN;
SELECT set_config('svhk_test.admin',(SELECT user_id::text FROM public.svhk_accounts WHERE role='admin' AND status='approved' LIMIT 1),true),
set_config('svhk_test.u1',gen_random_uuid()::text,true),set_config('svhk_test.u2',gen_random_uuid()::text,true),
set_config('svhk_test.p1',gen_random_uuid()::text,true),set_config('svhk_test.p2',gen_random_uuid()::text,true),
set_config('svhk_test.t',gen_random_uuid()::text,true),set_config('svhk_test.f',gen_random_uuid()::text,true),
set_config('svhk_test.a',gen_random_uuid()::text,true),set_config('svhk_test.m',gen_random_uuid()::text,true);
INSERT INTO auth.users(id,email,aud,role) VALUES(current_setting('svhk_test.u1')::uuid,'test-'||current_setting('svhk_test.u1')||'@example.invalid','authenticated','authenticated'),(current_setting('svhk_test.u2')::uuid,'test-'||current_setting('svhk_test.u2')||'@example.invalid','authenticated','authenticated');
INSERT INTO public.connect_members(user_id,display_name,status) VALUES(current_setting('svhk_test.u1')::uuid,'Rollback Test 1','approved'),(current_setting('svhk_test.u2')::uuid,'Rollback Test 2','approved');
INSERT INTO public.connect_profiles(id,user_id,display_name) VALUES(current_setting('svhk_test.p1')::uuid,current_setting('svhk_test.u1')::uuid,'Rollback Test 1'),(current_setting('svhk_test.p2')::uuid,current_setting('svhk_test.u2')::uuid,'Rollback Test 2');
INSERT INTO public.connect_trainings(id,hall_id,title,starts_at,ends_at,access_mode) SELECT current_setting('svhk_test.t')::uuid,id,'Rollback test capacity',now()+interval '400 days',now()+interval '400 days 1 hour','all' FROM public.connect_halls WHERE active LIMIT 1;
INSERT INTO public.connect_fields(id,training_id,field_no,capacity,access_mode) VALUES(current_setting('svhk_test.f')::uuid,current_setting('svhk_test.t')::uuid,1,1,'inherit');
SELECT set_config('request.jwt.claim.sub',current_setting('svhk_test.admin'),true);
SET LOCAL ROLE authenticated;
SELECT public.connect_v150_set_permissions(current_setting('svhk_test.p2')::uuid,ARRAY['coach_training','training_templates']);
INSERT INTO public.connect_v150_albums(id,title,album_year) VALUES(current_setting('svhk_test.a')::uuid,'Rollback album',2027);
INSERT INTO public.connect_media(id,bucket_id,object_path,file_name,kind,v150_album_id,v150_ready) VALUES(current_setting('svhk_test.m')::uuid,'connect-private','editorial/gallery/test-'||current_setting('svhk_test.m')||'.jpg','test.jpg','gallery',current_setting('svhk_test.a')::uuid,false);
INSERT INTO public.connect_v9_media_subjects(media_id,profile_id) VALUES(current_setting('svhk_test.m')::uuid,current_setting('svhk_test.p1')::uuid);
INSERT INTO public.connect_v118_training_templates(name,data) VALUES('Rollback template','{}'::jsonb);
SELECT set_config('request.jwt.claim.sub',current_setting('svhk_test.u1'),true);
DO $$ BEGIN
 IF public.connect_v2_is_admin() OR public.connect_v150_can('coach_training') THEN RAISE EXCEPTION 'test member has review rights'; END IF;
 IF EXISTS(SELECT 1 FROM public.connect_v118_training_templates WHERE name='Rollback template') THEN RAISE EXCEPTION 'template privacy failed'; END IF;
 BEGIN PERFORM public.connect_v150_set_permissions(current_setting('svhk_test.p1')::uuid,ARRAY['coach_training']); RAISE EXCEPTION 'unauthorized grant accepted'; EXCEPTION WHEN raise_exception THEN IF SQLERRM <> 'Nur Sektionsleitung' THEN RAISE; END IF; END;
 END $$;
INSERT INTO public.connect_v150_requests(kind,topic,body) VALUES('training','basics','Rollback Test Wunsch'),('feedback','problem','Rollback Test Feedback');
INSERT INTO public.connect_v150_birthdays(profile_id,month,day,visible) VALUES(current_setting('svhk_test.p1')::uuid,2,29,false);
SELECT public.connect_v137_save_days(ARRAY['fr']);
SELECT public.connect_book(current_setting('svhk_test.t')::uuid,'yes',current_setting('svhk_test.f')::uuid);
DO $$ BEGIN IF NOT EXISTS(SELECT 1 FROM public.connect_v150_training_days WHERE profile_id=current_setting('svhk_test.p1')::uuid AND days=ARRAY['fr']) THEN RAISE EXCEPTION 'training days not stored'; END IF; END $$;
SELECT set_config('request.jwt.claim.sub',current_setting('svhk_test.u2'),true);
DO $$ BEGIN
 IF NOT public.connect_v150_can('coach_training') OR public.connect_v150_can('feedback_review') THEN RAISE EXCEPTION 'permissions unexpected'; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.connect_v150_requests WHERE kind='training' AND user_id=current_setting('svhk_test.u1')::uuid) OR EXISTS(SELECT 1 FROM public.connect_v150_requests WHERE kind='feedback' AND user_id=current_setting('svhk_test.u1')::uuid) THEN RAISE EXCEPTION 'request RLS failed'; END IF;
 IF EXISTS(SELECT 1 FROM public.connect_v150_birthdays WHERE profile_id=current_setting('svhk_test.p1')::uuid) THEN RAISE EXCEPTION 'hidden birthday visible'; END IF;
 IF EXISTS(SELECT 1 FROM public.connect_media WHERE id=current_setting('svhk_test.m')::uuid) THEN RAISE EXCEPTION 'pending image visible'; END IF;
 BEGIN PERFORM public.connect_book(current_setting('svhk_test.t')::uuid,'yes',current_setting('svhk_test.f')::uuid); RAISE EXCEPTION 'full booking accepted'; EXCEPTION WHEN raise_exception THEN IF SQLERRM NOT LIKE '%ausgebucht%' THEN RAISE; END IF; END;
 BEGIN PERFORM public.connect_book(current_setting('svhk_test.t')::uuid,'maybe',NULL); RAISE EXCEPTION 'maybe accepted'; EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'Ungültige Rückmeldung' THEN RAISE; END IF; END;
 END $$;
UPDATE public.connect_v150_requests SET status='done',review_note='Rollback reviewed' WHERE kind='training' AND user_id=current_setting('svhk_test.u1')::uuid;
UPDATE public.connect_v118_training_templates SET name='Rollback template edit' WHERE name='Rollback template';
SELECT set_config('request.jwt.claim.sub',current_setting('svhk_test.u1'),true);
UPDATE public.connect_v150_birthdays SET visible=true WHERE profile_id=current_setting('svhk_test.p1')::uuid;
SELECT public.connect_book(current_setting('svhk_test.t')::uuid,'no',NULL);
SELECT public.connect_v9_preferences_save(true,NULL,false);
SELECT set_config('request.jwt.claim.sub',current_setting('svhk_test.admin'),true);
UPDATE public.connect_media SET v150_ready=true WHERE id=current_setting('svhk_test.m')::uuid;
SELECT set_config('request.jwt.claim.sub',current_setting('svhk_test.u2'),true);
SELECT public.connect_book(current_setting('svhk_test.t')::uuid,'yes',current_setting('svhk_test.f')::uuid);
DO $$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM public.connect_v150_birthdays WHERE profile_id=current_setting('svhk_test.p1')::uuid AND visible) THEN RAISE EXCEPTION 'visible birthday missing'; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.connect_media WHERE id=current_setting('svhk_test.m')::uuid) THEN RAISE EXCEPTION 'approved photo not visible'; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.connect_v118_training_templates WHERE name='Rollback template edit') THEN RAISE EXCEPTION 'delegate save failed'; END IF;
 END $$;
SELECT set_config('request.jwt.claim.sub',current_setting('svhk_test.u1'),true);
SELECT public.connect_v9_preferences_save(false,NULL,false);
DO $$ BEGIN IF NOT EXISTS(SELECT 1 FROM public.connect_v150_requests WHERE kind='training' AND user_id=auth.uid() AND status='done') THEN RAISE EXCEPTION 'review status missing'; END IF; END $$;
SELECT set_config('request.jwt.claim.sub',current_setting('svhk_test.u2'),true);
DO $$ BEGIN IF EXISTS(SELECT 1 FROM public.connect_media WHERE id=current_setting('svhk_test.m')::uuid) THEN RAISE EXCEPTION 'revoked photo visible'; END IF; END $$;
SELECT count(*) FROM public.connect_v150_legacy_gallery_ids();
ROLLBACK;

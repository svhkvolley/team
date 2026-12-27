BEGIN;
SELECT set_config('svhk_test.admin',(SELECT user_id::text FROM public.svhk_accounts WHERE role='admin' AND status='approved' LIMIT 1),true),
set_config('svhk_test.member',gen_random_uuid()::text,true),set_config('svhk_test.rene',gen_random_uuid()::text,true),set_config('svhk_test.felix',gen_random_uuid()::text,true),
set_config('svhk_test.pm',gen_random_uuid()::text,true),set_config('svhk_test.pr',gen_random_uuid()::text,true),set_config('svhk_test.pf',gen_random_uuid()::text,true),
set_config('svhk_test.t',gen_random_uuid()::text,true),set_config('svhk_test.fr',gen_random_uuid()::text,true),set_config('svhk_test.ff',gen_random_uuid()::text,true),
set_config('svhk_test.free',gen_random_uuid()::text,true),set_config('svhk_test.post',gen_random_uuid()::text,true),set_config('svhk_test.media',gen_random_uuid()::text,true);
INSERT INTO auth.users(id,email,aud,role)
 SELECT current_setting('svhk_test.'||k)::uuid,'test-'||current_setting('svhk_test.'||k)||'@example.invalid','authenticated','authenticated' FROM unnest(ARRAY['member','rene','felix']) k;
INSERT INTO public.connect_members(user_id,display_name,status)
 SELECT current_setting('svhk_test.'||k)::uuid,'Rollback Test 3 '||k,'approved' FROM unnest(ARRAY['member','rene','felix']) k;
INSERT INTO public.connect_profiles(id,user_id,display_name)
 VALUES(current_setting('svhk_test.pm')::uuid,current_setting('svhk_test.member')::uuid,'Rollback Test Member'),
 (current_setting('svhk_test.pr')::uuid,current_setting('svhk_test.rene')::uuid,'Rollback Test Rene'),
 (current_setting('svhk_test.pf')::uuid,current_setting('svhk_test.felix')::uuid,'Rollback Test Felix');
INSERT INTO public.connect_trainings(id,hall_id,title,starts_at,ends_at,access_mode)
 SELECT current_setting('svhk_test.t')::uuid,id,'Rollback Friday',((date_trunc('week',now() AT TIME ZONE 'Europe/Berlin')+interval '2 weeks 4 days 20 hours') AT TIME ZONE 'Europe/Berlin'),
 ((date_trunc('week',now() AT TIME ZONE 'Europe/Berlin')+interval '2 weeks 4 days 22 hours') AT TIME ZONE 'Europe/Berlin'),'all' FROM public.connect_halls WHERE active LIMIT 1;
INSERT INTO public.connect_fields(id,training_id,field_no,capacity,access_mode,purpose) VALUES
 (current_setting('svhk_test.fr')::uuid,current_setting('svhk_test.t')::uuid,1,12,'inherit','Technik-Basics mit René'),
 (current_setting('svhk_test.ff')::uuid,current_setting('svhk_test.t')::uuid,2,12,'inherit','Technik-Intensiv mit Felix'),
 (current_setting('svhk_test.free')::uuid,current_setting('svhk_test.t')::uuid,3,12,'inherit','Freies Spiel');
SELECT set_config('request.jwt.claim.sub',current_setting('svhk_test.admin'),true);
SET LOCAL ROLE authenticated;
SELECT public.connect_v150_set_permissions(current_setting('svhk_test.pr')::uuid,ARRAY['coach_training']);
SELECT public.connect_v150_set_permissions(current_setting('svhk_test.pf')::uuid,ARRAY['coach_training']);
INSERT INTO public.connect_v151_coaches(topic,profile_id) VALUES('basics',current_setting('svhk_test.pr')::uuid),('intensiv',current_setting('svhk_test.pf')::uuid)
 ON CONFLICT(topic) DO UPDATE SET profile_id=excluded.profile_id;
INSERT INTO public.connect_posts(id,category,title,content,status,visibility) VALUES(current_setting('svhk_test.post')::uuid,'news','Rollback news gallery','Test','published','members');
INSERT INTO public.connect_media(id,bucket_id,object_path,file_name,kind,post_id) VALUES(current_setting('svhk_test.media')::uuid,'connect-private','editorial/cover/test-'||current_setting('svhk_test.media')||'.jpg','test.jpg','cover',current_setting('svhk_test.post')::uuid);
SELECT set_config('request.jwt.claim.sub',current_setting('svhk_test.member'),true);
DO $$ BEGIN
 IF EXISTS(SELECT 1 FROM public.connect_v151_gallery_ids() WHERE media_id=current_setting('svhk_test.media')::uuid) THEN RAISE EXCEPTION 'unverified gallery visible'; END IF;
 IF public.connect_v151_wish_eligible(current_setting('svhk_test.t')::uuid,current_setting('svhk_test.fr')::uuid) THEN RAISE EXCEPTION 'wish allowed before booking'; END IF;
 BEGIN INSERT INTO public.connect_v150_requests(kind,topic,body) VALUES('training','basics','Unscoped wish'); RAISE EXCEPTION 'generic wish accepted'; EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 END $$;
SELECT public.connect_book(current_setting('svhk_test.t')::uuid,'yes',current_setting('svhk_test.free')::uuid);
DO $$ BEGIN
 IF public.connect_v151_wish_eligible(current_setting('svhk_test.t')::uuid,current_setting('svhk_test.free')::uuid) THEN RAISE EXCEPTION 'free play wish allowed'; END IF;
 END $$;
SELECT public.connect_book(current_setting('svhk_test.t')::uuid,'yes',current_setting('svhk_test.fr')::uuid);
INSERT INTO public.connect_v151_wishes(training_id,field_id,body) VALUES(current_setting('svhk_test.t')::uuid,current_setting('svhk_test.fr')::uuid,'Rollback serve wish');
INSERT INTO public.connect_v150_requests(kind,topic,body) VALUES('feedback','problem','Rollback feedback');
SELECT set_config('request.jwt.claim.sub',current_setting('svhk_test.rene'),true);
DO $$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM public.connect_v151_wishes WHERE user_id=current_setting('svhk_test.member')::uuid) THEN RAISE EXCEPTION 'responsible coach cannot see wish'; END IF;
 IF EXISTS(SELECT 1 FROM public.connect_v150_requests WHERE user_id=current_setting('svhk_test.member')::uuid) THEN RAISE EXCEPTION 'coach can see feedback'; END IF;
 END $$;
SELECT set_config('request.jwt.claim.sub',current_setting('svhk_test.felix'),true);
DO $$ BEGIN IF EXISTS(SELECT 1 FROM public.connect_v151_wishes WHERE user_id=current_setting('svhk_test.member')::uuid) THEN RAISE EXCEPTION 'wrong coach sees wish'; END IF; END $$;
SELECT set_config('request.jwt.claim.sub',current_setting('svhk_test.member'),true);
SELECT public.connect_book(current_setting('svhk_test.t')::uuid,'no',NULL);
SELECT set_config('request.jwt.claim.sub',current_setting('svhk_test.rene'),true);
DO $$ BEGIN IF EXISTS(SELECT 1 FROM public.connect_v151_wishes WHERE user_id=current_setting('svhk_test.member')::uuid) THEN RAISE EXCEPTION 'cancelled wish remains visible'; END IF; END $$;
SELECT set_config('request.jwt.claim.sub',current_setting('svhk_test.admin'),true);
UPDATE public.connect_media SET v151_gallery_checked=true WHERE id=current_setting('svhk_test.media')::uuid;
SELECT set_config('request.jwt.claim.sub',current_setting('svhk_test.member'),true);
DO $$ BEGIN IF NOT EXISTS(SELECT 1 FROM public.connect_v151_gallery_ids() WHERE media_id=current_setting('svhk_test.media')::uuid) THEN RAISE EXCEPTION 'verified gallery not visible'; END IF; END $$;
SELECT set_config('request.jwt.claim.sub',current_setting('svhk_test.admin'),true);
INSERT INTO public.connect_v151_gallery_settings(source_key,post_id,title,album_year,category,cover_media_id) VALUES('post|'||current_setting('svhk_test.post'),current_setting('svhk_test.post')::uuid,'Rollback album',2027,'club',current_setting('svhk_test.media')::uuid);
UPDATE public.connect_posts SET v151_gallery=false WHERE id=current_setting('svhk_test.post')::uuid;
SELECT set_config('request.jwt.claim.sub',current_setting('svhk_test.member'),true);
DO $$ BEGIN IF EXISTS(SELECT 1 FROM public.connect_v151_gallery_ids() WHERE media_id=current_setting('svhk_test.media')::uuid) THEN RAISE EXCEPTION 'excluded gallery visible'; END IF; IF EXISTS(SELECT 1 FROM public.connect_v151_gallery_settings WHERE post_id=current_setting('svhk_test.post')::uuid) THEN RAISE EXCEPTION 'disabled source metadata visible'; END IF; END $$;
RESET ROLE;
ROLLBACK;
SELECT 'PASS: scoped Friday wishes, no-team open booking, cancellation, gallery consent, disabled source, metadata access' AS result;

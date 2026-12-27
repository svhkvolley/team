-- V12.12: only named polls with visible results expose voter profile and choice, never free-text or user IDs to members. Existing eligibility, grants, results and anonymous handling stay intact.
CREATE OR REPLACE FUNCTION public.connect_v102_polls()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE me uuid:=auth.uid(); adm boolean:=public.connect_v2_is_admin(); result jsonb;
BEGIN
 IF me IS NULL OR NOT (adm OR public.connect_v2_is_approved()) THEN RAISE EXCEPTION 'Kein Zugang'; END IF;
 SELECT coalesce(jsonb_agg(z ORDER BY z->>'created_at' DESC),'[]'::jsonb) INTO result FROM (
 SELECT (to_jsonb(q)-'member_ids'-'team_ids') || CASE WHEN adm THEN jsonb_build_object('member_ids',q.member_ids,'team_ids',q.team_ids) ELSE '{}'::jsonb END || jsonb_build_object(
 'eligible',connect_internal.v102_eligible(q,me), 'ended',q.closed OR coalesce(q.closes_at<=now(),false),
 'mine',(SELECT jsonb_build_object('choices',a.choices,'answer',a.answer) FROM connect_internal.v102_answers a WHERE a.poll_id=q.id AND a.user_id=me),
 'can_results',adm OR q.result_mode='always' OR q.result_mode='after_vote' AND EXISTS(SELECT 1 FROM connect_internal.v102_answers a WHERE a.poll_id=q.id AND a.user_id=me) OR q.result_mode='closed' AND (q.closed OR coalesce(q.closes_at<=now(),false)),
 'count',CASE WHEN adm OR q.result_mode='always' OR q.result_mode='after_vote' AND EXISTS(SELECT 1 FROM connect_internal.v102_answers a WHERE a.poll_id=q.id AND a.user_id=me) OR q.result_mode='closed' AND (q.closed OR coalesce(q.closes_at<=now(),false)) THEN (SELECT count(*) FROM connect_internal.v102_answers a WHERE a.poll_id=q.id) ELSE NULL END,
 'totals',CASE WHEN adm OR q.result_mode='always' OR q.result_mode='after_vote' AND EXISTS(SELECT 1 FROM connect_internal.v102_answers a WHERE a.poll_id=q.id AND a.user_id=me) OR q.result_mode='closed' AND (q.closed OR coalesce(q.closes_at<=now(),false)) THEN (SELECT coalesce(jsonb_agg(jsonb_build_object('choice',i,'total',(SELECT count(*) FROM connect_internal.v102_answers a WHERE a.poll_id=q.id AND i=ANY(a.choices)))),'[]'::jsonb) FROM generate_subscripts(q.options,1) i) ELSE NULL END,
 'named_voters',CASE WHEN NOT q.anonymous AND (adm OR q.result_mode='always' OR q.result_mode='after_vote' AND EXISTS(SELECT 1 FROM connect_internal.v102_answers a WHERE a.poll_id=q.id AND a.user_id=me) OR q.result_mode='closed' AND (q.closed OR coalesce(q.closes_at<=now(),false))) THEN (SELECT coalesce(jsonb_agg(jsonb_build_object('profile_id',p.id,'display_name',p.display_name,'choices',a.choices) ORDER BY p.display_name,p.id),'[]'::jsonb) FROM connect_internal.v102_answers a JOIN public.connect_profiles p ON p.user_id=a.user_id WHERE a.poll_id=q.id) ELSE NULL END,
 'responses',CASE WHEN adm THEN (SELECT coalesce(jsonb_agg(jsonb_build_object('choices',a.choices,'answer',a.answer) || CASE WHEN NOT q.anonymous THEN jsonb_build_object('user_id',a.user_id) ELSE '{}'::jsonb END ORDER BY CASE WHEN q.anonymous THEN md5(a.user_id::text||q.id::text) ELSE a.user_id::text END),'[]'::jsonb) FROM connect_internal.v102_answers a WHERE a.poll_id=q.id) ELSE NULL END
 ) AS z FROM connect_internal.v102_polls q WHERE adm OR connect_internal.v102_eligible(q,me)) s;
 RETURN result;
END; $function$;

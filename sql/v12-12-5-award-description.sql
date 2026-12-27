-- Keep the existing winner selection and authorization unchanged.
-- "Manuell auswählen" is the candidate-list UI option, not the award's description.
CREATE OR REPLACE FUNCTION public.connect_v9_publish_winner(p_election uuid, p_candidate uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE e public.connect_v9_elections%ROWTYPE; n bigint; best bigint;
BEGIN
 IF NOT public.connect_v2_is_admin() THEN RAISE EXCEPTION 'Nur Sektionsleitung'; END IF;
 SELECT * INTO e FROM public.connect_v9_elections WHERE id=p_election FOR UPDATE;
 IF NOT FOUND OR (NOT e.closed AND e.closes_at>now()) THEN RAISE EXCEPTION 'Abstimmung noch nicht beendet'; END IF;
 SELECT count(*) INTO n FROM public.connect_v9_ballots WHERE election_id=p_election AND candidate_id=p_candidate;
 SELECT max(c) INTO best FROM (SELECT count(*) AS c FROM public.connect_v9_ballots WHERE election_id=p_election GROUP BY candidate_id) x;
 IF n=0 OR n IS DISTINCT FROM best THEN RAISE EXCEPTION 'Bitte einen stimmenstärksten Kandidaten wählen'; END IF;
 INSERT INTO public.connect_awards_v7(profile_id,title,description,awarded_on,is_public,v9_category_id,v9_election_id)
 VALUES(p_candidate,e.title,'Von den Wahlberechtigten gewählt.'||CASE WHEN btrim(e.source_label) IN ('','Manuell auswählen') THEN '' ELSE ' '||e.source_label END,CURRENT_DATE,false,e.category_id,e.id);
END; $function$;

-- Fix only the exact automatically generated text; preserve custom descriptions.
UPDATE public.connect_awards_v7
SET description='Von den Wahlberechtigten gewählt.'
WHERE description='Von den Wahlberechtigten gewählt. Manuell auswählen';

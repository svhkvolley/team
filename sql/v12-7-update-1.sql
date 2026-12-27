-- Update 1: use existing authenticated admin RLS for batch operations.
CREATE OR REPLACE FUNCTION public.connect_v148_manage_trainings(
 p_ids uuid[], p_action text, p_reason text DEFAULT '', p_title text DEFAULT NULL, p_notes text DEFAULT NULL
) RETURNS integer LANGUAGE plpgsql SECURITY INVOKER SET search_path = '' AS $$
DECLARE n integer; locked integer; 
BEGIN
 IF auth.uid() IS NULL OR NOT public.connect_v2_is_admin() THEN RAISE EXCEPTION 'Nur Sektionsleitung'; END IF;
 IF p_action NOT IN ('cancel','restore','edit','delete') OR p_action IS NULL THEN RAISE EXCEPTION 'Ungültige Aktion'; END IF;
 IF coalesce(cardinality(p_ids),0) NOT BETWEEN 1 AND 500 OR array_position(p_ids,NULL::uuid) IS NOT NULL THEN RAISE EXCEPTION 'Bitte 1 bis 500 Termine auswählen'; END IF;
 SELECT count(DISTINCT id) INTO n FROM unnest(p_ids) AS ids(id);
 IF n<>cardinality(p_ids) THEN RAISE EXCEPTION 'Doppelte Termine'; END IF;
 PERFORM 1 FROM public.connect_trainings WHERE id=ANY(p_ids) ORDER BY id FOR UPDATE;
 GET DIAGNOSTICS locked=ROW_COUNT;
 IF locked<>n THEN RAISE EXCEPTION 'Mindestens ein Termin fehlt. Bitte aktualisieren.'; END IF;
 IF p_action IN ('cancel','restore') AND EXISTS(SELECT 1 FROM public.connect_trainings WHERE id=ANY(p_ids) AND starts_at<=clock_timestamp()) THEN RAISE EXCEPTION 'Nur zukünftige Termine absagen oder wieder öffnen'; END IF;
 IF p_action='cancel' THEN
   IF char_length(btrim(coalesce(p_reason,''))) NOT BETWEEN 1 AND 500 THEN RAISE EXCEPTION 'Bitte Absagegrund angeben (max. 500 Zeichen)'; END IF;
   UPDATE public.connect_trainings SET cancelled=true,cancel_reason=btrim(p_reason) WHERE id=ANY(p_ids);
 ELSIF p_action='restore' THEN
   UPDATE public.connect_trainings SET cancelled=false,cancel_reason=NULL WHERE id=ANY(p_ids);
 ELSIF p_action='edit' THEN
   IF (p_title IS NULL AND p_notes IS NULL) OR (p_title IS NOT NULL AND char_length(btrim(p_title)) NOT BETWEEN 1 AND 120) OR (p_notes IS NOT NULL AND char_length(p_notes)>500) THEN RAISE EXCEPTION 'Ungültige Trainingsangaben'; END IF;
   UPDATE public.connect_trainings SET title=coalesce(p_title,title),notes=coalesce(p_notes,notes) WHERE id=ANY(p_ids);
 ELSE
   DELETE FROM public.connect_trainings WHERE id=ANY(p_ids);
 END IF;
 GET DIAGNOSTICS locked=ROW_COUNT;
 IF locked<>n THEN RAISE EXCEPTION 'Änderung nicht vollständig; nichts gespeichert'; END IF;
 RETURN locked;
END;
$$;
REVOKE ALL ON FUNCTION public.connect_v148_manage_trainings(uuid[],text,text,text,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.connect_v148_manage_trainings(uuid[],text,text,text,text) TO authenticated;
-- Preserve the existing notification handler, adding the cancellation reason to its existing message.
CREATE OR REPLACE FUNCTION connect_internal.notification_event()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
a record;
event_name text;
event_title text;
event_body text;
source uuid;
default_enabled boolean := true;
BEGIN
IF TG_TABLE_NAME = 'connect_members' THEN

IF TG_OP = 'INSERT' THEN
event_name := 'registration';
event_title := 'Neue Registrierung';
event_body := 'Ein Mitglied hat einen Zugang beantragt.';
source := NEW.user_id;
ELSIF TG_OP = 'UPDATE' THEN
IF NEW.status = 'approved'
AND OLD.status IS DISTINCT FROM NEW.status
THEN
PERFORM connect_internal.notify(
NEW.user_id,
'approved',
'Willkommen beim SVHK!',
'Dein Mitgliederzugang wurde freigeschaltet.',
NEW.user_id
);
END IF;
RETURN NEW;
END IF;

ELSIF TG_TABLE_NAME = 'connect_inquiries' THEN
event_name := 'inquiry';
event_title := 'Neue Mitmachen-Anfrage';
event_body := 'Eine neue Probetrainingsanfrage ist eingegangen.';
source := NEW.id;

ELSIF TG_TABLE_NAME = 'connect_comments' THEN
event_name := 'comment';
event_title := 'Neuer Kommentar';
event_body := 'Unter einem Beitrag wurde kommentiert.';
source := NEW.post_id;

ELSIF TG_TABLE_NAME = 'connect_event_rsvps' THEN
IF TG_OP = 'UPDATE' THEN
IF OLD.status = NEW.status THEN
RETURN NEW;
END IF;
END IF;

event_name := 'event_rsvp';
event_title := 'Event-Rückmeldung';
event_body := 'Eine Teilnahme wurde aktualisiert.';
source := NEW.post_id;
default_enabled := false;

ELSIF TG_TABLE_NAME = 'connect_booking_history' THEN

IF NEW.old_status = 'waiting'
AND NEW.new_status = 'yes'
THEN
PERFORM connect_internal.notify(
NEW.user_id,
'waiting_promoted',
'Du bist dabei!',
'Du bist von der Warteliste nachgerückt.',
NEW.training_id
);
END IF;

event_name := 'training_rsvp';
event_title := 'Trainingsrückmeldung';
event_body := 'Eine Trainingsanmeldung wurde aktualisiert.';
source := NEW.training_id;
default_enabled := false;

ELSIF TG_TABLE_NAME = 'connect_trainings' THEN

IF NEW.cancelled AND NOT OLD.cancelled THEN
FOR a IN
SELECT b.user_id
FROM public.connect_bookings b
JOIN public.connect_members m
ON m.user_id = b.user_id
WHERE b.training_id = NEW.id
AND b.status IN ('yes', 'waiting', 'maybe')
AND m.status = 'approved'
LOOP
PERFORM connect_internal.notify(
a.user_id,
'training_cancelled',
'Training abgesagt',
left(NEW.title || ' · ' || to_char(NEW.starts_at AT TIME ZONE 'Europe/Berlin','DD.MM.YYYY HH24:MI') || ' Uhr. Grund: ' || coalesce(nullif(btrim(NEW.cancel_reason),''),nullif(btrim(NEW.notes),''),'Organisatorische Gründe'), 1000),
NEW.id
);
END LOOP;
END IF;

RETURN NEW;
END IF;

IF event_name IS NOT NULL THEN
FOR a IN
SELECT user_id
FROM public.svhk_accounts
WHERE role = 'admin'
AND status = 'approved'
LOOP
PERFORM connect_internal.notify(
a.user_id,
event_name,
event_title,
event_body,
source,
default_enabled
);
END LOOP;
END IF;

RETURN NEW;
END;
$function$
;


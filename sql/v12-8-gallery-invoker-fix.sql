CREATE OR REPLACE FUNCTION public.connect_v150_legacy_gallery_ids()
 RETURNS TABLE(media_id uuid) LANGUAGE sql STABLE SECURITY INVOKER SET search_path='' BEGIN ATOMIC
 SELECT m.id FROM public.connect_media m
 WHERE m.v150_album_id IS NULL AND (m.kind IN ('gallery','cover','team_photo'))
 AND ((m.post_id IS NOT NULL AND EXISTS(SELECT 1 FROM public.connect_posts p
 WHERE p.id=m.post_id AND p.status IN('published','archived') AND (p.category='event' OR p.v9_kind='review')))
 OR (m.team_id IS NOT NULL AND m.kind='team_photo'))
 AND connect_internal.v150_legacy_photo_consent(m.id);
 END;
REVOKE ALL ON FUNCTION public.connect_v150_legacy_gallery_ids() FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.connect_v150_legacy_gallery_ids() TO authenticated;

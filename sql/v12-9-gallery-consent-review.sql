ALTER TABLE public.connect_media ADD COLUMN v151_gallery_review_required boolean NOT NULL DEFAULT false;
CREATE OR REPLACE FUNCTION public.connect_v151_gallery_ids() RETURNS TABLE(media_id uuid)
 LANGUAGE sql STABLE SECURITY INVOKER SET search_path=''
 BEGIN ATOMIC
 SELECT m.id FROM public.connect_media m
 WHERE m.v151_gallery_enabled AND NOT m.v151_gallery_review_required AND ((m.v150_album_id IS NOT NULL AND m.v150_ready AND connect_internal.v151_source_consent(m.id,true)) OR (m.v150_album_id IS NULL
 AND m.kind IN('cover','gallery','team_photo')
 AND ((m.post_id IS NOT NULL AND EXISTS(SELECT 1 FROM public.connect_posts p
 WHERE p.id=m.post_id AND p.status IN('published','archived') AND p.v151_gallery))
 OR (m.team_id IS NOT NULL AND m.kind='team_photo'))
 AND connect_internal.v151_source_consent(m.id,m.v151_gallery_checked)));
 END;
REVOKE ALL ON FUNCTION public.connect_v151_gallery_ids() FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.connect_v151_gallery_ids() TO authenticated;
CREATE OR REPLACE FUNCTION connect_internal.v151_subject_removed() RETURNS trigger
 LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
 BEGIN
 UPDATE public.connect_media SET v151_gallery_checked=false,v151_gallery_enabled=false,v151_gallery_review_required=true
 WHERE id=OLD.media_id AND v150_album_id IS NULL AND (post_id IS NOT NULL OR team_id IS NOT NULL);
 RETURN OLD;
 END $$;
REVOKE ALL ON FUNCTION connect_internal.v151_subject_removed() FROM PUBLIC,anon,authenticated;

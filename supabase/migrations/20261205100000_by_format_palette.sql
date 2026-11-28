-- «حسب النمط»: each palette names a mode's colours by the mode's key, so the
-- old top-ten mode's colours move to its new key by_format.
update public.theme_palettes
   set colors = jsonb_set(colors #- '{modes,top_ten}', '{modes,by_format}', colors -> 'modes' -> 'top_ten')
 where colors -> 'modes' ? 'top_ten'
   and not colors -> 'modes' ? 'by_format';

-- Kutir Jyot: allow SDN login to save letter draft details (data.ltr).
-- Only change in ben_guard: key 'ltr' is added; it stays editable, all other filled cells stay locked.
CREATE OR REPLACE FUNCTION public.ben_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  rel_keys text[] := array['eurja','doc_status','doc_letter_no','doc_letter_date','arrears','arrears_amt','mobile','gamtal','survey_cat','ht','lt','tc','ts','feeder','fdr_cat','rel_date','meter','consumer','rep_month','remark','updated','ltr'];
  k text;
begin
  if not public.is_division() then
    if (old.data - rel_keys) is distinct from (new.data - rel_keys)
       or new.sdn is distinct from old.sdn or new.letter_id is distinct from old.letter_id
       or new.deleted is distinct from old.deleted or new.n is distinct from old.n then
      raise exception 'SDN login can change only Release Connection fields';
    end if;
    foreach k in array rel_keys loop
      continue when k in ('updated','ltr');
      if coalesce(old.data->>k,'') <> '' and (new.data->k) is distinct from (old.data->k) then
        raise exception 'Filled cell "%" is locked for SDN login. Contact Division for correction.', k;
      end if;
    end loop;
  end if;
  new.updated_at := now();
  new.updated_by := auth.uid();
  insert into public.audit_log(user_id,office,tbl,row_id,old_data,new_data)
    values (auth.uid(), public.my_office(), 'beneficiaries', new.id, old.data, new.data);
  return new;
end $function$;

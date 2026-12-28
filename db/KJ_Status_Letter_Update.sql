-- Kutir Jyot, SDN login:
-- 1) Current Status (doc_status) can be changed any time.
-- 2) Letter No. / Date can move to a new letter only when the earlier letter is kept in data.ltr.list.
-- 3) A letter once saved in data.ltr.list cannot be removed, and its no., date and type cannot be changed.
-- All other filled cells stay locked. Division login: no change.
CREATE OR REPLACE FUNCTION public.ben_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  rel_keys text[] := array['eurja','doc_status','doc_letter_no','doc_letter_date','arrears','arrears_amt','mobile','gamtal','survey_cat','ht','lt','tc','ts','feeder','fdr_cat','rel_date','meter','consumer','rep_month','remark','updated','ltr'];
  k text;
  old_list jsonb := case when jsonb_typeof(old.data->'ltr'->'list') = 'array' then old.data->'ltr'->'list' else '[]'::jsonb end;
  new_list jsonb := case when jsonb_typeof(new.data->'ltr'->'list') = 'array' then new.data->'ltr'->'list' else '[]'::jsonb end;
  moved boolean;
begin
  if not public.is_division() then
    if (old.data - rel_keys) is distinct from (new.data - rel_keys)
       or new.sdn is distinct from old.sdn or new.letter_id is distinct from old.letter_id
       or new.deleted is distinct from old.deleted or new.n is distinct from old.n then
      raise exception 'SDN login can change only Release Connection fields';
    end if;
    if exists (
      select 1 from jsonb_array_elements(old_list) o
      where not exists (
        select 1 from jsonb_array_elements(new_list) n
        where n->>'no' = o->>'no'
          and (coalesce(o->>'date','') = '' or n->>'date' = o->>'date')
          and (coalesce(o->>'kind','') = '' or n->>'kind' = o->>'kind'))) then
      raise exception 'A saved letter cannot be removed or changed in SDN login. Refresh the page, or contact Division for correction.';
    end if;
    moved := coalesce(old.data->>'doc_letter_no','') <> ''
      and coalesce(new.data->>'doc_letter_no','') not in ('', old.data->>'doc_letter_no')
      and exists (select 1 from jsonb_array_elements(new_list) n
                  where n->>'no' = new.data->>'doc_letter_no' and n->>'date' = new.data->>'doc_letter_date')
      and exists (select 1 from jsonb_array_elements(new_list) n
                  where n->>'no' = trim(old.data->>'doc_letter_no')
                    and (coalesce(old.data->>'doc_letter_date','') = '' or n->>'date' = old.data->>'doc_letter_date'));
    foreach k in array rel_keys loop
      continue when k in ('updated','ltr','doc_status');
      continue when moved and k in ('doc_letter_no','doc_letter_date');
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

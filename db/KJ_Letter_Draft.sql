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

-- Letters to gram panchayats for lists received without documents (one row per letter and village).
create table if not exists public.gp_letters (
  id text primary key,
  letter_id text not null references public.letters(id),
  sdn text not null,
  village text not null,
  data jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now(),
  updated_by uuid
);
alter table public.gp_letters enable row level security;
revoke all on public.gp_letters from anon;
grant select, insert, update on public.gp_letters to authenticated;
drop policy if exists gp_read on public.gp_letters;
create policy gp_read on public.gp_letters for select to authenticated using (public.is_division() or sdn = public.my_sdn_gu());
drop policy if exists gp_ins on public.gp_letters;
create policy gp_ins on public.gp_letters for insert to authenticated with check (public.is_division() or sdn = public.my_sdn_gu());
drop policy if exists gp_upd on public.gp_letters;
create policy gp_upd on public.gp_letters for update to authenticated using (public.is_division() or sdn = public.my_sdn_gu()) with check (public.is_division() or sdn = public.my_sdn_gu());

-- Outward no. and date, once saved, can be changed only by Division (same rule as the list).
create or replace function public.gp_guard() returns trigger language plpgsql security definer set search_path to 'public' as $function$
begin
  if tg_op = 'UPDATE' and not public.is_division()
     and (new.data->>'no' is distinct from old.data->>'no' or new.data->>'date' is distinct from old.data->>'date'
          or new.letter_id <> old.letter_id or new.village <> old.village) then
    raise exception 'Outward no. and date are locked for SDN login. Contact Division for correction.';
  end if;
  new.updated_at := now();
  new.updated_by := auth.uid();
  return new;
end $function$;
drop trigger if exists gp_guard on public.gp_letters;
create trigger gp_guard before insert or update on public.gp_letters for each row execute function public.gp_guard();
notify pgrst, 'reload schema';

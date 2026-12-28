-- Kutir Jyot: "Guideline & Important notes" section.
-- Division login adds and removes entries and files; SDN logins can only read them.
-- Only new objects: table guidelines, private storage bucket kj-guidelines and its policies. Safe to run again.
-- Other tables and the storage of the other app are not changed.
begin;
create table if not exists public.guidelines (
  id uuid primary key default gen_random_uuid(),
  kind text not null default 'guide' check (kind in ('guide','note')),
  title text not null check (length(trim(title)) between 1 and 200),
  note text not null default '' check (length(note) <= 5000),
  file_path text unique,
  file_name text,
  file_size bigint,
  created_at timestamptz not null default now(),
  created_by uuid default auth.uid(),
  check ((file_path is null) = (file_name is null))
);
alter table public.guidelines enable row level security;
revoke all on public.guidelines from anon, authenticated;
grant select, insert, delete on public.guidelines to authenticated;
-- my_office() is null for logins of the other app, so they cannot read this table.
drop policy if exists gl_read on public.guidelines;
create policy gl_read on public.guidelines for select to authenticated using (public.my_office() is not null);
drop policy if exists gl_ins on public.guidelines;
create policy gl_ins on public.guidelines for insert to authenticated with check (public.is_division());
drop policy if exists gl_del on public.guidelines;
create policy gl_del on public.guidelines for delete to authenticated using (public.is_division());

-- Private bucket, any file type, 50 MB per file.
insert into storage.buckets (id, name, public, file_size_limit)
  values ('kj-guidelines','kj-guidelines',false,52428800) on conflict (id) do nothing;
drop policy if exists kj_guide_read on storage.objects;
create policy kj_guide_read on storage.objects for select to authenticated using (bucket_id = 'kj-guidelines' and public.my_office() is not null);
drop policy if exists kj_guide_ins on storage.objects;
create policy kj_guide_ins on storage.objects for insert to authenticated with check (bucket_id = 'kj-guidelines' and public.is_division());
drop policy if exists kj_guide_del on storage.objects;
create policy kj_guide_del on storage.objects for delete to authenticated using (bucket_id = 'kj-guidelines' and public.is_division());
commit;
notify pgrst, 'reload schema';

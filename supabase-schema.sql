-- SiGinjal | Supabase schema
-- Jalankan di Supabase Dashboard > SQL Editor sebagai project owner.
-- Aturan ini mengasumsikan akun nakes diberi role dan assignment oleh administrator.

create extension if not exists pgcrypto;

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text not null default 'Pengguna',
  age integer check (age is null or (age >= 0 and age <= 120)),
  gender text,
  medical_record_number text,
  care_status text not null default 'Belum ditentukan',
  dry_weight_kg numeric(6,2),
  fluid_limit_ml integer,
  address text,
  role text not null default 'patient' check (role in ('patient','family','nakes','admin')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create unique index if not exists profiles_medical_record_number_unique
  on public.profiles(medical_record_number)
  where medical_record_number is not null and medical_record_number <> '';

create table if not exists public.patient_care_team (
  id uuid primary key default gen_random_uuid(),
  patient_id uuid not null references public.profiles(id) on delete cascade,
  professional_id uuid not null references public.profiles(id) on delete cascade,
  active boolean not null default true,
  assigned_at timestamptz not null default now(),
  unique(patient_id, professional_id)
);

create table if not exists public.patient_links (
  id uuid primary key default gen_random_uuid(),
  patient_id uuid not null references public.profiles(id) on delete cascade,
  viewer_id uuid not null references public.profiles(id) on delete cascade,
  relationship text not null default 'Keluarga',
  status text not null default 'pending' check (status in ('pending','active','revoked')),
  created_at timestamptz not null default now(),
  unique(patient_id, viewer_id)
);

create table if not exists public.daily_entries (
  id uuid primary key default gen_random_uuid(),
  patient_id uuid not null references public.profiles(id) on delete cascade,
  entry_date date not null,
  scores jsonb not null default '{}'::jsonb,
  flags text[] not null default '{}'::text[],
  checks text[] not null default '{}'::text[],
  dialysis_status text,
  swelling_level text,
  weight_kg numeric(6,2),
  fluid_ml integer,
  sleep_hours numeric(4,1),
  complaint text not null default '',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique(patient_id, entry_date)
);

create table if not exists public.visit_records (
  id text primary key default gen_random_uuid()::text,
  patient_id uuid not null references public.profiles(id) on delete cascade,
  visit_type text not null,
  visit_date date not null,
  visit_time time,
  status text not null default 'Terjadwal' check (status in ('Terjadwal','Selesai','Dibatalkan')),
  location text not null default '',
  nakes_name text not null default '',
  preparation jsonb not null default '{"done":0,"total":4}'::jsonb,
  note text not null default '',
  vitals jsonb not null default '{}'::jsonb,
  result text not null default '',
  followup text not null default '',
  created_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.patient_support_notes (
  id uuid primary key default gen_random_uuid(),
  patient_id uuid not null references public.profiles(id) on delete cascade,
  author_id uuid not null references public.profiles(id) on delete cascade,
  section_key text not null check (section_key in ('pendampingan','spiritual','dialisis','akhir')),
  body text not null check (length(trim(body)) > 0 and length(body) <= 5000),
  created_at timestamptz not null default now()
);

create table if not exists public.communication_cards (
  id uuid primary key default gen_random_uuid(),
  patient_id uuid not null references public.profiles(id) on delete cascade,
  created_by uuid not null references public.profiles(id) on delete cascade,
  patient_name text not null default '',
  card_date date not null default current_date,
  main_concern text not null default '',
  questions text not null default '',
  support_needed text not null default '',
  created_at timestamptz not null default now()
);

create table if not exists public.nakes_access_credentials (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  pin_hash text not null,
  updated_at timestamptz not null default now()
);

create table if not exists public.nakes_pin_grants (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  expires_at timestamptz not null,
  verified_at timestamptz not null default now()
);

create index if not exists patient_care_team_professional_idx on public.patient_care_team(professional_id, active);
-- Aturan penugasan 1:1: setiap pasien maksimal memiliki satu nakes aktif,
-- dan setiap nakes maksimal menangani satu pasien aktif.
-- Jika migrasi dijalankan pada database lama, rapikan duplikasi aktif terlebih dahulu.
create unique index if not exists patient_care_team_one_active_nakes_per_patient
  on public.patient_care_team(patient_id) where active = true;
create unique index if not exists patient_care_team_one_active_patient_per_nakes
  on public.patient_care_team(professional_id) where active = true;
create index if not exists patient_links_viewer_idx on public.patient_links(viewer_id, status);
create index if not exists daily_entries_patient_date_idx on public.daily_entries(patient_id, entry_date desc);
create index if not exists visit_records_patient_date_idx on public.visit_records(patient_id, visit_date);
create index if not exists patient_support_notes_patient_date_idx on public.patient_support_notes(patient_id, created_at desc);
create index if not exists communication_cards_patient_date_idx on public.communication_cards(patient_id, card_date desc);

create or replace function public.is_app_admin()
returns boolean language sql stable security definer set search_path = public, auth
as $$ select exists (select 1 from public.profiles p where p.id = auth.uid() and p.role = 'admin') $$;

create or replace function public.is_assigned_nakes(target_patient uuid)
returns boolean language sql stable security definer set search_path = public, auth
as $$ select exists (select 1 from public.patient_care_team t where t.patient_id = target_patient and t.professional_id = auth.uid() and t.active = true) $$;

create or replace function public.is_linked_viewer(target_patient uuid)
returns boolean language sql stable security definer set search_path = public, auth
as $$ select exists (select 1 from public.patient_links l where l.patient_id = target_patient and l.viewer_id = auth.uid() and l.status = 'active') $$;

create or replace function public.can_view_patient(target_patient uuid)
returns boolean language sql stable security definer set search_path = public, auth
as $$ select target_patient = auth.uid() or public.is_app_admin() or public.is_assigned_nakes(target_patient) or public.is_linked_viewer(target_patient) $$;

create or replace function public.has_valid_nakes_pin()
returns boolean language sql stable security definer set search_path = public, auth
as $$
  select exists (
    select 1 from public.nakes_pin_grants g
    where g.user_id = auth.uid() and g.expires_at > now()
  )
$$;

create or replace function public.verify_nakes_pin(p_pin text)
returns boolean language plpgsql security definer set search_path = public, auth, extensions
as $$
declare stored_hash text; user_role text;
begin
  if auth.uid() is null or coalesce(p_pin, '') = '' then return false; end if;
  select role into user_role from public.profiles where id = auth.uid();
  if user_role not in ('nakes','admin') then return false; end if;
  select pin_hash into stored_hash from public.nakes_access_credentials where user_id = auth.uid();
  if stored_hash is null or crypt(p_pin, stored_hash) <> stored_hash then return false; end if;
  insert into public.nakes_pin_grants(user_id, expires_at, verified_at)
  values (auth.uid(), now() + interval '10 minutes', now())
  on conflict (user_id) do update set expires_at = excluded.expires_at, verified_at = excluded.verified_at;
  return true;
end;
$$;
revoke all on function public.verify_nakes_pin(text) from public;
grant execute on function public.verify_nakes_pin(text) to authenticated;

create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public, auth
as $$
begin
  insert into public.profiles(id, full_name, age, gender, medical_record_number, care_status, role)
  values (
    new.id,
    coalesce(nullif(new.raw_user_meta_data->>'full_name',''), 'Pengguna'),
    case when coalesce(new.raw_user_meta_data->>'age','') ~ '^\d+$' then (new.raw_user_meta_data->>'age')::integer else null end,
    nullif(new.raw_user_meta_data->>'gender',''),
    nullif(new.raw_user_meta_data->>'medical_record_number',''),
    coalesce(nullif(new.raw_user_meta_data->>'care_status',''), 'Belum ditentukan'),
    'patient'
  ) on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created_renal_friendly on auth.users;
drop trigger if exists on_auth_user_created_si_ginjal on auth.users;
create trigger on_auth_user_created_si_ginjal
  after insert on auth.users
  for each row execute procedure public.handle_new_user();

create or replace function public.prevent_client_role_change()
returns trigger language plpgsql set search_path = public, auth
as $$
begin
  if auth.uid() is not null and new.role is distinct from old.role then
    raise exception 'Role can only be changed by an administrator';
  end if;
  new.updated_at = now();
  return new;
end;
$$;
drop trigger if exists profiles_guard_role on public.profiles;
create trigger profiles_guard_role before update on public.profiles
  for each row execute procedure public.prevent_client_role_change();

alter table public.profiles enable row level security;
alter table public.patient_care_team enable row level security;
alter table public.patient_links enable row level security;
alter table public.daily_entries enable row level security;
alter table public.visit_records enable row level security;
alter table public.patient_support_notes enable row level security;
alter table public.communication_cards enable row level security;
-- PIN hash dan grant hanya dapat dibaca/ditulis oleh fungsi SECURITY DEFINER.
alter table public.nakes_access_credentials enable row level security;
alter table public.nakes_pin_grants enable row level security;

drop policy if exists profiles_select_scoped on public.profiles;
create policy profiles_select_scoped on public.profiles for select to authenticated
  using (id = auth.uid() or public.is_app_admin() or public.is_assigned_nakes(id) or public.is_linked_viewer(id));
drop policy if exists profiles_update_scoped on public.profiles;
create policy profiles_update_scoped on public.profiles for update to authenticated
  using (id = auth.uid() or public.is_app_admin() or public.is_assigned_nakes(id))
  with check (id = auth.uid() or public.is_app_admin() or public.is_assigned_nakes(id));

-- Penugasan nakes/keluarga hanya dapat dibuat atau diubah oleh admin melalui dashboard/backend tepercaya.
drop policy if exists care_team_select_scoped on public.patient_care_team;
create policy care_team_select_scoped on public.patient_care_team for select to authenticated
  using (professional_id = auth.uid() or patient_id = auth.uid() or public.is_app_admin());
drop policy if exists care_team_admin_insert on public.patient_care_team;
create policy care_team_admin_insert on public.patient_care_team for insert to authenticated with check (public.is_app_admin());
drop policy if exists care_team_admin_update on public.patient_care_team;
create policy care_team_admin_update on public.patient_care_team for update to authenticated using (public.is_app_admin()) with check (public.is_app_admin());
drop policy if exists care_team_admin_delete on public.patient_care_team;
create policy care_team_admin_delete on public.patient_care_team for delete to authenticated using (public.is_app_admin());

drop policy if exists patient_links_select_scoped on public.patient_links;
create policy patient_links_select_scoped on public.patient_links for select to authenticated
  using (viewer_id = auth.uid() or patient_id = auth.uid() or public.is_app_admin());
drop policy if exists patient_links_admin_insert on public.patient_links;
create policy patient_links_admin_insert on public.patient_links for insert to authenticated with check (public.is_app_admin());
drop policy if exists patient_links_admin_update on public.patient_links;
create policy patient_links_admin_update on public.patient_links for update to authenticated using (public.is_app_admin()) with check (public.is_app_admin());
drop policy if exists patient_links_admin_delete on public.patient_links;
create policy patient_links_admin_delete on public.patient_links for delete to authenticated using (public.is_app_admin());

drop policy if exists daily_entries_select_scoped on public.daily_entries;
create policy daily_entries_select_scoped on public.daily_entries for select to authenticated using (public.can_view_patient(patient_id));
drop policy if exists daily_entries_insert_owner on public.daily_entries;
create policy daily_entries_insert_owner on public.daily_entries for insert to authenticated with check (patient_id = auth.uid());
drop policy if exists daily_entries_update_owner on public.daily_entries;
create policy daily_entries_update_owner on public.daily_entries for update to authenticated using (patient_id = auth.uid()) with check (patient_id = auth.uid());
drop policy if exists daily_entries_delete_owner on public.daily_entries;
create policy daily_entries_delete_owner on public.daily_entries for delete to authenticated using (patient_id = auth.uid() or public.is_app_admin());

drop policy if exists support_notes_select_scoped on public.patient_support_notes;
create policy support_notes_select_scoped on public.patient_support_notes for select to authenticated
  using (public.can_view_patient(patient_id));
drop policy if exists support_notes_insert_linked on public.patient_support_notes;
create policy support_notes_insert_linked on public.patient_support_notes for insert to authenticated
  with check (author_id = auth.uid() and (patient_id = auth.uid() or public.is_assigned_nakes(patient_id) or public.is_linked_viewer(patient_id) or public.is_app_admin()));
drop policy if exists support_notes_delete_own on public.patient_support_notes;
create policy support_notes_delete_own on public.patient_support_notes for delete to authenticated
  using (author_id = auth.uid() or public.is_app_admin());

drop policy if exists communication_cards_select_scoped on public.communication_cards;
create policy communication_cards_select_scoped on public.communication_cards for select to authenticated
  using (public.can_view_patient(patient_id));
drop policy if exists communication_cards_insert_linked on public.communication_cards;
create policy communication_cards_insert_linked on public.communication_cards for insert to authenticated
  with check (created_by = auth.uid() and (patient_id = auth.uid() or public.is_assigned_nakes(patient_id) or public.is_linked_viewer(patient_id) or public.is_app_admin()));
drop policy if exists communication_cards_delete_own on public.communication_cards;
create policy communication_cards_delete_own on public.communication_cards for delete to authenticated
  using (created_by = auth.uid() or public.is_app_admin());

drop policy if exists visits_select_scoped on public.visit_records;
create policy visits_select_scoped on public.visit_records for select to authenticated using (public.can_view_patient(patient_id));
drop policy if exists visits_insert_nakes on public.visit_records;
create policy visits_insert_nakes on public.visit_records for insert to authenticated with check (public.has_valid_nakes_pin() and (public.is_assigned_nakes(patient_id) or public.is_app_admin()));
drop policy if exists visits_update_nakes on public.visit_records;
create policy visits_update_nakes on public.visit_records for update to authenticated using (public.has_valid_nakes_pin() and (public.is_assigned_nakes(patient_id) or public.is_app_admin())) with check (public.has_valid_nakes_pin() and (public.is_assigned_nakes(patient_id) or public.is_app_admin()));
drop policy if exists visits_delete_nakes on public.visit_records;
create policy visits_delete_nakes on public.visit_records for delete to authenticated using (public.has_valid_nakes_pin() and (public.is_assigned_nakes(patient_id) or public.is_app_admin()));

-- Optional: allow the project API role to use these tables; RLS policies still gate every row.
grant usage on schema public to authenticated;
grant select, update on public.profiles to authenticated;
grant select, insert, update, delete on public.patient_care_team to authenticated;
grant select, insert, update, delete on public.patient_links to authenticated;
grant select, insert, update, delete on public.daily_entries to authenticated;
grant select, insert, update, delete on public.visit_records to authenticated;
grant select, insert, delete on public.patient_support_notes to authenticated;
grant select, insert, delete on public.communication_cards to authenticated;

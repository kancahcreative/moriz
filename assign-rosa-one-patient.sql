-- SiGinjal: tetapkan Rosa Rahmania sebagai nakes untuk tepat satu pasien.
-- Jalankan setelah akun ROSA dan pasien sudah ada di Supabase Authentication > Users.
-- Ganti dua email di bawah. Login tetap menggunakan email dan password Supabase Auth.

begin;
do $$
declare
  v_nakes_email text := lower(trim('ROSA_EMAIL_GANTI'));
  v_patient_email text := lower(trim('EMAIL_PASIEN_GANTI'));
  v_nakes_id uuid;
  v_patient_id uuid;
  v_patient_role text;
begin
  select id into v_nakes_id from auth.users where lower(email) = v_nakes_email;
  if v_nakes_id is null then
    raise exception 'Akun Rosa tidak ditemukan. Buat akun melalui Authentication > Users terlebih dahulu.';
  end if;

  select id into v_patient_id from auth.users where lower(email) = v_patient_email;
  if v_patient_id is null then
    raise exception 'Akun pasien tidak ditemukan. Daftarkan pasien terlebih dahulu.';
  end if;

  if v_nakes_id = v_patient_id then
    raise exception 'Email nakes dan pasien harus berbeda.';
  end if;

  update public.profiles
     set full_name = 'Rosa Rahmania', role = 'nakes', updated_at = now()
   where id = v_nakes_id;

  select role into v_patient_role from public.profiles where id = v_patient_id;
  if v_patient_role is distinct from 'patient' then
    raise exception 'Akun tujuan bukan berperan sebagai pasien. Periksa profiles.role terlebih dahulu.';
  end if;

  if exists (
    select 1 from public.patient_care_team
     where active = true and professional_id = v_nakes_id and patient_id <> v_patient_id
  ) then
    raise exception 'Rosa sudah memiliki pasien aktif lain. Nonaktifkan penugasan lama secara sengaja sebelum melanjutkan.';
  end if;

  if exists (
    select 1 from public.patient_care_team
     where active = true and patient_id = v_patient_id and professional_id <> v_nakes_id
  ) then
    raise exception 'Pasien ini sudah ditugaskan ke nakes lain. Periksa penugasan lama sebelum melanjutkan.';
  end if;

  insert into public.patient_care_team (patient_id, professional_id, active)
  values (v_patient_id, v_nakes_id, true)
  on conflict (patient_id, professional_id)
  do update set active = true, assigned_at = now();
end $$;
commit;

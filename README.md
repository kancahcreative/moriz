# SiGinjal — Sistem Pendampingan Ginjal

Website ini menggunakan Supabase sebagai sumber data akun, profil pasien, catatan harian, jadwal dan hasil visit, catatan pendampingan, serta kartu komunikasi. Tidak ada akun pasien, nama pasien, hasil visit, atau catatan harian contoh yang dibuat otomatis di browser. Konten edukasi dan label navigasi tetap merupakan konten aplikasi, sedangkan data yang diisi pengguna dibaca/ditulis ke Supabase.

## 1. Siapkan project Supabase

1. Buat project di https://supabase.com/dashboard.
2. Buka **SQL Editor → New query**.
3. Tempel seluruh isi `supabase-schema.sql`, lalu jalankan.
4. Buka **Project Settings / Connect** dan salin **Project URL** serta **Publishable key** (`sb_publishable_...`).
5. Masukkan kedua nilai ke `config.js`:

   ```js
   window.SI_GINJAL_CONFIG = {
     url: "https://PROJECT_REF.supabase.co",
     publishableKey: "sb_publishable_KEY_KAMU"
   };
   ```

6. Sajikan folder ini melalui HTTPS atau server lokal. `config.js` dan Supabase JS SDK harus dapat dimuat.

## 2. Akun dan role

- Pendaftaran dari website membuat akun pasien melalui Supabase Auth. Profil dibuat oleh trigger database.
- Akun nakes dibuat melalui Supabase Auth, lalu administrator mengubah peran dan menetapkan pasien pada tabel `patient_care_team`. Akun admin melihat daftar akun pasien melalui profil di Supabase.
- Akun keluarga harus ditautkan pada pasien melalui `patient_links` setelah persetujuan dan verifikasi.
- Jangan mengubah role melalui UI biasa. Perubahan role hanya dilakukan administrator melalui proses tepercaya.

Contoh SQL untuk menetapkan akun nakes dan menghubungkannya ke pasien (ganti alamat email dengan email akun yang sudah ada):

```sql
update public.profiles p
set role = 'nakes'
from auth.users u
where p.id = u.id and u.email = 'nakes@rumahsakit.id';

insert into public.patient_care_team (patient_id, professional_id, active)
select patient.id, staff.id, true
from public.profiles patient
join auth.users pu on pu.id = patient.id
join public.profiles staff on staff.id = (select id from auth.users where email = 'nakes@rumahsakit.id')
where pu.email = 'pasien@example.com'
on conflict (patient_id, professional_id) do update set active = true;
```

## 3. Buat akun dan tetapkan perawat Rosa Rahmania

Akun bukan diunggah lewat Table Editor. Buat akun melalui **Supabase Dashboard → Authentication → Users → Add user**. Untuk pasien, bisa juga gunakan formulir pendaftaran di website setelah konfigurasi Supabase aktif.

1. Buat akun nakes menggunakan email Rosa yang benar. Isi kata sandi sementara atau gunakan alur undangan yang disediakan dashboard.
2. Buat/daftarkan satu akun pasien.
3. Buka SQL Editor dan gunakan `assign-rosa-one-patient.sql`. Ganti `ROSA_EMAIL_GANTI` dan `EMAIL_PASIEN_GANTI` dengan email yang dipakai saat membuat akun. Nama tampilan nakes akan diatur menjadi **Rosa Rahmania**.
4. Jalankan SQL tersebut. Jika Rosa atau pasien sudah ditugaskan ke akun lain, SQL akan berhenti agar relasi lama tidak diganti diam-diam.

Database menerapkan relasi **1 perawat aktif : 1 pasien aktif**. Sebelum menambah penugasan kedua, penugasan lama harus dinonaktifkan oleh admin terlebih dahulu.

Catatan: login memakai email dan kata sandi Supabase Auth; nama tampilan seperti “Rosa Rahmania” disimpan pada `profiles.full_name`, bukan dijadikan username login.


## 3A. Buat akun Rosa dan satu pasien sekaligus

Untuk membuat akun Supabase Auth tanpa menambah data palsu atau memerlukan akun terlebih dahulu, gunakan `BUAT-AKUN-ROSA-DAN-PASIEN.md` dan `scripts/provision-rosa-patient.mjs`. Script ini meminta email asli Rosa, email pasien, dan nama pasien, kemudian membuat akun bila belum ada dan memasang relasi aktif 1:1. Script memerlukan `SUPABASE_SERVICE_ROLE_KEY` sebagai environment variable lokal; key ini tidak pernah dimasukkan ke website. Jangan kirim atau commit secret key.

## 4. PIN Nakes

PIN diverifikasi oleh fungsi database `verify_nakes_pin`. Simpan hash bcrypt, bukan PIN dalam teks biasa:

```sql
insert into public.nakes_access_credentials (user_id, pin_hash)
select id, crypt('GANTI_DENGAN_PIN_RAHASIA', gen_salt('bf'))
from auth.users where email = 'nakes@rumahsakit.id'
on conflict (user_id) do update
set pin_hash = excluded.pin_hash, updated_at = now();
```

Jangan gunakan PIN contoh atau memasukkan secret key ke browser.

## 5. Sumber data

- Profil dan peran: `profiles` + Supabase Auth.
- Penugasan nakes: `patient_care_team`.
- Relasi keluarga: `patient_links`.
- Catatan harian dan skor ESAS: `daily_entries`.
- Jadwal, hasil pemeriksaan, dan tindak lanjut visit: `visit_records`.
- Catatan pendampingan yang dibuat pengguna: `patient_support_notes`.
- Kartu komunikasi yang tersimpan dan dapat dibuka kembali: `communication_cards`.
- PIN dan grant akses nakes: `nakes_access_credentials` dan `nakes_pin_grants`.

Profil, catatan harian, visit, catatan pendampingan, dan kartu komunikasi dimuat dari Supabase ke cache memori selama sesi berlangsung. Data yang diisi disimpan langsung ke database; tidak menggunakan localStorage sebagai penyimpanan alternatif. Jika konfigurasi Supabase tidak tersedia, pengguna tidak dapat masuk atau menyimpan data.

## 6. Sebelum penggunaan nyata

Uji Row Level Security untuk setiap peran, termasuk pasien, keluarga, nakes, dan admin. Review proses tautan keluarga, akses darurat, audit log, backup, penghapusan/retensi data medis, kebijakan privasi, dan seluruh konten klinis. Jangan gunakan data pasien nyata sebelum pengujian keamanan dan persetujuan pihak klinis selesai.

## Pilihan masuk pasien dan perawat

Halaman awal memiliki dua pilihan: **Masuk sebagai Pasien/Keluarga** dan **Masuk sebagai Perawat**. Pilihan ini memeriksa `profiles.role` dari Supabase setelah autentikasi; hanya mengganti tombol tidak memberikan hak akses. Pendaftaran mandiri hanya membuat akun pasien. Akun perawat harus dibuat melalui Supabase Auth dan perannya `nakes` perlu ditetapkan oleh administrator, kemudian ditautkan ke tepat satu pasien melalui `patient_care_team`. Administrator dapat masuk melalui pilihan Perawat.

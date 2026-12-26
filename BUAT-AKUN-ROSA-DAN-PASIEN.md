# Buat akun Rosa Rahmania + satu pasien di Supabase

File `scripts/provision-rosa-patient.mjs` menyiapkan akun Supabase Auth jika belum ada, memperbarui profil Rosa menjadi `nakes`, membuat/memperbarui profil satu pasien, lalu membuat penugasan aktif satu perawat : satu pasien.

## Yang dibutuhkan
- Node.js 20 atau lebih baru
- Schema terbaru sudah dijalankan di Supabase SQL Editor
- Project URL
- **Secret/service-role key** hanya untuk proses admin lokal ini. Jangan tempel di `config.js`, jangan commit ke Git, dan jangan kirim lewat chat.

## Cara menjalankan di Windows PowerShell
1. Ekstrak folder SiGinjal.
2. Buka PowerShell pada folder itu.
3. Jalankan:

```powershell
npm install
$env:SUPABASE_URL="https://sostxjlxpnkgnzzhzqnq.supabase.co"
$env:SUPABASE_SERVICE_ROLE_KEY="PASTE_SECRET_KEY_DI_TERMINAL_LOKAL"
npm run provision
```

4. Masukkan email Rosa yang benar-benar ia kuasai, email pasien yang benar-benar dikuasai pasien, dan nama/data dasar pasien saat diminta.
5. Script menghasilkan password acak untuk akun yang baru dibuat. Simpan password itu secara aman dan bagikan secara pribadi. Password untuk akun yang sudah ada tidak diubah.
6. Setelah selesai, tutup terminal. Untuk membersihkan variabel dari sesi PowerShell, jalankan:

```powershell
Remove-Item Env:SUPABASE_SERVICE_ROLE_KEY
Remove-Item Env:SUPABASE_URL
```

## Perlindungan
- Script tidak menghapus atau mengalihkan penugasan aktif yang sudah ada. Jika Rosa atau pasien sudah punya pasangan aktif lain, proses berhenti dan meminta admin menyelesaikan penugasan secara eksplisit.
- Script ini memerlukan secret key berhak admin, yang hanya dipakai di komputer lokal. Jangan pernah meletakkannya di frontend atau hosting publik.
- Akun baru dikonfirmasi oleh administrator sehingga dapat login dengan password sementara tanpa bergantung pada email konfirmasi. Pastikan emailnya memang milik pengguna dan bagikan password dengan aman; minta ganti password setelah login.
- Ini hanya menyiapkan akun dan relasi. Sebelum data medis nyata dipakai, uji RLS, PIN Nakes, pemulihan akun, dan seluruh alur akses.

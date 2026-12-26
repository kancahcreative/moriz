import { createClient } from '@supabase/supabase-js';
import { randomBytes } from 'node:crypto';
import readline from 'node:readline/promises';
import { stdin as input, stdout as output } from 'node:process';

const SUPABASE_URL = process.env.SUPABASE_URL || 'https://sostxjlxpnkgnzzhzqnq.supabase.co';
const SERVICE_KEY = process.env.SUPABASE_SERVICE_ROLE_KEY;
if (!SERVICE_KEY) {
  console.error('\nERROR: SUPABASE_SERVICE_ROLE_KEY belum diatur.');
  console.error('Ambil secret/service_role key dari Supabase Dashboard > Project Settings > API Keys.');
  console.error('Simpan hanya sebagai environment variable lokal; jangan masukkan ke website atau kirim ke siapa pun.\n');
  process.exit(1);
}

const supabase = createClient(SUPABASE_URL, SERVICE_KEY, {
  auth: { autoRefreshToken: false, persistSession: false }
});
const rl = readline.createInterface({ input, output });
const ask = async (label) => (await rl.question(label)).trim();
const normalizeEmail = (s) => s.trim().toLowerCase();
const validEmail = (s) => /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(s);
const temporaryPassword = () => `${randomBytes(18).toString('base64url')}aA7!`;

async function findUser(email) {
  let page = 1;
  const perPage = 1000;
  while (true) {
    const { data, error } = await supabase.auth.admin.listUsers({ page, perPage });
    if (error) throw new Error(`Gagal membaca daftar pengguna: ${error.message}`);
    const found = data.users.find((u) => normalizeEmail(u.email || '') === email);
    if (found) return found;
    if (data.users.length < perPage) return null;
    page += 1;
  }
}

async function getOrCreateUser({ email, fullName, role, age, gender, careStatus }) {
  let user = await findUser(email);
  let password = null;
  let created = false;
  if (!user) {
    password = temporaryPassword();
    const { data, error } = await supabase.auth.admin.createUser({
      email,
      password,
      email_confirm: true,
      user_metadata: {
        full_name: fullName,
        ...(age ? { age: String(age) } : {}),
        ...(gender ? { gender } : {}),
        care_status: careStatus || 'Belum ditentukan'
      }
    });
    if (error) throw new Error(`Gagal membuat akun ${email}: ${error.message}`);
    user = data.user;
    created = true;
  }

  const profile = {
    id: user.id,
    full_name: fullName,
    role,
    care_status: careStatus || 'Belum ditentukan',
    updated_at: new Date().toISOString()
  };
  if (age !== null && age !== undefined) profile.age = age;
  if (gender) profile.gender = gender;
  const { error: profileError } = await supabase.from('profiles').upsert(profile, { onConflict: 'id' });
  if (profileError) throw new Error(`Akun ${email} dibuat/ditemukan, tetapi profil gagal diperbarui: ${profileError.message}`);
  return { id: user.id, email, password, created };
}

try {
  console.log('\nSiGinjal — Setup awal akun Rosa Rahmania + satu pasien');
  console.log('Script ini menggunakan akses admin di komputer lokal. Password hanya dibuat untuk akun baru.\n');

  const rosaEmail = normalizeEmail(await ask('Email login Rosa Rahmania (harus email yang dikuasai Rosa): '));
  if (!validEmail(rosaEmail)) throw new Error('Format email Rosa tidak valid.');
  const patientEmail = normalizeEmail(await ask('Email login pasien (harus email yang dikuasai pasien): '));
  if (!validEmail(patientEmail)) throw new Error('Format email pasien tidak valid.');
  if (rosaEmail === patientEmail) throw new Error('Email Rosa dan pasien harus berbeda.');

  const patientName = await ask('Nama lengkap pasien: ');
  if (!patientName) throw new Error('Nama pasien wajib diisi.');
  const ageInput = await ask('Usia pasien (boleh dikosongkan): ');
  let age = null;
  if (ageInput) {
    age = Number(ageInput);
    if (!Number.isInteger(age) || age < 0 || age > 120) throw new Error('Usia harus berupa angka 0–120.');
  }
  const genderInput = (await ask('Jenis kelamin pasien (Perempuan/Laki-laki, boleh kosong): ')).trim();
  const careStatusInput = (await ask('Status perawatan (Hemodialisa/CAPD/Tanpa cuci darah/Belum ditentukan): ')).trim();
  const careStatus = ['Hemodialisa', 'CAPD', 'Tanpa cuci darah', 'Belum ditentukan'].includes(careStatusInput)
    ? careStatusInput
    : 'Belum ditentukan';

  console.log('\nMemeriksa dan menyiapkan akun...');
  const rosa = await getOrCreateUser({
    email: rosaEmail, fullName: 'Rosa Rahmania', role: 'nakes', careStatus: 'Belum ditentukan'
  });
  const patient = await getOrCreateUser({
    email: patientEmail, fullName: patientName, role: 'patient', age,
    gender: genderInput || null, careStatus
  });

  const { data: current, error: assignmentsError } = await supabase
    .from('patient_care_team')
    .select('id, patient_id, professional_id, active')
    .eq('active', true)
    .or(`professional_id.eq.${rosa.id},patient_id.eq.${patient.id}`);
  if (assignmentsError) throw new Error(`Gagal memeriksa penugasan: ${assignmentsError.message}`);

  const conflict = (current || []).find((row) =>
    !((row.professional_id === rosa.id) && (row.patient_id === patient.id))
  );
  if (conflict) {
    throw new Error('Penugasan tidak dibuat: Rosa atau pasien sudah memiliki pasangan aktif lain. Periksa patient_care_team di Supabase sebelum menjalankan ulang.');
  }

  const existingPair = (current || []).find((row) => row.professional_id === rosa.id && row.patient_id === patient.id);
  if (existingPair) {
    const { error } = await supabase.from('patient_care_team').update({ active: true, assigned_at: new Date().toISOString() }).eq('id', existingPair.id);
    if (error) throw new Error(`Gagal mengaktifkan penugasan: ${error.message}`);
  } else {
    const { error } = await supabase.from('patient_care_team').insert({ patient_id: patient.id, professional_id: rosa.id, active: true });
    if (error) throw new Error(`Gagal membuat penugasan 1:1: ${error.message}`);
  }

  console.log('\nBERHASIL: akun dan penugasan telah dibuat/diperiksa di Supabase.');
  console.log(`Nakes : Rosa Rahmania (${rosa.email})${rosa.created ? ' — AKUN BARU' : ' — akun sudah ada; password tidak diubah'}`);
  console.log(`Pasien: ${patientName} (${patient.email})${patient.created ? ' — AKUN BARU' : ' — akun sudah ada; password tidak diubah'}`);
  console.log('Relasi : 1 nakes aktif ↔ 1 pasien aktif.');
  if (rosa.password || patient.password) {
    console.log('\nSIMPAN PASSWORD SEMENTARA INI SEKARANG. Password tidak dikirim melalui email:');
    if (rosa.password) console.log(`Rosa   : ${rosa.password}`);
    if (patient.password) console.log(`Pasien : ${patient.password}`);
    console.log('Bagikan secara pribadi dan minta masing-masing pengguna mengganti password setelah login.');
  }
  console.log('\nJika website sudah terbuka, logout/login ulang agar role dan penugasan terbaru dimuat.');
} catch (err) {
  console.error(`\nGAGAL: ${err?.message || err}`);
  process.exitCode = 1;
} finally {
  rl.close();
}

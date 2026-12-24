# SMART PKL — Sistem Monitoring Praktik Kerja Lapangan

Aplikasi monitoring Praktik Kerja Lapangan (PKL) berbasis **Flutter** (Android & Web PWA) dan **Supabase** (PostgreSQL, Auth, Storage, RLS, & RPC).

## Struktur Folder
- `frontend/` — Kode aplikasi Flutter (Android & Web PWA)
- `supabase/` — Skema basis data PostgreSQL, kebijakan *Row Level Security* (RLS), Storage, dan fungsi RPC

## Progres Pengembangan
### Iterasi 1 — Fondasi dan Presensi
- Login multiperan (`admin`, `student`, `teacher`, `field_supervisor`) & manajemen profil / ubah password
- Master data (Siswa, Guru Pembimbing, Mitra DU/DI, Periode PKL) dan Penempatan PKL
- Pengaturan titik lokasi *geofencing* 50 meter dan jadwal kerja DU/DI
- Presensi masuk (*check-in*) dan pulang (*check-out*) dengan validasi *Haversine* 50 meter, swafoto wajib, status terlambat, dan riwayat presensi harian
- Skema basis data (9 entitas inti) dan kebijakan *Row Level Security* (RLS) dasar di Supabase

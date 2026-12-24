-- ============================================================================
-- ITERASI 1: Fondasi dan Presensi (9 Entitas Inti)
-- Tabel: users, students, teachers, field_supervisors, periods, locations,
--        location_field_supervisor, placements, attendances
-- ============================================================================

-- 1. Core users profile table linked to auth.users
create table if not exists public.users (
  id bigserial primary key,
  auth_id uuid unique references auth.users(id) on delete cascade,
  name text not null,
  username text not null unique,
  email text,
  role text not null check (role in ('admin', 'student', 'teacher', 'field_supervisor')),
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- 2. Role detail tables
create table if not exists public.students (
  id bigserial primary key,
  user_id bigint not null unique references public.users(id) on delete cascade,
  nis text unique,
  name text not null,
  class text,
  major text,
  phone text,
  address text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.teachers (
  id bigserial primary key,
  user_id bigint not null unique references public.users(id) on delete cascade,
  teacher_code text unique,
  name text not null,
  phone text,
  school_name text default 'SMKN 2 Bandar Lampung',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.field_supervisors (
  id bigserial primary key,
  user_id bigint not null unique references public.users(id) on delete cascade,
  name text not null,
  phone text,
  organization text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- 3. Periods & Locations (Geofencing 50m & Jadwal Kerja)
create table if not exists public.periods (
  id bigserial primary key,
  name text not null,
  start_date date not null,
  end_date date not null,
  status text not null default 'inactive' check (status in ('active', 'inactive')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.locations (
  id bigserial primary key,
  name text not null,
  address text,
  latitude numeric(10, 7),
  longitude numeric(10, 7),
  radius integer not null default 50,
  check_in_time text not null default '08:00',
  check_out_time text not null default '16:00',
  work_days text not null default 'monday_friday',
  status text not null default 'active' check (status in ('active', 'inactive')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.location_field_supervisor (
  id bigserial primary key,
  location_id bigint not null references public.locations(id) on delete cascade,
  field_supervisor_id bigint not null references public.field_supervisors(id) on delete cascade,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (location_id, field_supervisor_id)
);

-- 4. Placements (Penempatan Siswa PKL)
create table if not exists public.placements (
  id bigserial primary key,
  student_id bigint not null references public.students(id) on delete cascade,
  location_id bigint not null references public.locations(id) on delete cascade,
  period_id bigint references public.periods(id) on delete set null,
  teacher_id bigint references public.teachers(id) on delete set null,
  field_supervisor_id bigint references public.field_supervisors(id) on delete set null,
  start_date date,
  end_date date,
  status text not null default 'active' check (status in ('active', 'inactive')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- 5. Attendances (Presensi Masuk/Pulang Geofencing & Swafoto)
create table if not exists public.attendances (
  id bigserial primary key,
  placement_id bigint not null references public.placements(id) on delete cascade,
  attendance_date date not null,
  check_in_at timestamptz,
  check_in_latitude numeric(10, 7),
  check_in_longitude numeric(10, 7),
  check_in_accuracy numeric(8, 2),
  check_in_distance numeric(8, 2),
  check_in_location_status text,
  check_in_photo_path text,
  check_out_at timestamptz,
  check_out_latitude numeric(10, 7),
  check_out_longitude numeric(10, 7),
  check_out_accuracy numeric(8, 2),
  check_out_distance numeric(8, 2),
  check_out_location_status text,
  check_out_photo_path text,
  status text not null default 'present' check (status in ('present', 'late', 'excused', 'absent')),
  late_minutes integer not null default 0,
  notes text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (placement_id, attendance_date)
);

-- Indexes for query performance (Iterasi 1)
create index if not exists idx_placements_student on public.placements(student_id);
create index if not exists idx_placements_teacher on public.placements(teacher_id);
create index if not exists idx_placements_supervisor on public.placements(field_supervisor_id);
create index if not exists idx_placements_location on public.placements(location_id);
create index if not exists idx_attendances_placement_date on public.attendances(placement_id, attendance_date desc);

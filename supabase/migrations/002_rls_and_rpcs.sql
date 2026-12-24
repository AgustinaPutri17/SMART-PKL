-- ============================================================================
-- ITERASI 1: Row Level Security (RLS) Dasar, Storage, & RPC Geofencing 50m
-- ============================================================================

create or replace function public.current_app_user_id()
returns bigint
language sql
stable
security definer
set search_path = public
as $$
  select id from public.users where auth_id = (select auth.uid()) limit 1;
$$;

create or replace function public.current_app_role()
returns text
language sql
stable
security definer
set search_path = public
as $$
  select role from public.users where auth_id = (select auth.uid()) limit 1;
$$;

-- Enable RLS on Iterasi 1 tables
alter table public.users enable row level security;
alter table public.students enable row level security;
alter table public.teachers enable row level security;
alter table public.field_supervisors enable row level security;
alter table public.periods enable row level security;
alter table public.locations enable row level security;
alter table public.location_field_supervisor enable row level security;
alter table public.placements enable row level security;
alter table public.attendances enable row level security;

-- Base RLS Policies
create policy "users_select_authenticated" on public.users
for select to authenticated using (true);
create policy "users_admin_all" on public.users
for all to authenticated
using (public.current_app_role() = 'admin')
with check (public.current_app_role() = 'admin');

create policy "students_select_authenticated" on public.students
for select to authenticated using (true);
create policy "students_admin_all" on public.students
for all to authenticated
using (public.current_app_role() = 'admin')
with check (public.current_app_role() = 'admin');

create policy "teachers_select_authenticated" on public.teachers
for select to authenticated using (true);
create policy "teachers_admin_all" on public.teachers
for all to authenticated
using (public.current_app_role() = 'admin')
with check (public.current_app_role() = 'admin');

create policy "field_supervisors_select_authenticated" on public.field_supervisors
for select to authenticated using (true);
create policy "field_supervisors_admin_all" on public.field_supervisors
for all to authenticated
using (public.current_app_role() = 'admin')
with check (public.current_app_role() = 'admin');

create policy "periods_select_authenticated" on public.periods
for select to authenticated using (true);
create policy "periods_admin_all" on public.periods
for all to authenticated
using (public.current_app_role() = 'admin')
with check (public.current_app_role() = 'admin');

create policy "locations_select_authenticated" on public.locations
for select to authenticated using (true);
create policy "locations_admin_supervisor_all" on public.locations
for all to authenticated
using (public.current_app_role() in ('admin', 'field_supervisor'))
with check (public.current_app_role() in ('admin', 'field_supervisor'));

create policy "loc_sup_select_authenticated" on public.location_field_supervisor
for select to authenticated using (true);
create policy "loc_sup_admin_supervisor_all" on public.location_field_supervisor
for all to authenticated
using (public.current_app_role() in ('admin', 'field_supervisor'))
with check (public.current_app_role() in ('admin', 'field_supervisor'));

create policy "placements_select_authenticated" on public.placements
for select to authenticated using (true);
create policy "placements_admin_all" on public.placements
for all to authenticated
using (public.current_app_role() = 'admin')
with check (public.current_app_role() = 'admin');

create policy "attendances_select_authenticated" on public.attendances
for select to authenticated using (true);
create policy "attendances_write_roles" on public.attendances
for all to authenticated
using (public.current_app_role() in ('admin', 'student', 'field_supervisor'))
with check (public.current_app_role() in ('admin', 'student', 'field_supervisor'));

-- Storage bucket for attendance selfies & files
insert into storage.buckets (id, name, public)
values ('pkl-files', 'pkl-files', true)
on conflict (id) do nothing;

create policy "pkl_files_public_read" on storage.objects
for select to public using (bucket_id = 'pkl-files');
create policy "pkl_files_auth_insert" on storage.objects
for insert to authenticated with check (bucket_id = 'pkl-files');
create policy "pkl_files_auth_update" on storage.objects
for update to authenticated using (bucket_id = 'pkl-files') with check (bucket_id = 'pkl-files');
create policy "pkl_files_auth_delete" on storage.objects
for delete to authenticated using (bucket_id = 'pkl-files');

-- Server-side WIB Check-In / Check-Out RPCs with 50m Haversine validation
create or replace function public.haversine_meters(
  lat1 double precision, lon1 double precision,
  lat2 double precision, lon2 double precision
)
returns double precision
language sql
immutable
as $$
  select 6371000.0 * 2.0 * asin(sqrt(
    power(sin(radians((lat2 - lat1) / 2.0)), 2) +
    cos(radians(lat1)) * cos(radians(lat2)) *
    power(sin(radians((lon2 - lon1) / 2.0)), 2)
  ));
$$;

create or replace function public.student_check_in(
  p_placement_id bigint,
  p_latitude double precision,
  p_longitude double precision,
  p_accuracy double precision,
  p_photo_path text
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_loc record;
  v_dist double precision;
  v_radius int;
  v_wib_now timestamp;
  v_today date;
  v_limit_time timestamp;
  v_late_minutes int := 0;
  v_status text := 'present';
  v_att record;
begin
  select l.latitude, l.longitude, coalesce(l.radius, 50) as radius, coalesce(l.check_in_time, '08:00') as check_in_time
  into v_loc
  from public.placements p
  join public.locations l on l.id = p.location_id
  where p.id = p_placement_id;

  if v_loc is null then
    return jsonb_build_object('success', false, 'message', 'Penempatan atau lokasi DU/DI tidak ditemukan.');
  end if;

  if v_loc.latitude is null or v_loc.longitude is null then
    return jsonb_build_object('success', false, 'message', 'Koordinat kantor DU/DI belum diatur.');
  end if;

  v_radius := least(coalesce(v_loc.radius, 50), 50);
  v_dist := public.haversine_meters(p_latitude, p_longitude, v_loc.latitude::double precision, v_loc.longitude::double precision);

  if v_dist > v_radius then
    return jsonb_build_object('success', false, 'message', 'Anda berada di luar radius ' || v_radius || 'm (' || round(v_dist::numeric, 1) || 'm).');
  end if;

  v_wib_now := (now() at time zone 'Asia/Jakarta');
  v_today := v_wib_now::date;
  v_limit_time := (v_today::text || ' ' || v_loc.check_in_time || ':00')::timestamp;

  if v_wib_now > v_limit_time then
    v_status := 'late';
    v_late_minutes := greatest(1, floor(extract(epoch from (v_wib_now - v_limit_time)) / 60)::int);
  end if;

  insert into public.attendances (
    placement_id, attendance_date, check_in_at,
    check_in_latitude, check_in_longitude, check_in_accuracy, check_in_distance,
    check_in_location_status, check_in_photo_path, status, late_minutes, updated_at
  ) values (
    p_placement_id, v_today, now(),
    p_latitude, p_longitude, p_accuracy, round(v_dist::numeric, 2),
    'inside', p_photo_path, v_status, v_late_minutes, now()
  )
  on conflict (placement_id, attendance_date) do update set
    check_in_at = coalesce(public.attendances.check_in_at, now()),
    check_in_latitude = excluded.check_in_latitude,
    check_in_longitude = excluded.check_in_longitude,
    check_in_accuracy = excluded.check_in_accuracy,
    check_in_distance = excluded.check_in_distance,
    check_in_location_status = 'inside',
    check_in_photo_path = excluded.check_in_photo_path,
    status = v_status,
    late_minutes = v_late_minutes,
    updated_at = now()
  returning * into v_att;

  return jsonb_build_object('success', true, 'message', 'Check-in berhasil.', 'data', to_jsonb(v_att));
end;
$$;

create or replace function public.student_check_out(
  p_placement_id bigint,
  p_latitude double precision,
  p_longitude double precision,
  p_accuracy double precision,
  p_photo_path text
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_loc record;
  v_dist double precision;
  v_radius int;
  v_wib_now timestamp;
  v_today date;
  v_out_time timestamp;
  v_att record;
begin
  select l.latitude, l.longitude, coalesce(l.radius, 50) as radius, coalesce(l.check_out_time, '16:00') as check_out_time
  into v_loc
  from public.placements p
  join public.locations l on l.id = p.location_id
  where p.id = p_placement_id;

  if v_loc is null then
    return jsonb_build_object('success', false, 'message', 'Penempatan tidak ditemukan.');
  end if;

  v_wib_now := (now() at time zone 'Asia/Jakarta');
  v_today := v_wib_now::date;
  v_out_time := (v_today::text || ' ' || v_loc.check_out_time || ':00')::timestamp;

  if v_wib_now < v_out_time then
    return jsonb_build_object('success', false, 'message', 'Belum waktunya absen pulang (mulai ' || v_loc.check_out_time || ' WIB).');
  end if;

  v_radius := least(coalesce(v_loc.radius, 50), 50);
  v_dist := public.haversine_meters(p_latitude, p_longitude, v_loc.latitude::double precision, v_loc.longitude::double precision);

  if v_dist > v_radius then
    return jsonb_build_object('success', false, 'message', 'Anda berada di luar radius ' || v_radius || 'm.');
  end if;

  update public.attendances set
    check_out_at = now(),
    check_out_latitude = p_latitude,
    check_out_longitude = p_longitude,
    check_out_accuracy = p_accuracy,
    check_out_distance = round(v_dist::numeric, 2),
    check_out_location_status = 'inside',
    check_out_photo_path = p_photo_path,
    updated_at = now()
  where placement_id = p_placement_id and attendance_date = v_today
  returning * into v_att;

  if v_att is null then
    return jsonb_build_object('success', false, 'message', 'Anda belum melakukan presensi masuk hari ini.');
  end if;

  return jsonb_build_object('success', true, 'message', 'Check-out berhasil.', 'data', to_jsonb(v_att));
end;
$$;

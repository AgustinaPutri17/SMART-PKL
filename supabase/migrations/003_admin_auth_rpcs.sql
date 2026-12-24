-- ============================================================================
-- ITERASI 1: Admin Account Creation & Password Reset RPCs
-- ============================================================================

create or replace function public.admin_create_user(
  p_name text,
  p_username text,
  p_password text,
  p_role text,
  p_email text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public, auth, extensions
as $$
declare
  v_caller_role text;
  v_auth_id uuid;
  v_email text;
  v_user record;
begin
  select role into v_caller_role from public.users where auth_id = (select auth.uid()) limit 1;
  if v_caller_role is distinct from 'admin' then
    return jsonb_build_object('success', false, 'message', 'Hanya admin yang dapat membuat akun.');
  end if;

  if exists (select 1 from public.users where lower(username) = lower(trim(p_username))) then
    return jsonb_build_object('success', false, 'message', 'Username sudah digunakan.');
  end if;

  v_email := coalesce(nullif(trim(p_email), ''), lower(trim(p_username)) || '@smartpkl.local');
  v_auth_id := gen_random_uuid();

  insert into auth.users (
    instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
    raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
    confirmation_token, email_change, email_change_token_new, recovery_token
  ) values (
    '00000000-0000-0000-0000-000000000000', v_auth_id, 'authenticated', 'authenticated',
    v_email, crypt(p_password, gen_salt('bf')), now(),
    '{"provider":"email","providers":["email"]}', jsonb_build_object('name', p_name),
    now(), now(), '', '', '', ''
  );

  insert into public.users (auth_id, name, username, email, role, is_active)
  values (v_auth_id, p_name, trim(p_username), v_email, p_role, true)
  returning * into v_user;

  return jsonb_build_object('success', true, 'data', to_jsonb(v_user));
end;
$$;

create or replace function public.admin_reset_password(
  p_user_id bigint,
  p_new_password text
)
returns jsonb
language plpgsql
security definer
set search_path = public, auth, extensions
as $$
declare
  v_caller_role text;
  v_auth_id uuid;
begin
  select role into v_caller_role from public.users where auth_id = (select auth.uid()) limit 1;
  if v_caller_role is distinct from 'admin' then
    return jsonb_build_object('success', false, 'message', 'Hanya admin yang dapat mereset password.');
  end if;

  select auth_id into v_auth_id from public.users where id = p_user_id;
  if v_auth_id is null then
    return jsonb_build_object('success', false, 'message', 'Akun pengguna tidak ditemukan.');
  end if;

  update auth.users set encrypted_password = crypt(p_new_password, gen_salt('bf')), updated_at = now()
  where id = v_auth_id;

  return jsonb_build_object('success', true, 'message', 'Password berhasil direset.');
end;
$$;

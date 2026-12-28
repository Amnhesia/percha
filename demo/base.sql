-- Lo mínimo de Supabase que usan las migraciones, para que corran tal cual en el Postgres del navegador (PGlite).
create role anon nologin noinherit;
create role authenticated nologin noinherit;
create role service_role nologin noinherit bypassrls;
grant anon, authenticated, service_role to postgres;
create schema extensions; create schema auth; create schema storage; create schema vault; create schema net; create schema cron;
grant usage on schema public, extensions, auth, storage to anon, authenticated, service_role;
alter default privileges in schema public grant all on tables to anon, authenticated, service_role;
alter default privileges in schema public grant all on sequences to anon, authenticated, service_role;
alter default privileges in schema public grant execute on functions to anon, authenticated, service_role;

-- Cuentas
create table auth.users (id uuid primary key default gen_random_uuid(), email text not null unique, clave text not null, meta jsonb not null default '{}', raw_app_meta_data jsonb not null default '{}', created_at timestamptz not null default now(), last_sign_in_at timestamptz);
create table auth.sesiones (token text primary key, user_id uuid not null references auth.users (id) on delete cascade);
create function auth.jwt() returns jsonb language sql stable as $$ select coalesce(nullif(current_setting('request.jwt.claims', true), ''), '{}')::jsonb $$;
create function auth.uid() returns uuid language sql stable as $$ select nullif(auth.jwt()->>'sub', '')::uuid $$;
create function auth.role() returns text language sql stable as $$ select auth.jwt()->>'role' $$;

-- Archivos: aquí van los permisos; el contenido lo guarda el navegador
create table storage.buckets (id text primary key, name text not null, public boolean default false, file_size_limit bigint, allowed_mime_types text[]);
create table storage.objects (id uuid primary key default gen_random_uuid(), bucket_id text not null references storage.buckets (id), name text not null, owner uuid, metadata jsonb, created_at timestamptz not null default now(), unique (bucket_id, name));
alter table storage.objects enable row level security;
grant all on storage.objects, storage.buckets to anon, authenticated, service_role;

-- La demostración no guarda certificados (ver nucleo.ts); esto solo existe para que las funciones compilen
create table vault.secrets (id uuid primary key default gen_random_uuid(), secret text, name text, description text);
create view vault.decrypted_secrets as select id, name, description, secret as decrypted_secret from vault.secrets;
create function vault.create_secret(s text, n text default null, d text default '') returns uuid language sql as $$ insert into vault.secrets (secret, name, description) values (s, n, d) returning id $$;
create function vault.update_secret(i uuid, s text) returns void language sql as $$ update vault.secrets set secret = s where id = i $$;

-- La tarea que reintenta los envíos la mueve la página mientras está abierta
create function net.http_post(url text, body jsonb default null, timeout_milliseconds int default 5000) returns bigint language sql as $$ select 0::bigint $$;
create function cron.schedule(nombre text, cada text, que text) returns bigint language sql as $$ select 0::bigint $$;
create publication supabase_realtime;

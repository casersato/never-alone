-- =====================================================================
-- Имитация окружения Supabase для локальных тестов и CI.
-- НЕ ЗАПУСКАЙТЕ ЭТОТ ФАЙЛ В НАСТОЯЩЕМ SUPABASE — там всё это уже есть.
-- =====================================================================
do $$
begin
  if not exists (select 1 from pg_roles where rolname = 'anon') then create role anon nologin noinherit; end if;
  if not exists (select 1 from pg_roles where rolname = 'authenticated') then create role authenticated nologin noinherit; end if;
  if not exists (select 1 from pg_roles where rolname = 'service_role') then create role service_role nologin noinherit bypassrls; end if;
  if not exists (select 1 from pg_roles where rolname = 'authenticator') then create role authenticator login noinherit; end if;
end $$;
grant anon, authenticated, service_role to authenticator;

create schema if not exists auth;
create table if not exists auth.users (
  id                 uuid primary key default gen_random_uuid(),
  email              text unique,
  raw_user_meta_data jsonb not null default '{}'::jsonb,
  created_at         timestamptz not null default now()
);
create or replace function auth.uid() returns uuid language sql stable as $$
  select nullif(coalesce(current_setting('request.jwt.claim.sub', true),
                         (nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'sub')), '')::uuid
$$;
grant usage on schema auth to anon, authenticated, service_role;
grant execute on function auth.uid() to anon, authenticated, service_role;

-- Supabase по умолчанию выдаёт широкие права на схему public (миграции их сужают)
grant usage on schema public to anon, authenticated, service_role;
alter default privileges in schema public grant all on tables to anon, authenticated, service_role;
alter default privileges in schema public grant all on functions to anon, authenticated, service_role;
alter default privileges in schema public grant all on sequences to anon, authenticated, service_role;

-- Вспомогательные функции тестов
create schema if not exists tests;
grant usage on schema tests to anon, authenticated;

create or replace function tests.assert(p_cond boolean, p_msg text) returns void language plpgsql as $$
begin
  if p_cond is distinct from true then
    raise exception 'ТЕСТ ПРОВАЛЕН: %', p_msg;
  end if;
  raise notice 'OK  %', p_msg;
end $$;

create or replace function tests.expect_error(p_sql text, p_pattern text, p_msg text) returns void language plpgsql as $$
begin
  begin
    execute p_sql;
  exception when others then
    if sqlerrm ~* p_pattern then
      raise notice 'OK  % → «%»', p_msg, sqlerrm;
      return;
    end if;
    raise exception 'ТЕСТ ПРОВАЛЕН: % — неожиданная ошибка: %', p_msg, sqlerrm;
  end;
  raise exception 'ТЕСТ ПРОВАЛЕН: % — ожидалась ошибка, но её не было', p_msg;
end $$;

grant execute on all functions in schema tests to anon, authenticated;

-- =====================================================================
-- NEVER ALONE — установка базы данных одним файлом.
-- Supabase → SQL Editor → New query → вставьте весь файл → Run.
-- Запускать ОДИН раз на новом проекте. Собрано из supabase/migrations.
-- =====================================================================

-- >>>>> 20261214000100_schema.sql
-- =====================================================================
-- NEVER ALONE — схема базы данных (таблицы, типы, индексы)
-- Миграция 1 из 4. Запускается в Supabase SQL Editor или через supabase db push.
-- =====================================================================

-- gen_random_uuid() встроена в PostgreSQL 13+, расширения не нужны.

-- ---------- Типы ----------
create type public.guild_role     as enum ('leader', 'deputy', 'officer', 'member');
create type public.member_status  as enum ('active', 'suspended', 'excluded');
create type public.request_status as enum ('pending', 'approved', 'rejected', 'cancelled');
create type public.request_kind   as enum ('regular', 'correction');
create type public.period_type    as enum ('week', 'month');
create type public.period_status  as enum ('pending_review', 'finalized');
create type public.reward_type    as enum ('weekly_voucher', 'monthly_voucher');
create type public.reward_status  as enum ('approved', 'issued', 'cancelled');
create type public.profile_status as enum ('pending', 'approved', 'rejected');

-- ---------- Настройки гильдии (одна строка) ----------
create table public.guild_settings (
  id                  smallint primary key default 1 check (id = 1),
  guild_name          text not null default 'NEVER ALONE' check (char_length(btrim(guild_name)) between 1 and 40),
  timezone            text not null default 'Asia/Almaty',
  min_activity_points integer not null default 3000 check (min_activity_points between 0 and 100000000),
  activity_period     public.period_type not null default 'week',
  max_members         integer not null default 55 check (max_members between 1 and 55),
  max_officers        integer not null default 3 check (max_officers between 0 and 3),
  started_on          date not null default ((now() at time zone 'Asia/Almaty')::date),
  updated_at          timestamptz not null default now(),
  updated_by          uuid
);
insert into public.guild_settings (id) values (1);

-- ---------- Учётные записи (заявки на доступ) ----------
create table public.profiles (
  id          uuid primary key references auth.users (id) on delete cascade,
  email       text,
  nickname    text,
  game_id     text,
  status      public.profile_status not null default 'pending',
  created_at  timestamptz not null default now(),
  reviewed_at timestamptz,
  reviewed_by uuid,
  review_note text
);

-- ---------- Участники гильдии ----------
create table public.members (
  id              uuid primary key default gen_random_uuid(),
  nickname        text not null check (char_length(nickname) between 1 and 40),
  game_id         text not null check (game_id ~ '^[0-9]{5,15}$'),
  role            public.guild_role not null default 'member',
  status          public.member_status not null default 'active',
  joined_on       date not null default ((now() at time zone 'Asia/Almaty')::date),
  user_id         uuid references auth.users (id) on delete set null,
  suspended_until date,
  status_reason   text,
  excluded_at     timestamptz,
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now(),
  constraint members_game_id_key unique (game_id),
  constraint members_user_id_key unique (user_id)
);
-- Один лидер и один заместитель среди тех, кто не исключён
create unique index members_one_leader on public.members (role) where role = 'leader' and status <> 'excluded';
create unique index members_one_deputy on public.members (role) where role = 'deputy' and status <> 'excluded';
create index members_status_idx   on public.members (status);
create index members_nick_idx     on public.members (lower(nickname));

-- ---------- Заявки на начисление очков (операции) ----------
create table public.point_requests (
  id                  uuid primary key default gen_random_uuid(),            -- ID операции
  member_id           uuid not null references public.members (id),           -- ID участника
  points              integer not null check (points <> 0 and points between -1000000 and 1000000),
  earned_on           date not null,                                           -- дата начисления
  comment             text check (comment is null or char_length(comment) <= 500),
  kind                public.request_kind not null default 'regular',
  corrects_id         uuid references public.point_requests (id),
  status              public.request_status not null default 'pending',
  submitted_by        uuid not null,                                           -- автор заявки (auth user)
  submitted_by_member uuid references public.members (id),
  submitted_by_name   text not null,
  submitted_at        timestamptz not null default now(),
  reviewed_by         uuid,                                                    -- кто одобрил/отклонил
  reviewed_by_name    text,
  reviewed_at         timestamptz,                                             -- дата одобрения
  review_comment      text,
  client_request_id   uuid,                                                    -- ключ идемпотентности
  constraint point_requests_client_request_key unique (client_request_id),
  constraint point_requests_regular_positive check (kind = 'correction' or points > 0),
  constraint point_requests_correction_link check (kind = 'regular' or corrects_id is not null)
);
create index point_requests_status_idx    on public.point_requests (status, submitted_at desc);
create index point_requests_approved_idx  on public.point_requests (member_id, earned_on) where status = 'approved';
create index point_requests_earned_idx    on public.point_requests (earned_on) where status = 'approved';
create index point_requests_submitter_idx on public.point_requests (submitted_by, submitted_at desc);

-- ---------- Итоги периодов (архив недель и месяцев) ----------
create table public.period_results (
  id               uuid primary key default gen_random_uuid(),
  period_type      public.period_type not null,
  period_start     date not null,
  period_end       date not null,
  status           public.period_status not null default 'pending_review',
  top_points       bigint not null default 0,
  is_tie           boolean not null default false,
  candidate_ids    uuid[] not null default '{}',     -- предварительные победители
  winner_member_id uuid references public.members (id),
  winner_points    bigint,
  no_award         boolean not null default false,
  auto_closed      boolean not null default false,  -- закрыт автоматически (за период не было очков)
  note             text,
  computed_at      timestamptz not null default now(),
  finalized_by     uuid,
  finalized_at     timestamptz,
  constraint period_results_unique unique (period_type, period_start),
  constraint period_results_range check (period_end >= period_start)
);
create index period_results_status_idx on public.period_results (status, period_start desc);

create table public.period_result_entries (
  period_result_id uuid not null references public.period_results (id) on delete cascade,
  member_id        uuid not null references public.members (id),
  nickname         text not null,
  game_id          text not null,
  role             public.guild_role not null,
  member_status    public.member_status not null,
  points           bigint not null,
  place            integer not null,
  primary key (period_result_id, member_id)
);

-- ---------- Награды (ваучеры) ----------
create table public.rewards (
  id               uuid primary key default gen_random_uuid(),
  member_id        uuid not null references public.members (id),
  reward_type      public.reward_type not null,
  period_result_id uuid not null references public.period_results (id),
  period_start     date not null,
  period_end       date not null,
  points           bigint not null,
  status           public.reward_status not null default 'approved',
  approved_by      uuid,
  approved_at      timestamptz not null default now(),
  issued_by        uuid,
  issued_at        timestamptz,
  note             text,
  cancelled_reason text,
  cancelled_at     timestamptz
);
create unique index rewards_one_per_period on public.rewards (period_result_id) where status <> 'cancelled';
create index rewards_member_idx on public.rewards (member_id, approved_at desc);

-- ---------- Журнал действий (аудит) ----------
create table public.audit_log (
  id              bigint generated always as identity primary key,
  created_at      timestamptz not null default now(),
  actor_id        uuid,
  actor_member_id uuid,
  actor_name      text not null,
  action          text not null,
  entity_type     text not null,
  entity_id       text,
  summary         text not null,
  details         jsonb not null default '{}'::jsonb
);
create index audit_log_created_idx on public.audit_log (created_at desc);
create index audit_log_action_idx  on public.audit_log (action, created_at desc);

-- ---------- Уведомления ----------
create table public.notifications (
  id           uuid primary key default gen_random_uuid(),
  recipient_id uuid not null references auth.users (id) on delete cascade,
  type         text not null,
  title        text not null,
  body         text not null,
  data         jsonb not null default '{}'::jsonb,
  created_at   timestamptz not null default now(),
  read_at      timestamptz
);
create index notifications_recipient_idx on public.notifications (recipient_id, created_at desc);

-- ---------- Токены устройств для push (FCM) ----------
create table public.device_tokens (
  token      text primary key,
  user_id    uuid not null references auth.users (id) on delete cascade,
  platform   text not null default 'android',
  updated_at timestamptz not null default now()
);
create index device_tokens_user_idx on public.device_tokens (user_id);

-- >>>>> 20261214000200_internals.sql
-- =====================================================================
-- NEVER ALONE — внутренние функции и триггеры
-- Миграция 2 из 4. Схема private НЕ доступна через API (PostgREST).
-- =====================================================================

create schema if not exists private;
revoke all on schema private from public;

-- ---------- Дата и периоды ----------

-- Текущая дата гильдии в её часовом поясе (Asia/Almaty).
-- never_alone.fake_today учитывается только вне API (локальные тесты), через PostgREST — никогда.
create or replace function private.guild_today()
returns date language plpgsql stable security definer set search_path = public, pg_temp as $$
declare
  v_fake text;
  v_tz   text;
begin
  if session_user <> 'authenticator' then
    v_fake := current_setting('never_alone.fake_today', true);
    if v_fake is not null and v_fake <> '' then
      return v_fake::date;
    end if;
  end if;
  select timezone into v_tz from public.guild_settings where id = 1;
  return (now() at time zone coalesce(v_tz, 'Asia/Almaty'))::date;
end $$;

create or replace function private.week_start(p_date date)
returns date language sql immutable as $$ select date_trunc('week', p_date::timestamp)::date $$;

create or replace function private.month_start(p_date date)
returns date language sql immutable as $$ select date_trunc('month', p_date::timestamp)::date $$;

create or replace function private.period_end(p_type public.period_type, p_start date)
returns date language sql immutable as $$
  select case p_type when 'week' then p_start + 6
                     else (p_start + interval '1 month' - interval '1 day')::date end
$$;

create or replace function private.month_name(p_date date, p_capital boolean)
returns text language sql immutable as $$
  select case when p_capital
    then (array['Январь','Февраль','Март','Апрель','Май','Июнь','Июль','Август','Сентябрь','Октябрь','Ноябрь','Декабрь'])[extract(month from p_date)::int]
    else (array['январь','февраль','март','апрель','май','июнь','июль','август','сентябрь','октябрь','ноябрь','декабрь'])[extract(month from p_date)::int]
  end || ' ' || extract(year from p_date)::int
$$;

-- «Неделя 07.12–13.12.2026» / «Декабрь 2026»
create or replace function private.period_title(p_type public.period_type, p_start date)
returns text language sql stable as $$
  select case p_type
    when 'week' then 'Неделя ' || to_char(p_start, 'DD.MM') || '–' || to_char(p_start + 6, 'DD.MM.YYYY')
    else private.month_name(p_start, true) end
$$;

-- «за неделю 07.12–13.12.2026» / «за декабрь 2026»
create or replace function private.period_acc(p_type public.period_type, p_start date)
returns text language sql stable as $$
  select case p_type
    when 'week' then 'неделю ' || to_char(p_start, 'DD.MM') || '–' || to_char(p_start + 6, 'DD.MM.YYYY')
    else private.month_name(p_start, false) end
$$;

-- ---------- Тексты ----------

create or replace function private.fmt(p_n bigint)
returns text language sql immutable as $$ select replace(to_char(p_n, 'FM999,999,999,990'), ',', ' ') $$;

create or replace function private.points_text(p_n bigint)
returns text language sql immutable as $$
  select private.fmt(p_n) || ' ' || case
    when abs(p_n) % 100 between 11 and 14 then 'очков'
    when abs(p_n) % 10 = 1 then 'очко'
    when abs(p_n) % 10 between 2 and 4 then 'очка'
    else 'очков' end
$$;

create or replace function private.role_label(p_role public.guild_role)
returns text language sql immutable as $$
  select case p_role when 'leader' then 'Лидер' when 'deputy' then 'Заместитель'
                     when 'officer' then 'Офицер' else 'Участник' end
$$;

create or replace function private.status_label(p_status public.request_status)
returns text language sql immutable as $$
  select case p_status when 'pending' then 'на одобрении' when 'approved' then 'одобрена'
                       when 'rejected' then 'отклонена' else 'отменена' end
$$;

create or replace function private.reward_label(p_type public.reward_type)
returns text language sql immutable as $$
  select case p_type when 'weekly_voucher' then 'Недельный ваучер' else 'Месячный ваучер' end
$$;

create or replace function private.clean_text(p_text text, p_max int)
returns text language sql immutable as $$
  select nullif(left(btrim(regexp_replace(coalesce(p_text, ''), '\s+', ' ', 'g')), p_max), '')
$$;

-- ---------- Проверка прав ----------

create or replace function private.require_auth()
returns uuid language plpgsql stable as $$
begin
  if auth.uid() is null then
    raise exception 'Требуется вход в аккаунт' using errcode = '28000';
  end if;
  return auth.uid();
end $$;

-- Привязанный к аккаунту участник (активный или временно заблокированный)
create or replace function private.require_member()
returns public.members language plpgsql stable security definer set search_path = public, pg_temp as $$
declare
  v_m public.members;
begin
  perform private.require_auth();
  select * into v_m from public.members where user_id = auth.uid();
  if not found then
    raise exception 'Нет доступа: аккаунт ещё не подтверждён лидером' using errcode = '42501';
  end if;
  if v_m.status = 'excluded' then
    raise exception 'Нет доступа: вы исключены из гильдии' using errcode = '42501';
  end if;
  return v_m;
end $$;

-- Активный участник с одной из должностей
create or replace function private.require_role(p_roles public.guild_role[])
returns public.members language plpgsql stable security definer set search_path = public, pg_temp as $$
declare
  v_m public.members;
begin
  v_m := private.require_member();
  if v_m.status <> 'active' then
    raise exception 'Ваш аккаунт временно заблокирован' using errcode = '42501';
  end if;
  if not (v_m.role = any (p_roles)) then
    raise exception 'Недостаточно прав для этого действия' using errcode = '42501';
  end if;
  return v_m;
end $$;

-- ---------- Журнал и уведомления ----------

create or replace function private.audit(p_action text, p_entity_type text, p_entity_id text,
                                         p_summary text, p_details jsonb default '{}'::jsonb)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_uid  uuid := auth.uid();
  v_mid  uuid;
  v_name text;
begin
  if v_uid is not null then
    select m.id, m.nickname into v_mid, v_name from public.members m where m.user_id = v_uid;
    if v_name is null then
      select coalesce(p.nickname, p.email) into v_name from public.profiles p where p.id = v_uid;
    end if;
  end if;
  insert into public.audit_log (actor_id, actor_member_id, actor_name, action, entity_type, entity_id, summary, details)
  values (v_uid, v_mid, coalesce(v_name, 'Система'), p_action, p_entity_type, p_entity_id, p_summary,
          coalesce(p_details, '{}'::jsonb));
end $$;

create or replace function private.notify(p_user uuid, p_type text, p_title text, p_body text,
                                          p_data jsonb default '{}'::jsonb)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if p_user is null then
    return;
  end if;
  insert into public.notifications (recipient_id, type, title, body, data)
  values (p_user, p_type, p_title, p_body, coalesce(p_data, '{}'::jsonb));
end $$;

-- Уведомить всех активных участников с указанными должностями (кроме p_except)
create or replace function private.notify_roles(p_roles public.guild_role[], p_type text, p_title text, p_body text,
                                                p_data jsonb default '{}'::jsonb, p_except uuid default null)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
begin
  insert into public.notifications (recipient_id, type, title, body, data)
  select m.user_id, p_type, p_title, p_body, coalesce(p_data, '{}'::jsonb)
  from public.members m
  where m.role = any (p_roles) and m.status = 'active' and m.user_id is not null
    and (p_except is null or m.user_id <> p_except);
end $$;

-- ---------- Триггеры защиты данных ----------

-- Участники: нормализация, лимиты 55 мест / 3 офицера / 1 лидер / 1 заместитель
create or replace function private.members_guard()
returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_max     int;
  v_max_off int;
  v_cnt     int;
begin
  perform pg_advisory_xact_lock(hashtext('never_alone.members'));
  new.nickname   := btrim(regexp_replace(coalesce(new.nickname, ''), '\s+', ' ', 'g'));
  new.game_id    := regexp_replace(coalesce(new.game_id, ''), '\s', '', 'g');
  new.updated_at := now();

  if new.status = 'excluded' then
    new.role := 'member';
    new.excluded_at := coalesce(new.excluded_at, now());
  else
    new.excluded_at := null;
  end if;
  if new.status <> 'suspended' then
    new.suspended_until := null;
  end if;

  select max_members, max_officers into v_max, v_max_off from public.guild_settings where id = 1;

  if new.status <> 'excluded' and (tg_op = 'INSERT' or old.status = 'excluded') then
    select count(*) into v_cnt from public.members where status <> 'excluded' and id <> new.id;
    if v_cnt >= v_max then
      raise exception 'Гильдия заполнена: максимум % участников', v_max;
    end if;
  end if;

  if new.status <> 'excluded' then
    if new.role = 'officer' and (tg_op = 'INSERT' or old.role <> 'officer' or old.status = 'excluded') then
      select count(*) into v_cnt from public.members
      where role = 'officer' and status <> 'excluded' and id <> new.id;
      if v_cnt >= v_max_off then
        raise exception 'Лимит офицеров: максимум %', v_max_off;
      end if;
    end if;
    if new.role = 'leader' and exists (select 1 from public.members
        where role = 'leader' and status <> 'excluded' and id <> new.id) then
      raise exception 'Лидер уже назначен';
    end if;
    if new.role = 'deputy' and exists (select 1 from public.members
        where role = 'deputy' and status <> 'excluded' and id <> new.id) then
      raise exception 'Заместитель уже назначен — сначала смените его должность';
    end if;
  end if;
  return new;
end $$;

create trigger members_guard
  before insert or update on public.members
  for each row execute function private.members_guard();

-- Операции начисления: обработанную операцию нельзя изменить или применить повторно; удалять нельзя
create or replace function private.point_requests_guard()
returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if tg_op = 'DELETE' then
    raise exception 'Операции начисления нельзя удалять';
  end if;
  if old.status <> 'pending' and (
       new.status    is distinct from old.status or
       new.points    is distinct from old.points or
       new.member_id is distinct from old.member_id or
       new.earned_on is distinct from old.earned_on or
       new.kind      is distinct from old.kind) then
    raise exception 'Операция уже обработана (%), изменить или применить её повторно нельзя',
      private.status_label(old.status);
  end if;
  return new;
end $$;

create trigger point_requests_guard
  before update or delete on public.point_requests
  for each row execute function private.point_requests_guard();

-- Журнал аудита: только добавление
create or replace function private.audit_log_immutable()
returns trigger language plpgsql as $$
begin
  raise exception 'Записи журнала аудита нельзя изменять или удалять';
end $$;

create trigger audit_log_no_update
  before update or delete on public.audit_log
  for each row execute function private.audit_log_immutable();
create trigger audit_log_no_truncate
  before truncate on public.audit_log
  for each statement execute function private.audit_log_immutable();

-- ---------- Итоги периодов ----------

-- Пересчитать снимок периода (только для неутверждённых)
create or replace function private.compute_period(p_id uuid)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_r     public.period_results;
  v_top   bigint;
  v_cands uuid[];
begin
  select * into v_r from public.period_results where id = p_id for update;
  if not found then
    raise exception 'Период не найден';
  end if;
  if v_r.status = 'finalized' then
    return;
  end if;

  delete from public.period_result_entries where period_result_id = p_id;

  insert into public.period_result_entries
    (period_result_id, member_id, nickname, game_id, role, member_status, points, place)
  select p_id, x.id, x.nickname, x.game_id, x.role, x.status, x.pts,
         rank() over (order by x.pts desc)
  from (
    select m.id, m.nickname, m.game_id, m.role, m.status, coalesce(s.pts, 0)::bigint as pts
    from public.members m
    left join (
      select pr.member_id, sum(pr.points)::bigint as pts
      from public.point_requests pr
      where pr.status = 'approved' and pr.earned_on between v_r.period_start and v_r.period_end
      group by pr.member_id
    ) s on s.member_id = m.id
    where m.status <> 'excluded' or coalesce(s.pts, 0) <> 0
  ) x;

  -- Претенденты: максимум очков среди не исключённых участников
  select coalesce(max(e.points), 0) into v_top
  from public.period_result_entries e
  where e.period_result_id = p_id and e.member_status <> 'excluded';

  if v_top > 0 then
    select array_agg(e.member_id order by lower(e.nickname)) into v_cands
    from public.period_result_entries e
    where e.period_result_id = p_id and e.member_status <> 'excluded' and e.points = v_top;
  end if;

  update public.period_results
     set top_points    = v_top,
         candidate_ids = coalesce(v_cands, '{}'),
         is_tie        = coalesce(array_length(v_cands, 1), 0) > 1,
         computed_at   = now()
   where id = p_id;
end $$;

-- Уведомление о предварительном победителе
create or replace function private.notify_preliminary(p_id uuid)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_r     public.period_results;
  v_names text;
  v_body  text;
begin
  select * into v_r from public.period_results where id = p_id;
  if v_r.top_points <= 0 then
    return;
  end if;
  select string_agg(e.nickname, ', ' order by lower(e.nickname)) into v_names
  from public.period_result_entries e
  where e.period_result_id = p_id and e.member_id = any (v_r.candidate_ids);

  if v_r.is_tie then
    v_body := format('%s: ничья — %s (по %s). Победителя выбирает лидер.',
                     private.period_title(v_r.period_type, v_r.period_start), v_names, private.points_text(v_r.top_points));
  else
    v_body := format('%s: %s — %s. Нужно утверждение лидера.',
                     private.period_title(v_r.period_type, v_r.period_start), v_names, private.points_text(v_r.top_points));
  end if;
  perform private.notify_roles(array['leader', 'deputy']::public.guild_role[], 'preliminary_winner',
                               'Определён предварительный победитель', v_body, jsonb_build_object('period_id', p_id));
end $$;

-- Создать итоги завершившегося периода (идемпотентно)
create or replace function private.create_period(p_type public.period_type, p_start date)
returns uuid language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_id uuid;
  v_r  public.period_results;
begin
  insert into public.period_results (period_type, period_start, period_end)
  values (p_type, p_start, private.period_end(p_type, p_start))
  on conflict (period_type, period_start) do nothing
  returning id into v_id;
  if v_id is null then
    return null;
  end if;

  perform private.compute_period(v_id);
  select * into v_r from public.period_results where id = v_id;

  if v_r.top_points <= 0 then
    -- Пустой период: закрываем автоматически, без уведомлений
    update public.period_results
       set status = 'finalized', no_award = true, auto_closed = true,
           note = 'За период нет одобренных очков', finalized_at = now()
     where id = v_id;
    return v_id;
  end if;

  perform private.notify_roles(array['leader', 'deputy', 'officer']::public.guild_role[],
    case p_type when 'week' then 'week_closed' else 'month_closed' end,
    case p_type when 'week' then 'Завершилась неделя' else 'Завершился месяц' end,
    private.period_title(p_type, p_start) ||
      case p_type when 'week' then ' завершена.' else ' завершён.' end ||
      ' Итоги сохранены в архиве, следующий период начат с нуля.',
    jsonb_build_object('period_id', v_id));
  perform private.notify_preliminary(v_id);
  perform private.audit('period_closed', 'period', v_id::text,
    'Подведены предварительные итоги: ' || private.period_title(p_type, p_start),
    jsonb_build_object('period_type', p_type, 'period_start', p_start,
                       'top_points', v_r.top_points, 'candidates', v_r.candidate_ids, 'is_tie', v_r.is_tie));
  return v_id;
end $$;

-- Закрыть все завершившиеся недели и месяцы + снять истёкшие блокировки
create or replace function private.close_due_periods()
returns integer language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_today   date := private.guild_today();
  v_first   date;
  v_start   date;
  v_n       int := 0;
  v_id      uuid;
  v_rec     record;
begin
  perform pg_advisory_xact_lock(hashtext('never_alone.periods'));

  for v_rec in
    update public.members
       set status = 'active', status_reason = null
     where status = 'suspended' and suspended_until is not null and suspended_until < v_today
    returning id, nickname
  loop
    perform private.audit('member_unsuspended', 'member', v_rec.id::text,
                          v_rec.nickname || ': срок блокировки истёк, участник снова активен', '{}'::jsonb);
  end loop;

  select least(s.started_on, coalesce((select min(earned_on) from public.point_requests where status = 'approved'), s.started_on))
    into v_first
  from public.guild_settings s where s.id = 1;

  -- Недели (понедельник — воскресенье)
  select coalesce(max(period_start) + 7, private.week_start(v_first)) into v_start
  from public.period_results where period_type = 'week';
  while v_start + 6 < v_today loop
    v_id := private.create_period('week', v_start);
    if v_id is not null then v_n := v_n + 1; end if;
    v_start := v_start + 7;
  end loop;

  -- Календарные месяцы
  select coalesce((max(period_start) + interval '1 month')::date, private.month_start(v_first)) into v_start
  from public.period_results where period_type = 'month';
  while private.period_end('month', v_start) < v_today loop
    v_id := private.create_period('month', v_start);
    if v_id is not null then v_n := v_n + 1; end if;
    v_start := (v_start + interval '1 month')::date;
  end loop;

  return v_n;
end $$;

-- Утверждённые лидером периоды, в которые попадает дата (кроме автоматически закрытых пустых)
create or replace function private.locked_periods_for(p_date date)
returns text language sql stable security definer set search_path = public, pg_temp as $$
  select string_agg(private.period_title(period_type, period_start), ', ' order by period_type)
  from public.period_results
  where status = 'finalized' and not auto_closed and p_date between period_start and period_end
$$;

-- После изменения одобренных очков: переоткрыть пустые автозакрытые периоды и пересчитать открытые
create or replace function private.after_points_change(p_date date)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_id uuid;
begin
  for v_id in
    update public.period_results
       set status = 'pending_review', no_award = false, auto_closed = false,
           note = null, finalized_at = null, finalized_by = null
     where status = 'finalized' and auto_closed and p_date between period_start and period_end
    returning id
  loop
    perform private.compute_period(v_id);
    perform private.notify_preliminary(v_id);
  end loop;

  for v_id in
    select id from public.period_results
    where status = 'pending_review' and p_date between period_start and period_end
  loop
    perform private.compute_period(v_id);
  end loop;
end $$;

-- Внутреннее одобрение заявки (вызывается из API после проверки прав)
create or replace function private.approve_request(p_id uuid, p_force boolean, p_me public.members)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_r      public.point_requests;
  v_t      public.members;
  v_locked text;
begin
  select * into v_r from public.point_requests where id = p_id for update;
  if not found then
    raise exception 'Заявка не найдена';
  end if;
  if v_r.status <> 'pending' then
    raise exception 'Заявка уже обработана (%). Повторное применение невозможно.', private.status_label(v_r.status)
      using hint = 'ALREADY_PROCESSED';
  end if;
  select * into v_t from public.members where id = v_r.member_id;
  if v_t.status = 'excluded' then
    raise exception 'Участник % исключён — заявку можно только отклонить', v_t.nickname;
  end if;
  v_locked := private.locked_periods_for(v_r.earned_on);
  if v_locked is not null and not coalesce(p_force, false) then
    raise exception 'Итоги периода (%) уже утверждены. Очки попадут в общий рейтинг, но архив этого периода не изменится.', v_locked
      using hint = 'PERIOD_FINALIZED';
  end if;

  update public.point_requests
     set status = 'approved', reviewed_by = auth.uid(), reviewed_by_name = p_me.nickname, reviewed_at = now()
   where id = v_r.id
  returning * into v_r;

  perform private.after_points_change(v_r.earned_on);
  perform private.audit('points_approved', 'point_request', v_r.id::text,
    format('Одобрено: %s +%s за %s (заявка: %s)', v_t.nickname, private.fmt(v_r.points),
           to_char(v_r.earned_on, 'DD.MM.YYYY'), v_r.submitted_by_name),
    jsonb_build_object('member_id', v_t.id, 'points', v_r.points, 'earned_on', v_r.earned_on));
  if v_r.submitted_by is distinct from auth.uid() then
    perform private.notify(v_r.submitted_by, 'request_approved', 'Начисление одобрено',
      format('%s: +%s за %s — одобрено лидером.', v_t.nickname, private.points_text(v_r.points),
             to_char(v_r.earned_on, 'DD.MM.YYYY')),
      jsonb_build_object('request_id', v_r.id));
  end if;
  return to_jsonb(v_r) || jsonb_build_object('member_nickname', v_t.nickname);
end $$;

-- ---------- Функции для политик RLS (публичные, только о текущем пользователе) ----------

create or replace function public.is_guild_member()
returns boolean language sql stable security definer set search_path = public, pg_temp as $$
  select exists (select 1 from public.members m where m.user_id = auth.uid() and m.status <> 'excluded')
$$;

create or replace function public.current_guild_role()
returns public.guild_role language sql stable security definer set search_path = public, pg_temp as $$
  select m.role from public.members m where m.user_id = auth.uid() and m.status = 'active'
$$;

create or replace function public.is_leader()
returns boolean language sql stable security definer set search_path = public, pg_temp as $$
  select coalesce(public.current_guild_role() = 'leader', false)
$$;

create or replace function public.can_view_history()
returns boolean language sql stable security definer set search_path = public, pg_temp as $$
  select coalesce(public.current_guild_role() in ('leader', 'deputy'), false)
$$;

-- >>>>> 20261214000300_api.sql
-- =====================================================================
-- NEVER ALONE — API (RPC-функции). Все проверки прав выполняются здесь,
-- на сервере. Приложение не может менять таблицы напрямую.
-- Миграция 3 из 4.
-- =====================================================================

-- =====================================================================
-- РЕГИСТРАЦИЯ И ДОСТУП
-- =====================================================================

-- При регистрации создаётся профиль-заявка; лидер получает уведомление.
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_nick text;
  v_gid  text;
begin
  begin
    v_nick := private.clean_text(new.raw_user_meta_data ->> 'nickname', 40);
    v_gid  := nullif(left(regexp_replace(coalesce(new.raw_user_meta_data ->> 'game_id', ''), '\s', '', 'g'), 20), '');
    insert into public.profiles (id, email, nickname, game_id)
    values (new.id, new.email, v_nick, v_gid)
    on conflict (id) do nothing;
    perform private.notify_roles(array['leader']::public.guild_role[], 'access_request', 'Новая заявка на доступ',
      format('%s (ID %s) зарегистрировался и ждёт подтверждения.', coalesce(v_nick, new.email, 'Новый игрок'), coalesce(v_gid, '—')),
      jsonb_build_object('profile_id', new.id));
  exception when others then
    -- Регистрация никогда не должна падать из-за профиля
    raise warning 'never_alone: profile for % not created: %', new.id, sqlerrm;
  end;
  return new;
end $$;

drop trigger if exists never_alone_on_auth_user_created on auth.users;
create trigger never_alone_on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- Кто я, мой доступ, должность, настройки гильдии
create or replace function public.get_my_context()
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_uid    uuid := private.require_auth();
  v_p      public.profiles;
  v_m      public.members;
  v_s      public.guild_settings;
  v_access text;
begin
  select * into v_p from public.profiles where id = v_uid;
  if not found then
    insert into public.profiles (id, email)
    select u.id, u.email from auth.users u where u.id = v_uid
    on conflict (id) do nothing;
    select * into v_p from public.profiles where id = v_uid;
  end if;
  select * into v_m from public.members where user_id = v_uid;
  select * into v_s from public.guild_settings where id = 1;

  v_access := case
    when v_m.id is null then case when v_p.status = 'rejected' then 'rejected' else 'pending' end
    when v_m.status = 'excluded' then 'excluded'
    when v_m.status = 'suspended' then 'suspended'
    else 'active' end;

  return jsonb_build_object(
    'user_id',    v_uid,
    'profile',    case when v_p.id is null then null else to_jsonb(v_p) end,
    'member',     case when v_m.id is null then null else to_jsonb(v_m) end,
    'access',     v_access,
    'role',       case when v_m.id is not null and v_m.status <> 'excluded' then v_m.role::text end,
    'has_leader', exists (select 1 from public.members where role = 'leader' and status <> 'excluded'),
    'today',      private.guild_today(),
    'settings',   to_jsonb(v_s)
  );
end $$;

-- Первичная настройка: первый пользователь становится лидером (только если лидера ещё нет)
create or replace function public.claim_leadership(p_nickname text, p_game_id text)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_uid  uuid := private.require_auth();
  v_nick text := private.clean_text(p_nickname, 40);
  v_gid  text := regexp_replace(coalesce(p_game_id, ''), '\s', '', 'g');
  v_m    public.members;
begin
  perform pg_advisory_xact_lock(hashtext('never_alone.members'));
  if exists (select 1 from public.members where role = 'leader' and status <> 'excluded') then
    raise exception 'Лидер гильдии уже назначен' using errcode = '42501';
  end if;
  if exists (select 1 from public.members where user_id = v_uid) then
    raise exception 'Ваш аккаунт уже привязан к участнику';
  end if;
  if v_nick is null then raise exception 'Укажите никнейм'; end if;
  if v_gid !~ '^[0-9]{5,15}$' then raise exception 'Игровой ID должен состоять из 5–15 цифр'; end if;

  select * into v_m from public.members where game_id = v_gid for update;
  if found then
    if v_m.user_id is not null then
      raise exception 'Этот игровой ID уже привязан к другому аккаунту';
    end if;
    update public.members
       set role = 'leader', status = 'active', user_id = v_uid, nickname = v_nick, status_reason = null
     where id = v_m.id
    returning * into v_m;
  else
    insert into public.members (nickname, game_id, role, user_id)
    values (v_nick, v_gid, 'leader', v_uid)
    returning * into v_m;
  end if;

  insert into public.profiles (id, nickname, game_id, status, reviewed_at, reviewed_by)
  values (v_uid, v_nick, v_gid, 'approved', now(), v_uid)
  on conflict (id) do update
    set nickname = excluded.nickname, game_id = excluded.game_id,
        status = 'approved', reviewed_at = now(), reviewed_by = v_uid;

  perform private.audit('leader_assigned', 'member', v_m.id::text,
    v_m.nickname || ' стал лидером гильдии (первичная настройка)', jsonb_build_object('game_id', v_m.game_id));
  return to_jsonb(v_m);
end $$;

-- Ожидающий подтверждения игрок может исправить свои данные
create or replace function public.update_my_profile(p_nickname text, p_game_id text)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_uid  uuid := private.require_auth();
  v_nick text := private.clean_text(p_nickname, 40);
  v_gid  text := regexp_replace(coalesce(p_game_id, ''), '\s', '', 'g');
  v_was  public.profile_status;
  v_p    public.profiles;
begin
  if exists (select 1 from public.members where user_id = v_uid) then
    raise exception 'Аккаунт уже подтверждён — данные участника меняет лидер';
  end if;
  if v_nick is null then raise exception 'Укажите никнейм'; end if;
  if v_gid !~ '^[0-9]{5,15}$' then raise exception 'Игровой ID должен состоять из 5–15 цифр'; end if;

  select status into v_was from public.profiles where id = v_uid;
  insert into public.profiles (id, nickname, game_id)
  values (v_uid, v_nick, v_gid)
  on conflict (id) do update
    set nickname = excluded.nickname, game_id = excluded.game_id, status = 'pending', review_note = null
  returning * into v_p;

  if v_was is distinct from 'pending' then
    perform private.notify_roles(array['leader']::public.guild_role[], 'access_request', 'Новая заявка на доступ',
      format('%s (ID %s) отправил заявку на доступ.', v_nick, v_gid), jsonb_build_object('profile_id', v_uid));
  end if;
  return to_jsonb(v_p);
end $$;

-- Лидер: список заявок на доступ (+ подсказка, к какому участнику привязать)
create or replace function public.list_access_requests()
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
begin
  perform private.require_role(array['leader']::public.guild_role[]);
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'profile', to_jsonb(p),
      'suggested_member', (
        select jsonb_build_object('id', m.id, 'nickname', m.nickname, 'game_id', m.game_id, 'role', m.role,
                                  'status', m.status, 'has_account', m.user_id is not null)
        from public.members m where m.game_id = p.game_id)
    ) order by p.created_at)
    from public.profiles p
    where p.status = 'pending' and not exists (select 1 from public.members m where m.user_id = p.id)
  ), '[]'::jsonb);
end $$;

-- Лидер: подтвердить доступ — привязать к существующему участнику или создать нового
create or replace function public.approve_access(p_profile_id uuid, p_member_id uuid default null,
                                                 p_role public.guild_role default null,
                                                 p_nickname text default null, p_game_id text default null)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_me   public.members := private.require_role(array['leader']::public.guild_role[]);
  v_p    public.profiles;
  v_t    public.members;
  v_nick text;
  v_gid  text;
begin
  if p_role = 'leader' then
    raise exception 'Лидер в гильдии один — используйте передачу лидерства';
  end if;
  select * into v_p from public.profiles where id = p_profile_id for update;
  if not found then raise exception 'Заявка на доступ не найдена'; end if;
  if exists (select 1 from public.members where user_id = v_p.id) then
    raise exception 'Этот аккаунт уже привязан к участнику';
  end if;

  if p_member_id is not null then
    select * into v_t from public.members where id = p_member_id for update;
    if not found then raise exception 'Участник не найден'; end if;
    if v_t.user_id is not null then
      raise exception 'К участнику % уже привязан другой аккаунт', v_t.nickname;
    end if;
    if v_t.status = 'excluded' then
      raise exception 'Участник % исключён — сначала верните его в гильдию', v_t.nickname;
    end if;
    update public.members set user_id = v_p.id, role = coalesce(p_role, role)
     where id = v_t.id
    returning * into v_t;
  else
    v_nick := coalesce(private.clean_text(p_nickname, 40), v_p.nickname);
    v_gid  := regexp_replace(coalesce(nullif(btrim(coalesce(p_game_id, '')), ''), v_p.game_id, ''), '\s', '', 'g');
    if v_nick is null then raise exception 'Укажите никнейм'; end if;
    if v_gid !~ '^[0-9]{5,15}$' then raise exception 'Игровой ID должен состоять из 5–15 цифр'; end if;
    select * into v_t from public.members where game_id = v_gid;
    if found then
      raise exception 'Игрок с ID % уже есть в списке (%). Выберите его для привязки.', v_gid, v_t.nickname;
    end if;
    insert into public.members (nickname, game_id, role, user_id)
    values (v_nick, v_gid, coalesce(p_role, 'member'), v_p.id)
    returning * into v_t;
    perform private.audit('member_added', 'member', v_t.id::text,
      format('Добавлен участник %s (ID %s), должность — %s', v_t.nickname, v_t.game_id, private.role_label(v_t.role)),
      jsonb_build_object('role', v_t.role, 'via', 'access_request'));
  end if;

  update public.profiles
     set status = 'approved', reviewed_at = now(), reviewed_by = auth.uid(), review_note = null
   where id = v_p.id;

  perform private.audit('access_approved', 'member', v_t.id::text,
    format('Подтверждён доступ: %s (%s), должность — %s', v_t.nickname, coalesce(v_p.email, '—'), private.role_label(v_t.role)),
    jsonb_build_object('profile_id', v_p.id, 'member_id', v_t.id, 'role', v_t.role));
  perform private.notify(v_p.id, 'access_approved', 'Доступ подтверждён',
    format('Добро пожаловать в %s! Ваша должность: %s.',
           (select guild_name from public.guild_settings where id = 1), private.role_label(v_t.role)),
    jsonb_build_object('member_id', v_t.id));
  return to_jsonb(v_t);
end $$;

create or replace function public.reject_access(p_profile_id uuid, p_reason text default null)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_me public.members := private.require_role(array['leader']::public.guild_role[]);
  v_p  public.profiles;
begin
  select * into v_p from public.profiles where id = p_profile_id for update;
  if not found then raise exception 'Заявка на доступ не найдена'; end if;
  if exists (select 1 from public.members where user_id = v_p.id) then
    raise exception 'Аккаунт уже привязан к участнику';
  end if;
  update public.profiles
     set status = 'rejected', reviewed_at = now(), reviewed_by = auth.uid(), review_note = private.clean_text(p_reason, 300)
   where id = v_p.id;
  perform private.audit('access_rejected', 'profile', v_p.id::text,
    format('Отклонена заявка на доступ: %s', coalesce(v_p.nickname, v_p.email, v_p.id::text)),
    jsonb_build_object('reason', private.clean_text(p_reason, 300)));
  perform private.notify(v_p.id, 'access_rejected', 'Заявка на доступ отклонена',
    coalesce('Причина: ' || private.clean_text(p_reason, 300), 'Обратитесь к лидеру гильдии.'));
end $$;

-- =====================================================================
-- УЧАСТНИКИ
-- =====================================================================

create or replace function public.add_member(p_nickname text, p_game_id text,
                                             p_role public.guild_role default 'member', p_joined_on date default null)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_me   public.members := private.require_role(array['leader']::public.guild_role[]);
  v_nick text := private.clean_text(p_nickname, 40);
  v_gid  text := regexp_replace(coalesce(p_game_id, ''), '\s', '', 'g');
  v_t    public.members;
begin
  if coalesce(p_role, 'member') = 'leader' then
    raise exception 'Лидер в гильдии один — используйте передачу лидерства';
  end if;
  if v_nick is null then raise exception 'Укажите никнейм'; end if;
  if v_gid !~ '^[0-9]{5,15}$' then raise exception 'Игровой ID должен состоять из 5–15 цифр'; end if;
  if p_joined_on is not null and p_joined_on > private.guild_today() then
    raise exception 'Дата вступления не может быть в будущем';
  end if;
  select * into v_t from public.members where game_id = v_gid;
  if found then
    if v_t.status = 'excluded' then
      raise exception 'Игрок с ID % был исключён (%). Используйте «Вернуть в гильдию».', v_gid, v_t.nickname;
    end if;
    raise exception 'Игрок с ID % уже в гильдии: %', v_gid, v_t.nickname;
  end if;
  insert into public.members (nickname, game_id, role, joined_on)
  values (v_nick, v_gid, coalesce(p_role, 'member'), coalesce(p_joined_on, private.guild_today()))
  returning * into v_t;
  perform private.audit('member_added', 'member', v_t.id::text,
    format('Добавлен участник %s (ID %s), должность — %s', v_t.nickname, v_t.game_id, private.role_label(v_t.role)),
    jsonb_build_object('role', v_t.role, 'joined_on', v_t.joined_on));
  return to_jsonb(v_t);
end $$;

create or replace function public.update_member(p_member_id uuid, p_nickname text, p_game_id text,
                                                p_joined_on date default null)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_me      public.members := private.require_role(array['leader']::public.guild_role[]);
  v_nick    text := private.clean_text(p_nickname, 40);
  v_gid     text := regexp_replace(coalesce(p_game_id, ''), '\s', '', 'g');
  v_old     public.members;
  v_t       public.members;
  v_other   public.members;
  v_changes jsonb := '{}'::jsonb;
begin
  select * into v_old from public.members where id = p_member_id for update;
  if not found then raise exception 'Участник не найден'; end if;
  if v_nick is null then raise exception 'Укажите никнейм'; end if;
  if v_gid !~ '^[0-9]{5,15}$' then raise exception 'Игровой ID должен состоять из 5–15 цифр'; end if;
  if p_joined_on is not null and p_joined_on > private.guild_today() then
    raise exception 'Дата вступления не может быть в будущем';
  end if;
  select * into v_other from public.members where game_id = v_gid and id <> v_old.id;
  if found then
    raise exception 'Игровой ID % уже занят: %', v_gid, v_other.nickname;
  end if;

  update public.members
     set nickname = v_nick, game_id = v_gid, joined_on = coalesce(p_joined_on, joined_on)
   where id = v_old.id
  returning * into v_t;

  if v_old.nickname <> v_t.nickname then
    v_changes := v_changes || jsonb_build_object('nickname', jsonb_build_array(v_old.nickname, v_t.nickname));
  end if;
  if v_old.game_id <> v_t.game_id then
    v_changes := v_changes || jsonb_build_object('game_id', jsonb_build_array(v_old.game_id, v_t.game_id));
  end if;
  if v_old.joined_on <> v_t.joined_on then
    v_changes := v_changes || jsonb_build_object('joined_on', jsonb_build_array(v_old.joined_on, v_t.joined_on));
  end if;
  if v_changes <> '{}'::jsonb then
    perform private.audit('member_updated', 'member', v_t.id::text,
      format('Исправлены данные участника %s', v_t.nickname), v_changes);
  end if;
  return to_jsonb(v_t);
end $$;

create or replace function public.set_member_role(p_member_id uuid, p_role public.guild_role)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_me  public.members := private.require_role(array['leader']::public.guild_role[]);
  v_t   public.members;
  v_old public.guild_role;
begin
  if p_role is null then raise exception 'Укажите должность'; end if;
  if p_role = 'leader' then
    raise exception 'Чтобы сделать участника лидером, используйте «Передать лидерство»';
  end if;
  select * into v_t from public.members where id = p_member_id for update;
  if not found then raise exception 'Участник не найден'; end if;
  if v_t.role = 'leader' then
    raise exception 'Должность лидера меняется только через передачу лидерства';
  end if;
  if v_t.status = 'excluded' then raise exception 'Участник исключён из гильдии'; end if;
  if v_t.role = p_role then return to_jsonb(v_t); end if;

  v_old := v_t.role;
  update public.members set role = p_role where id = v_t.id returning * into v_t;
  perform private.audit('role_changed', 'member', v_t.id::text,
    format('%s: должность изменена — %s → %s', v_t.nickname, private.role_label(v_old), private.role_label(p_role)),
    jsonb_build_object('from', v_old, 'to', p_role));
  perform private.notify(v_t.user_id, 'role_changed', 'Изменена должность',
    format('Ваша новая должность: %s.', private.role_label(p_role)), jsonb_build_object('member_id', v_t.id));
  return to_jsonb(v_t);
end $$;

-- Передача лидерства: роли меняются местами
create or replace function public.transfer_leadership(p_member_id uuid)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_me  public.members := private.require_role(array['leader']::public.guild_role[]);
  v_t   public.members;
  v_old public.guild_role;
begin
  select * into v_t from public.members where id = p_member_id for update;
  if not found then raise exception 'Участник не найден'; end if;
  if v_t.id = v_me.id then raise exception 'Вы уже лидер'; end if;
  if v_t.status <> 'active' then
    raise exception 'Передать лидерство можно только активному участнику';
  end if;
  if v_t.user_id is null then
    raise exception 'У участника % нет аккаунта в приложении — новый лидер не сможет войти', v_t.nickname;
  end if;

  v_old := v_t.role;
  update public.members set role = 'member' where id = v_t.id;
  update public.members set role = v_old where id = v_me.id;
  update public.members set role = 'leader' where id = v_t.id returning * into v_t;

  perform private.audit('leadership_transferred', 'member', v_t.id::text,
    format('Лидерство передано: %s → %s (%s теперь — %s)', v_me.nickname, v_t.nickname, v_me.nickname, private.role_label(v_old)),
    jsonb_build_object('from_member', v_me.id, 'to_member', v_t.id, 'old_leader_new_role', v_old));
  perform private.notify(v_t.user_id, 'role_changed', 'Вы назначены лидером',
    format('%s передал вам лидерство в гильдии.', v_me.nickname), jsonb_build_object('member_id', v_t.id));
  return to_jsonb(v_t);
end $$;

create or replace function public.suspend_member(p_member_id uuid, p_until date default null, p_reason text default null)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_me public.members := private.require_role(array['leader']::public.guild_role[]);
  v_t  public.members;
begin
  select * into v_t from public.members where id = p_member_id for update;
  if not found then raise exception 'Участник не найден'; end if;
  if v_t.role = 'leader' then raise exception 'Нельзя заблокировать лидера'; end if;
  if v_t.status <> 'active' then raise exception 'Участник сейчас не активен'; end if;
  if p_until is not null and p_until < private.guild_today() then
    raise exception 'Дата окончания блокировки уже прошла';
  end if;
  update public.members
     set status = 'suspended', suspended_until = p_until, status_reason = private.clean_text(p_reason, 300)
   where id = v_t.id
  returning * into v_t;
  perform private.audit('member_suspended', 'member', v_t.id::text,
    format('%s временно заблокирован%s', v_t.nickname,
           coalesce(' до ' || to_char(p_until, 'DD.MM.YYYY'), '')),
    jsonb_build_object('until', p_until, 'reason', v_t.status_reason));
  perform private.notify(v_t.user_id, 'member_suspended', 'Временная блокировка',
    format('Ваш аккаунт в гильдии временно заблокирован%s.%s', coalesce(' до ' || to_char(p_until, 'DD.MM.YYYY'), ''),
           coalesce(' Причина: ' || v_t.status_reason, '')),
    jsonb_build_object('member_id', v_t.id));
  return to_jsonb(v_t);
end $$;

create or replace function public.unsuspend_member(p_member_id uuid)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_me public.members := private.require_role(array['leader']::public.guild_role[]);
  v_t  public.members;
begin
  select * into v_t from public.members where id = p_member_id for update;
  if not found then raise exception 'Участник не найден'; end if;
  if v_t.status <> 'suspended' then raise exception 'Участник не заблокирован'; end if;
  update public.members set status = 'active', status_reason = null where id = v_t.id returning * into v_t;
  perform private.audit('member_unsuspended', 'member', v_t.id::text,
    format('%s разблокирован', v_t.nickname), '{}'::jsonb);
  perform private.notify(v_t.user_id, 'member_unsuspended', 'Блокировка снята',
    'Ваш аккаунт в гильдии снова активен.', jsonb_build_object('member_id', v_t.id));
  return to_jsonb(v_t);
end $$;

-- Исключение: история (очки, награды, журнал) сохраняется
create or replace function public.exclude_member(p_member_id uuid, p_reason text default null)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_me        public.members := private.require_role(array['leader']::public.guild_role[]);
  v_t         public.members;
  v_old_role  public.guild_role;
  v_cancelled int;
begin
  select * into v_t from public.members where id = p_member_id for update;
  if not found then raise exception 'Участник не найден'; end if;
  if v_t.role = 'leader' then
    raise exception 'Нельзя исключить лидера — сначала передайте лидерство';
  end if;
  if v_t.status = 'excluded' then raise exception 'Участник уже исключён'; end if;

  v_old_role := v_t.role;
  update public.members
     set status = 'excluded', status_reason = private.clean_text(p_reason, 300)
   where id = v_t.id
  returning * into v_t;

  update public.point_requests
     set status = 'cancelled', reviewed_by = auth.uid(), reviewed_by_name = v_me.nickname,
         reviewed_at = now(), review_comment = 'Участник исключён из гильдии'
   where member_id = v_t.id and status = 'pending';
  get diagnostics v_cancelled = row_count;

  perform private.audit('member_excluded', 'member', v_t.id::text,
    format('%s исключён из гильдии (был: %s)', v_t.nickname, private.role_label(v_old_role)),
    jsonb_build_object('reason', v_t.status_reason, 'previous_role', v_old_role, 'cancelled_requests', v_cancelled));
  perform private.notify(v_t.user_id, 'member_excluded', 'Изменение статуса',
    'Вы исключены из гильдии. Ваша история очков и наград сохранена.', jsonb_build_object('member_id', v_t.id));
  return to_jsonb(v_t);
end $$;

create or replace function public.restore_member(p_member_id uuid)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_me public.members := private.require_role(array['leader']::public.guild_role[]);
  v_t  public.members;
begin
  select * into v_t from public.members where id = p_member_id for update;
  if not found then raise exception 'Участник не найден'; end if;
  if v_t.status <> 'excluded' then raise exception 'Участник не исключён'; end if;
  update public.members set status = 'active', status_reason = null, role = 'member'
   where id = v_t.id
  returning * into v_t;
  perform private.audit('member_restored', 'member', v_t.id::text,
    format('%s возвращён в гильдию', v_t.nickname), '{}'::jsonb);
  perform private.notify(v_t.user_id, 'member_restored', 'Вы снова в гильдии',
    'Лидер вернул вас в гильдию.', jsonb_build_object('member_id', v_t.id));
  return to_jsonb(v_t);
end $$;

-- Отвязать аккаунт от участника (например, при ошибочной привязке)
create or replace function public.unlink_member_account(p_member_id uuid)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_me  public.members := private.require_role(array['leader']::public.guild_role[]);
  v_t   public.members;
  v_uid uuid;
begin
  select * into v_t from public.members where id = p_member_id for update;
  if not found then raise exception 'Участник не найден'; end if;
  if v_t.id = v_me.id then raise exception 'Нельзя отвязать собственный аккаунт лидера'; end if;
  if v_t.user_id is null then raise exception 'К участнику не привязан аккаунт'; end if;
  v_uid := v_t.user_id;
  update public.members set user_id = null where id = v_t.id returning * into v_t;
  update public.profiles set status = 'pending', reviewed_at = now(), reviewed_by = auth.uid() where id = v_uid;
  perform private.audit('access_revoked', 'member', v_t.id::text,
    format('Аккаунт отвязан от участника %s', v_t.nickname), jsonb_build_object('user_id', v_uid));
  perform private.notify(v_uid, 'access_revoked', 'Доступ изменён',
    'Лидер отвязал ваш аккаунт от участника гильдии. Ожидайте повторного подтверждения.');
  return to_jsonb(v_t);
end $$;

-- =====================================================================
-- НАЧИСЛЕНИЕ ОЧКОВ
-- =====================================================================

-- Офицер / заместитель / лидер отправляет заявку.
-- p_client_request_id — ключ идемпотентности: повторная отправка не создаёт дубликат.
create or replace function public.submit_point_request(p_member_id uuid, p_points integer, p_earned_on date,
                                                       p_comment text default null,
                                                       p_client_request_id uuid default null,
                                                       p_allow_duplicate boolean default false,
                                                       p_auto_approve boolean default false)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_me     public.members := private.require_role(array['leader', 'deputy', 'officer']::public.guild_role[]);
  v_t      public.members;
  v_req    public.point_requests;
  v_dup    public.point_requests;
  v_today  date := private.guild_today();
  v_locked text;
begin
  if p_client_request_id is not null then
    select * into v_req from public.point_requests where client_request_id = p_client_request_id;
    if found then
      return to_jsonb(v_req) || jsonb_build_object('duplicate_submit', true);
    end if;
  end if;

  if p_points is null or p_points < 1 or p_points > 1000000 then
    raise exception 'Количество очков должно быть от 1 до 1 000 000';
  end if;
  if p_earned_on is null then raise exception 'Укажите дату начисления'; end if;
  if p_earned_on > v_today then raise exception 'Дата начисления не может быть в будущем'; end if;
  if p_earned_on < v_today - 62 then
    raise exception 'Дата начисления слишком старая (больше 62 дней назад)';
  end if;

  select * into v_t from public.members where id = p_member_id;
  if not found then raise exception 'Участник не найден'; end if;
  if v_t.status = 'excluded' then raise exception 'Участник % исключён из гильдии', v_t.nickname; end if;
  if v_t.status = 'suspended' then raise exception 'Участник % временно заблокирован', v_t.nickname; end if;

  v_locked := private.locked_periods_for(p_earned_on);
  if v_locked is not null and v_me.role <> 'leader' then
    raise exception 'Итоги периода (%) уже утверждены лидером. Начисление за эту дату может сделать только лидер.', v_locked;
  end if;

  if not coalesce(p_allow_duplicate, false) then
    select * into v_dup from public.point_requests
     where member_id = v_t.id and points = p_points and earned_on = p_earned_on
       and status in ('pending', 'approved')
     order by submitted_at desc limit 1;
    if found then
      raise exception 'Похожая заявка уже есть: % +% за % (%)', v_t.nickname, private.fmt(p_points),
        to_char(p_earned_on, 'DD.MM.YYYY'), private.status_label(v_dup.status)
        using hint = 'DUPLICATE_SUSPECTED';
    end if;
  end if;

  begin
    insert into public.point_requests (member_id, points, earned_on, comment, kind, status,
                                       submitted_by, submitted_by_member, submitted_by_name, client_request_id)
    values (v_t.id, p_points, p_earned_on, private.clean_text(p_comment, 500), 'regular', 'pending',
            auth.uid(), v_me.id, v_me.nickname, p_client_request_id)
    returning * into v_req;
  exception when unique_violation then
    select * into v_req from public.point_requests where client_request_id = p_client_request_id;
    if found then
      return to_jsonb(v_req) || jsonb_build_object('duplicate_submit', true);
    end if;
    raise;
  end;

  perform private.audit('points_submitted', 'point_request', v_req.id::text,
    format('%s (%s): заявка +%s для %s за %s', v_me.nickname, private.role_label(v_me.role), private.fmt(p_points),
           v_t.nickname, to_char(p_earned_on, 'DD.MM.YYYY')),
    jsonb_build_object('member_id', v_t.id, 'points', p_points, 'earned_on', p_earned_on, 'comment', v_req.comment));

  if v_me.role = 'leader' and coalesce(p_auto_approve, false) then
    return private.approve_request(v_req.id, true, v_me);
  end if;

  perform private.notify_roles(array['leader']::public.guild_role[], 'request_pending', 'Новое начисление ждёт одобрения',
    format('%s → %s: +%s за %s', v_me.nickname, v_t.nickname, private.points_text(p_points), to_char(p_earned_on, 'DD.MM.YYYY')),
    jsonb_build_object('request_id', v_req.id), auth.uid());
  return to_jsonb(v_req) || jsonb_build_object('member_nickname', v_t.nickname);
end $$;

create or replace function public.approve_point_request(p_request_id uuid, p_force boolean default false)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_me public.members := private.require_role(array['leader']::public.guild_role[]);
begin
  return private.approve_request(p_request_id, p_force, v_me);
end $$;

-- Массовое одобрение: обработанные и попадающие в утверждённые периоды пропускаются
create or replace function public.approve_point_requests(p_ids uuid[])
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_me      public.members := private.require_role(array['leader']::public.guild_role[]);
  v_id      uuid;
  v_ok      int := 0;
  v_skipped jsonb := '[]'::jsonb;
begin
  if p_ids is null or array_length(p_ids, 1) is null then
    return jsonb_build_object('approved', 0, 'skipped', v_skipped);
  end if;
  if array_length(p_ids, 1) > 200 then raise exception 'Не больше 200 заявок за раз'; end if;
  foreach v_id in array p_ids loop
    begin
      perform private.approve_request(v_id, false, v_me);
      v_ok := v_ok + 1;
    exception when others then
      v_skipped := v_skipped || jsonb_build_object('id', v_id, 'reason', sqlerrm);
    end;
  end loop;
  return jsonb_build_object('approved', v_ok, 'skipped', v_skipped);
end $$;

create or replace function public.reject_point_request(p_request_id uuid, p_reason text default null)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_me public.members := private.require_role(array['leader']::public.guild_role[]);
  v_r  public.point_requests;
  v_t  public.members;
begin
  select * into v_r from public.point_requests where id = p_request_id for update;
  if not found then raise exception 'Заявка не найдена'; end if;
  if v_r.status <> 'pending' then
    raise exception 'Заявка уже обработана (%)', private.status_label(v_r.status) using hint = 'ALREADY_PROCESSED';
  end if;
  select * into v_t from public.members where id = v_r.member_id;
  update public.point_requests
     set status = 'rejected', reviewed_by = auth.uid(), reviewed_by_name = v_me.nickname, reviewed_at = now(),
         review_comment = private.clean_text(p_reason, 300)
   where id = v_r.id
  returning * into v_r;
  perform private.audit('points_rejected', 'point_request', v_r.id::text,
    format('Отклонено: %s +%s за %s (заявка: %s)', v_t.nickname, private.fmt(v_r.points),
           to_char(v_r.earned_on, 'DD.MM.YYYY'), v_r.submitted_by_name),
    jsonb_build_object('member_id', v_t.id, 'points', v_r.points, 'reason', v_r.review_comment));
  if v_r.submitted_by is distinct from auth.uid() then
    perform private.notify(v_r.submitted_by, 'request_rejected', 'Начисление отклонено',
      format('%s: +%s за %s — отклонено.%s', v_t.nickname, private.points_text(v_r.points),
             to_char(v_r.earned_on, 'DD.MM.YYYY'), coalesce(' Причина: ' || v_r.review_comment, '')),
      jsonb_build_object('request_id', v_r.id));
  end if;
  return to_jsonb(v_r) || jsonb_build_object('member_nickname', v_t.nickname);
end $$;

-- Отмена своей заявки (или лидером)
create or replace function public.cancel_point_request(p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_me public.members := private.require_role(array['leader', 'deputy', 'officer']::public.guild_role[]);
  v_r  public.point_requests;
begin
  select * into v_r from public.point_requests where id = p_request_id for update;
  if not found then raise exception 'Заявка не найдена'; end if;
  if v_r.status <> 'pending' then
    raise exception 'Заявка уже обработана (%)', private.status_label(v_r.status) using hint = 'ALREADY_PROCESSED';
  end if;
  if v_r.submitted_by <> auth.uid() and v_me.role <> 'leader' then
    raise exception 'Отменить можно только свою заявку' using errcode = '42501';
  end if;
  update public.point_requests
     set status = 'cancelled', reviewed_by = auth.uid(), reviewed_by_name = v_me.nickname, reviewed_at = now(),
         review_comment = case when v_r.submitted_by = auth.uid() then 'Отменена автором' else 'Отменена лидером' end
   where id = v_r.id
  returning * into v_r;
  perform private.audit('points_cancelled', 'point_request', v_r.id::text,
    format('Заявка отменена (+%s за %s)', private.fmt(v_r.points), to_char(v_r.earned_on, 'DD.MM.YYYY')),
    jsonb_build_object('member_id', v_r.member_id));
  return to_jsonb(v_r);
end $$;

-- Лидер исправляет заявку до одобрения
create or replace function public.edit_point_request(p_request_id uuid, p_points integer, p_earned_on date,
                                                     p_comment text default null)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_me    public.members := private.require_role(array['leader']::public.guild_role[]);
  v_old   public.point_requests;
  v_r     public.point_requests;
  v_t     public.members;
  v_today date := private.guild_today();
begin
  select * into v_old from public.point_requests where id = p_request_id for update;
  if not found then raise exception 'Заявка не найдена'; end if;
  if v_old.status <> 'pending' then
    raise exception 'Исправлять можно только заявки на одобрении. Для одобренных используйте корректировку.';
  end if;
  if p_points is null or p_points < 1 or p_points > 1000000 then
    raise exception 'Количество очков должно быть от 1 до 1 000 000';
  end if;
  if p_earned_on is null or p_earned_on > v_today then raise exception 'Неверная дата начисления'; end if;
  if p_earned_on < v_today - 62 then raise exception 'Дата начисления слишком старая (больше 62 дней назад)'; end if;

  update public.point_requests
     set points = p_points, earned_on = p_earned_on, comment = private.clean_text(p_comment, 500)
   where id = v_old.id
  returning * into v_r;
  select * into v_t from public.members where id = v_r.member_id;
  perform private.audit('points_edited', 'point_request', v_r.id::text,
    format('Исправлена заявка для %s: %s → %s, дата %s → %s', v_t.nickname, private.fmt(v_old.points), private.fmt(v_r.points),
           to_char(v_old.earned_on, 'DD.MM.YYYY'), to_char(v_r.earned_on, 'DD.MM.YYYY')),
    jsonb_build_object('before', jsonb_build_object('points', v_old.points, 'earned_on', v_old.earned_on, 'comment', v_old.comment),
                       'after', jsonb_build_object('points', v_r.points, 'earned_on', v_r.earned_on, 'comment', v_r.comment)));
  if v_r.submitted_by is distinct from auth.uid() then
    perform private.notify(v_r.submitted_by, 'request_edited', 'Заявка исправлена лидером',
      format('%s: теперь +%s за %s.', v_t.nickname, private.points_text(v_r.points), to_char(v_r.earned_on, 'DD.MM.YYYY')),
      jsonb_build_object('request_id', v_r.id));
  end if;
  return to_jsonb(v_r) || jsonb_build_object('member_nickname', v_t.nickname);
end $$;

-- Корректировка уже одобренной операции: создаётся отдельная операция-исправление (история не переписывается)
create or replace function public.correct_points(p_request_id uuid, p_delta integer, p_reason text,
                                                 p_force boolean default false)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_me     public.members := private.require_role(array['leader']::public.guild_role[]);
  v_orig   public.point_requests;
  v_t      public.members;
  v_sum    bigint;
  v_locked text;
  v_r      public.point_requests;
  v_reason text := private.clean_text(p_reason, 500);
begin
  select * into v_orig from public.point_requests where id = p_request_id for update;
  if not found then raise exception 'Операция не найдена'; end if;
  if v_orig.status <> 'approved' or v_orig.kind <> 'regular' then
    raise exception 'Корректировать можно только одобренные начисления';
  end if;
  if p_delta is null or p_delta = 0 or abs(p_delta) > 1000000 then
    raise exception 'Укажите изменение очков (не ноль, до 1 000 000)';
  end if;
  if v_reason is null then raise exception 'Укажите причину корректировки'; end if;

  select v_orig.points + coalesce(sum(points), 0) into v_sum
  from public.point_requests where corrects_id = v_orig.id and status = 'approved';
  if v_sum + p_delta < 0 then
    raise exception 'После корректировки очков по операции станет меньше нуля (сейчас %)', private.fmt(v_sum);
  end if;

  v_locked := private.locked_periods_for(v_orig.earned_on);
  if v_locked is not null and not coalesce(p_force, false) then
    raise exception 'Итоги периода (%) уже утверждены. Корректировка изменит общий рейтинг, но не архив.', v_locked
      using hint = 'PERIOD_FINALIZED';
  end if;

  select * into v_t from public.members where id = v_orig.member_id;
  insert into public.point_requests (member_id, points, earned_on, comment, kind, corrects_id, status,
                                     submitted_by, submitted_by_member, submitted_by_name,
                                     reviewed_by, reviewed_by_name, reviewed_at)
  values (v_orig.member_id, p_delta, v_orig.earned_on, v_reason, 'correction', v_orig.id, 'approved',
          auth.uid(), v_me.id, v_me.nickname, auth.uid(), v_me.nickname, now())
  returning * into v_r;

  perform private.after_points_change(v_orig.earned_on);
  perform private.audit('points_corrected', 'point_request', v_r.id::text,
    format('Корректировка для %s: %s%s за %s. Причина: %s', v_t.nickname, case when p_delta > 0 then '+' else '' end,
           private.fmt(p_delta), to_char(v_orig.earned_on, 'DD.MM.YYYY'), v_reason),
    jsonb_build_object('original_id', v_orig.id, 'delta', p_delta, 'member_id', v_t.id));
  return to_jsonb(v_r) || jsonb_build_object('member_nickname', v_t.nickname);
end $$;

-- Список заявок с учётом прав: лидер и заместитель видят всё, офицер — свои и одобренные
create or replace function public.list_point_requests(p_status text default null, p_member_id uuid default null,
                                                      p_only_mine boolean default false,
                                                      p_limit integer default 50, p_offset integer default 0)
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare
  v_me  public.members := private.require_member();
  v_all boolean;
begin
  v_all := v_me.status = 'active' and v_me.role in ('leader', 'deputy');
  return coalesce((
    select jsonb_agg(to_jsonb(q) order by q.submitted_at desc)
    from (
      select pr.*, m.nickname as member_nickname, m.game_id as member_game_id, m.status as member_status
      from public.point_requests pr
      join public.members m on m.id = pr.member_id
      where (p_status is null or pr.status::text = p_status)
        and (p_member_id is null or pr.member_id = p_member_id)
        and (not coalesce(p_only_mine, false) or pr.submitted_by = auth.uid())
        and (v_all or pr.submitted_by = auth.uid() or pr.status = 'approved')
      order by pr.submitted_at desc
      limit least(greatest(coalesce(p_limit, 50), 1), 5000)
      offset greatest(coalesce(p_offset, 0), 0)
    ) q
  ), '[]'::jsonb);
end $$;

-- =====================================================================
-- РЕЙТИНГИ
-- =====================================================================

-- p_period: 'week' | 'month' | 'all'. Ничья = одинаковое место (rank).
create or replace function public.get_ranking(p_period text, p_ref_date date default null,
                                              p_include_excluded boolean default false)
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare
  v_today date;
  v_ref   date;
  v_start date;
  v_end   date;
  v_type  public.period_type;
  v_s     public.guild_settings;
  v_rows  jsonb;
begin
  perform private.require_member();
  v_today := private.guild_today();
  v_ref   := coalesce(p_ref_date, v_today);
  select * into v_s from public.guild_settings where id = 1;

  if p_period = 'week' then
    v_type := 'week'; v_start := private.week_start(v_ref); v_end := v_start + 6;
  elsif p_period = 'month' then
    v_type := 'month'; v_start := private.month_start(v_ref); v_end := private.period_end('month', v_start);
  elsif p_period = 'all' then
    v_type := null; v_start := null; v_end := null;
  else
    raise exception 'Неизвестный тип рейтинга: %', p_period;
  end if;

  select coalesce(jsonb_agg(jsonb_build_object(
           'place', x.place, 'member_id', x.id, 'nickname', x.nickname, 'game_id', x.game_id,
           'role', x.role, 'status', x.status, 'points', x.pts,
           'is_tie', x.pts > 0 and x.same > 1,
           'below_min', v_type is not null and v_type = v_s.activity_period and x.pts < v_s.min_activity_points
         ) order by x.place, lower(x.nickname)), '[]'::jsonb)
    into v_rows
  from (
    select b.*, rank() over (order by b.pts desc) as place, count(*) over (partition by b.pts) as same
    from (
      select m.id, m.nickname, m.game_id, m.role, m.status, coalesce(t.pts, 0)::bigint as pts
      from public.members m
      left join (
        select pr.member_id, sum(pr.points)::bigint as pts
        from public.point_requests pr
        where pr.status = 'approved' and (v_start is null or pr.earned_on between v_start and v_end)
        group by pr.member_id
      ) t on t.member_id = m.id
      where m.status <> 'excluded' or (coalesce(p_include_excluded, false) and coalesce(t.pts, 0) <> 0)
    ) b
  ) x;

  return jsonb_build_object(
    'period', p_period, 'period_start', v_start, 'period_end', v_end, 'today', v_today,
    'is_current', v_start is null or v_today between v_start and v_end,
    'min_activity_points', v_s.min_activity_points, 'activity_period', v_s.activity_period,
    'rows', v_rows);
end $$;

-- Все участники с очками за неделю / месяц / всё время и количеством наград
create or replace function public.get_members_overview(p_include_excluded boolean default false)
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare
  v_today date;
  v_ws    date;
  v_ms    date;
  v_me    date;
begin
  perform private.require_member();
  v_today := private.guild_today();
  v_ws := private.week_start(v_today);
  v_ms := private.month_start(v_today);
  v_me := private.period_end('month', v_ms);
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'id', m.id, 'nickname', m.nickname, 'game_id', m.game_id, 'role', m.role, 'status', m.status,
             'joined_on', m.joined_on, 'has_account', m.user_id is not null,
             'suspended_until', m.suspended_until, 'status_reason', m.status_reason, 'excluded_at', m.excluded_at,
             'week_points', coalesce(p.wk, 0), 'month_points', coalesce(p.mo, 0), 'total_points', coalesce(p.tot, 0),
             'weekly_vouchers', coalesce(r.wv, 0), 'monthly_vouchers', coalesce(r.mv, 0)
           ) order by (m.status = 'excluded'), m.role, lower(m.nickname))
    from public.members m
    left join (
      select pr.member_id,
             sum(pr.points) filter (where pr.earned_on between v_ws and v_ws + 6) as wk,
             sum(pr.points) filter (where pr.earned_on between v_ms and v_me) as mo,
             sum(pr.points) as tot
      from public.point_requests pr
      where pr.status = 'approved'
      group by pr.member_id
    ) p on p.member_id = m.id
    left join (
      select rw.member_id,
             count(*) filter (where rw.reward_type = 'weekly_voucher') as wv,
             count(*) filter (where rw.reward_type = 'monthly_voucher') as mv
      from public.rewards rw
      where rw.status <> 'cancelled'
      group by rw.member_id
    ) r on r.member_id = m.id
    where coalesce(p_include_excluded, false) or m.status <> 'excluded'
  ), '[]'::jsonb);
end $$;

-- Карточка игрока: статистика, места, награды, последние начисления
create or replace function public.get_member_card(p_member_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare
  v_me    public.members := private.require_member();
  v_t     public.members;
  v_s     public.guild_settings;
  v_today date := private.guild_today();
  v_ws    date;
  v_ms    date;
  v_full  boolean;
  v_week  bigint;
  v_month bigint;
  v_total bigint;
begin
  select * into v_t from public.members where id = p_member_id;
  if not found then raise exception 'Участник не найден'; end if;
  select * into v_s from public.guild_settings where id = 1;
  v_ws := private.week_start(v_today);
  v_ms := private.month_start(v_today);
  v_full := v_me.status = 'active' and v_me.role in ('leader', 'deputy');

  select coalesce(sum(points) filter (where earned_on between v_ws and v_ws + 6), 0),
         coalesce(sum(points) filter (where earned_on between v_ms and private.period_end('month', v_ms)), 0),
         coalesce(sum(points), 0)
    into v_week, v_month, v_total
  from public.point_requests where member_id = v_t.id and status = 'approved';

  return jsonb_build_object(
    'member', (to_jsonb(v_t) - 'user_id') || jsonb_build_object('has_account', v_t.user_id is not null),
    'week_points', v_week, 'month_points', v_month, 'total_points', v_total,
    'week_place', case when v_t.status <> 'excluded' then (select (e ->> 'place')::int
        from jsonb_array_elements(public.get_ranking('week') -> 'rows') e where e ->> 'member_id' = v_t.id::text) end,
    'month_place', case when v_t.status <> 'excluded' then (select (e ->> 'place')::int
        from jsonb_array_elements(public.get_ranking('month') -> 'rows') e where e ->> 'member_id' = v_t.id::text) end,
    'total_place', case when v_t.status <> 'excluded' then (select (e ->> 'place')::int
        from jsonb_array_elements(public.get_ranking('all') -> 'rows') e where e ->> 'member_id' = v_t.id::text) end,
    'weekly_vouchers',  (select count(*) from public.rewards where member_id = v_t.id and reward_type = 'weekly_voucher' and status <> 'cancelled'),
    'monthly_vouchers', (select count(*) from public.rewards where member_id = v_t.id and reward_type = 'monthly_voucher' and status <> 'cancelled'),
    'vouchers_issued',  (select count(*) from public.rewards where member_id = v_t.id and status = 'issued'),
    'vouchers_waiting', (select count(*) from public.rewards where member_id = v_t.id and status = 'approved'),
    'rewards', coalesce((select jsonb_agg(to_jsonb(r) order by r.approved_at desc)
                         from public.rewards r where r.member_id = v_t.id), '[]'::jsonb),
    'recent_points', coalesce((
        select jsonb_agg(to_jsonb(x) order by x.earned_on desc, x.reviewed_at desc)
        from (select pr.id, pr.points, pr.earned_on, pr.kind, pr.comment, pr.submitted_by_name,
                     pr.reviewed_by_name, pr.reviewed_at
              from public.point_requests pr
              where pr.member_id = v_t.id and pr.status = 'approved'
              order by pr.earned_on desc, pr.reviewed_at desc
              limit 30) x), '[]'::jsonb),
    'pending_requests', case when v_full then
        (select count(*) from public.point_requests where member_id = v_t.id and status = 'pending') end,
    'min_activity_points', v_s.min_activity_points,
    'activity_period', v_s.activity_period
  );
end $$;

-- Главная панель одним запросом
create or replace function public.get_dashboard()
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare
  v_me     public.members := private.require_member();
  v_s      public.guild_settings;
  v_week   jsonb;
  v_month  jsonb;
  v_all    jsonb;
  v_leader boolean;
  v_full   boolean;
  v_staff  boolean;
begin
  select * into v_s from public.guild_settings where id = 1;
  v_leader := v_me.status = 'active' and v_me.role = 'leader';
  v_full   := v_me.status = 'active' and v_me.role in ('leader', 'deputy');
  v_staff  := v_me.status = 'active' and v_me.role in ('leader', 'deputy', 'officer');
  v_week  := public.get_ranking('week');
  v_month := public.get_ranking('month');
  v_all   := public.get_ranking('all');

  return jsonb_build_object(
    'guild_name', v_s.guild_name,
    'today', private.guild_today(),
    'week_start', v_week -> 'period_start', 'week_end', v_week -> 'period_end',
    'month_start', v_month -> 'period_start', 'month_end', v_month -> 'period_end',
    'min_activity_points', v_s.min_activity_points, 'activity_period', v_s.activity_period,
    'counts', (select jsonb_build_object(
        'total',     count(*) filter (where status <> 'excluded'),
        'active',    count(*) filter (where status = 'active'),
        'suspended', count(*) filter (where status = 'suspended'),
        'excluded',  count(*) filter (where status = 'excluded'),
        'leaders',   count(*) filter (where status <> 'excluded' and role = 'leader'),
        'deputies',  count(*) filter (where status <> 'excluded' and role = 'deputy'),
        'officers',  count(*) filter (where status <> 'excluded' and role = 'officer'),
        'members',   count(*) filter (where status <> 'excluded' and role = 'member'),
        'max_members', v_s.max_members, 'max_officers', v_s.max_officers)
      from public.members),
    'top_week', (select coalesce(jsonb_agg(e order by i), '[]'::jsonb)
                 from jsonb_array_elements(v_week -> 'rows') with ordinality t(e, i)
                 where (e ->> 'place')::int <= 10 and (e ->> 'points')::bigint > 0),
    'top_month', (select coalesce(jsonb_agg(e order by i), '[]'::jsonb)
                  from jsonb_array_elements(v_month -> 'rows') with ordinality t(e, i)
                  where (e ->> 'place')::int <= 10 and (e ->> 'points')::bigint > 0),
    'pending_requests', case
        when v_full then (select count(*) from public.point_requests where status = 'pending')
        when v_staff then (select count(*) from public.point_requests where status = 'pending' and submitted_by = auth.uid())
        else 0 end,
    'pending_reviews', case when v_full then (select count(*) from public.period_results where status = 'pending_review') else 0 end,
    'rewards_to_issue', case when v_full then (select count(*) from public.rewards where status = 'approved') else 0 end,
    'access_requests', case when v_leader then (select count(*) from public.profiles p
        where p.status = 'pending' and not exists (select 1 from public.members m where m.user_id = p.id)) else 0 end,
    'recent_points', coalesce((
        select jsonb_agg(to_jsonb(x) order by x.reviewed_at desc)
        from (select pr.id, pr.member_id, m.nickname, pr.points, pr.earned_on, pr.kind, pr.reviewed_at, pr.submitted_by_name
              from public.point_requests pr join public.members m on m.id = pr.member_id
              where pr.status = 'approved'
              order by pr.reviewed_at desc limit 8) x), '[]'::jsonb),
    'recent_rewards', coalesce((
        select jsonb_agg(to_jsonb(x) order by x.approved_at desc)
        from (select r.id, r.member_id, m.nickname, r.reward_type, r.period_start, r.period_end, r.points,
                     r.status, r.approved_at, r.issued_at
              from public.rewards r join public.members m on m.id = r.member_id
              where r.status <> 'cancelled'
              order by r.approved_at desc limit 5) x), '[]'::jsonb),
    'my', jsonb_build_object(
        'member_id', v_me.id, 'nickname', v_me.nickname, 'role', v_me.role, 'status', v_me.status,
        'week',  (select e from jsonb_array_elements(v_week -> 'rows') e where e ->> 'member_id' = v_me.id::text),
        'month', (select e from jsonb_array_elements(v_month -> 'rows') e where e ->> 'member_id' = v_me.id::text),
        'all',   (select e from jsonb_array_elements(v_all -> 'rows') e where e ->> 'member_id' = v_me.id::text)),
    'unread_notifications', (select count(*) from public.notifications where recipient_id = auth.uid() and read_at is null)
  );
end $$;

-- =====================================================================
-- ИТОГИ ПЕРИОДОВ И НАГРАДЫ
-- =====================================================================

-- Закрыть завершившиеся недели/месяцы (вызывается приложением при открытии, идемпотентно)
create or replace function public.close_due_periods()
returns integer language plpgsql security definer set search_path = public, pg_temp as $$
begin
  perform private.require_member();
  return private.close_due_periods();
end $$;

create or replace function public.get_period(p_period_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare
  v_r public.period_results;
begin
  perform private.require_member();
  select * into v_r from public.period_results where id = p_period_id;
  if not found then raise exception 'Период не найден'; end if;
  return to_jsonb(v_r) || jsonb_build_object(
    'title', private.period_title(v_r.period_type, v_r.period_start),
    'winner_nickname', (select nickname from public.members where id = v_r.winner_member_id),
    'candidates', coalesce((select jsonb_agg(jsonb_build_object('member_id', e.member_id, 'nickname', e.nickname,
                                                                'points', e.points) order by lower(e.nickname))
                            from public.period_result_entries e
                            where e.period_result_id = v_r.id and e.member_id = any (v_r.candidate_ids)), '[]'::jsonb),
    'reward', (select to_jsonb(rw) from public.rewards rw
               where rw.period_result_id = v_r.id and rw.status <> 'cancelled' limit 1),
    'entries', coalesce((select jsonb_agg(to_jsonb(e) - 'period_result_id' order by e.place, lower(e.nickname))
                         from public.period_result_entries e where e.period_result_id = v_r.id), '[]'::jsonb));
end $$;

create or replace function public.list_periods(p_type text default null, p_status text default null,
                                               p_limit integer default 60)
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
begin
  perform private.require_member();
  return coalesce((
    select jsonb_agg(to_jsonb(x) order by x.period_start desc, x.period_type)
    from (
      select pr.*, private.period_title(pr.period_type, pr.period_start) as title,
             w.nickname as winner_nickname,
             coalesce((select jsonb_agg(jsonb_build_object('member_id', e.member_id, 'nickname', e.nickname,
                                                           'points', e.points) order by lower(e.nickname))
                       from public.period_result_entries e
                       where e.period_result_id = pr.id and e.member_id = any (pr.candidate_ids)), '[]'::jsonb) as candidates,
             (select to_jsonb(rw) from public.rewards rw
              where rw.period_result_id = pr.id and rw.status <> 'cancelled' limit 1) as reward
      from public.period_results pr
      left join public.members w on w.id = pr.winner_member_id
      where (p_type is null or pr.period_type::text = p_type)
        and (p_status is null or pr.status::text = p_status)
      order by pr.period_start desc
      limit least(greatest(coalesce(p_limit, 60), 1), 500)
    ) x
  ), '[]'::jsonb);
end $$;

create or replace function public.refresh_period(p_period_id uuid)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_me public.members := private.require_role(array['leader']::public.guild_role[]);
begin
  perform private.compute_period(p_period_id);
  return public.get_period(p_period_id);
end $$;

-- Лидер утверждает победителя (или «без награды») → награда регистрируется
create or replace function public.finalize_period(p_period_id uuid, p_winner_member_id uuid default null,
                                                  p_note text default null)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_me     public.members := private.require_role(array['leader']::public.guild_role[]);
  v_r      public.period_results;
  v_w      public.members;
  v_reward public.rewards;
  v_rt     public.reward_type;
  v_note   text := private.clean_text(p_note, 300);
begin
  select * into v_r from public.period_results where id = p_period_id for update;
  if not found then raise exception 'Период не найден'; end if;
  if v_r.status = 'finalized' then raise exception 'Итоги этого периода уже утверждены'; end if;

  perform private.compute_period(v_r.id);
  select * into v_r from public.period_results where id = p_period_id;

  if p_winner_member_id is null then
    update public.period_results
       set status = 'finalized', no_award = true, winner_member_id = null, winner_points = null,
           note = v_note, finalized_by = auth.uid(), finalized_at = now()
     where id = v_r.id;
    perform private.audit('period_finalized', 'period', v_r.id::text,
      format('Итоги утверждены без награды: %s', private.period_title(v_r.period_type, v_r.period_start)),
      jsonb_build_object('note', v_note));
    return public.get_period(v_r.id);
  end if;

  if not (p_winner_member_id = any (v_r.candidate_ids)) then
    raise exception 'Победителем можно утвердить только участника с наибольшим количеством очков за период';
  end if;
  select * into v_w from public.members where id = p_winner_member_id;
  if v_w.status = 'excluded' then raise exception 'Участник % исключён из гильдии', v_w.nickname; end if;

  v_rt := case v_r.period_type when 'week' then 'weekly_voucher' else 'monthly_voucher' end;
  insert into public.rewards (member_id, reward_type, period_result_id, period_start, period_end, points,
                              status, approved_by, approved_at, note)
  values (v_w.id, v_rt, v_r.id, v_r.period_start, v_r.period_end, v_r.top_points,
          'approved', auth.uid(), now(), v_note)
  returning * into v_reward;

  update public.period_results
     set status = 'finalized', no_award = false, winner_member_id = v_w.id, winner_points = v_r.top_points,
         note = v_note, finalized_by = auth.uid(), finalized_at = now()
   where id = v_r.id;

  perform private.audit('period_finalized', 'period', v_r.id::text,
    format('%s: победитель %s — %s%s', private.period_title(v_r.period_type, v_r.period_start), v_w.nickname,
           private.points_text(v_r.top_points), case when v_r.is_tie then ' (решение лидера при ничьей)' else '' end),
    jsonb_build_object('winner', v_w.id, 'points', v_r.top_points, 'is_tie', v_r.is_tie, 'candidates', v_r.candidate_ids));
  perform private.audit('reward_approved', 'reward', v_reward.id::text,
    format('Утверждена награда: %s для %s за %s', private.reward_label(v_rt), v_w.nickname,
           private.period_acc(v_r.period_type, v_r.period_start)),
    jsonb_build_object('member_id', v_w.id, 'reward_type', v_rt, 'points', v_r.top_points));
  perform private.notify(v_w.user_id, 'reward_approved', 'Награда утверждена',
    format('Поздравляем! %s за %s утверждён лидером.', private.reward_label(v_rt), private.period_acc(v_r.period_type, v_r.period_start)),
    jsonb_build_object('reward_id', v_reward.id));
  perform private.notify_roles(array['deputy', 'officer']::public.guild_role[], 'reward_approved', 'Награда утверждена',
    format('%s за %s: %s — %s.', private.reward_label(v_rt), private.period_acc(v_r.period_type, v_r.period_start),
           v_w.nickname, private.points_text(v_r.top_points)),
    jsonb_build_object('reward_id', v_reward.id), v_w.user_id);
  return public.get_period(v_r.id);
end $$;

create or replace function public.list_rewards(p_status text default null, p_type text default null,
                                               p_member_id uuid default null, p_limit integer default 200)
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
begin
  perform private.require_member();
  return coalesce((
    select jsonb_agg(to_jsonb(x) order by x.approved_at desc)
    from (
      select r.*, m.nickname, m.game_id, m.status as member_status,
             private.period_title(case r.reward_type when 'weekly_voucher' then 'week'::public.period_type
                                                     else 'month'::public.period_type end, r.period_start) as period_title
      from public.rewards r
      join public.members m on m.id = r.member_id
      where (p_status is null or r.status::text = p_status)
        and (p_type is null or r.reward_type::text = p_type)
        and (p_member_id is null or r.member_id = p_member_id)
      order by r.approved_at desc
      limit least(greatest(coalesce(p_limit, 200), 1), 5000)
    ) x
  ), '[]'::jsonb);
end $$;

-- После фактической выдачи в игре лидер отмечает награду выданной
create or replace function public.mark_reward_issued(p_reward_id uuid, p_note text default null)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_me public.members := private.require_role(array['leader']::public.guild_role[]);
  v_rw public.rewards;
  v_w  public.members;
  v_pt public.period_type;
begin
  select * into v_rw from public.rewards where id = p_reward_id for update;
  if not found then raise exception 'Награда не найдена'; end if;
  if v_rw.status <> 'approved' then
    raise exception 'Награда уже %', case v_rw.status when 'issued' then 'отмечена выданной' else 'отменена' end;
  end if;
  update public.rewards
     set status = 'issued', issued_by = auth.uid(), issued_at = now(),
         note = coalesce(private.clean_text(p_note, 300), note)
   where id = v_rw.id
  returning * into v_rw;
  select * into v_w from public.members where id = v_rw.member_id;
  v_pt := case v_rw.reward_type when 'weekly_voucher' then 'week'::public.period_type else 'month'::public.period_type end;
  perform private.audit('reward_issued', 'reward', v_rw.id::text,
    format('Выдана награда: %s для %s за %s', private.reward_label(v_rw.reward_type), v_w.nickname,
           private.period_acc(v_pt, v_rw.period_start)),
    jsonb_build_object('member_id', v_w.id, 'note', v_rw.note));
  perform private.notify(v_w.user_id, 'reward_issued', 'Награда выдана',
    format('%s за %s выдан. Спасибо за активность!', private.reward_label(v_rw.reward_type), private.period_acc(v_pt, v_rw.period_start)),
    jsonb_build_object('reward_id', v_rw.id));
  perform private.notify_roles(array['deputy', 'officer']::public.guild_role[], 'reward_issued', 'Награда выдана',
    format('%s за %s выдан игроку %s.', private.reward_label(v_rw.reward_type), private.period_acc(v_pt, v_rw.period_start), v_w.nickname),
    jsonb_build_object('reward_id', v_rw.id), v_w.user_id);
  return to_jsonb(v_rw) || jsonb_build_object('nickname', v_w.nickname);
end $$;

-- Отмена награды (исправление ошибки): период снова ждёт решения лидера
create or replace function public.cancel_reward(p_reward_id uuid, p_reason text)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_me     public.members := private.require_role(array['leader']::public.guild_role[]);
  v_rw     public.rewards;
  v_w      public.members;
  v_reason text := private.clean_text(p_reason, 300);
begin
  if v_reason is null then raise exception 'Укажите причину отмены'; end if;
  select * into v_rw from public.rewards where id = p_reward_id for update;
  if not found then raise exception 'Награда не найдена'; end if;
  if v_rw.status = 'cancelled' then raise exception 'Награда уже отменена'; end if;
  update public.rewards
     set status = 'cancelled', cancelled_reason = v_reason, cancelled_at = now()
   where id = v_rw.id
  returning * into v_rw;
  update public.period_results
     set status = 'pending_review', winner_member_id = null, winner_points = null, no_award = false,
         finalized_at = null, finalized_by = null
   where id = v_rw.period_result_id;
  perform private.compute_period(v_rw.period_result_id);
  select * into v_w from public.members where id = v_rw.member_id;
  perform private.audit('reward_cancelled', 'reward', v_rw.id::text,
    format('Отменена награда: %s для %s. Причина: %s', private.reward_label(v_rw.reward_type), v_w.nickname, v_reason),
    jsonb_build_object('member_id', v_w.id, 'period_result_id', v_rw.period_result_id));
  perform private.notify(v_w.user_id, 'reward_cancelled', 'Награда отменена',
    format('%s отменён. Причина: %s', private.reward_label(v_rw.reward_type), v_reason), jsonb_build_object('reward_id', v_rw.id));
  return to_jsonb(v_rw);
end $$;

-- =====================================================================
-- НАСТРОЙКИ
-- =====================================================================

create or replace function public.update_settings(p_min_activity_points integer default null,
                                                  p_activity_period text default null,
                                                  p_guild_name text default null)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_me      public.members := private.require_role(array['leader']::public.guild_role[]);
  v_old     public.guild_settings;
  v_new     public.guild_settings;
  v_changes jsonb := '{}'::jsonb;
begin
  if p_min_activity_points is not null and (p_min_activity_points < 0 or p_min_activity_points > 100000000) then
    raise exception 'Порог активности должен быть от 0 до 100 000 000';
  end if;
  if p_activity_period is not null and p_activity_period not in ('week', 'month') then
    raise exception 'Период активности: неделя или месяц';
  end if;
  if p_guild_name is not null and private.clean_text(p_guild_name, 40) is null then
    raise exception 'Название гильдии не может быть пустым';
  end if;

  select * into v_old from public.guild_settings where id = 1 for update;
  update public.guild_settings
     set min_activity_points = coalesce(p_min_activity_points, min_activity_points),
         activity_period     = coalesce(p_activity_period::public.period_type, activity_period),
         guild_name          = coalesce(private.clean_text(p_guild_name, 40), guild_name),
         updated_at = now(), updated_by = auth.uid()
   where id = 1
  returning * into v_new;

  if v_old.min_activity_points <> v_new.min_activity_points then
    v_changes := v_changes || jsonb_build_object('min_activity_points', jsonb_build_array(v_old.min_activity_points, v_new.min_activity_points));
  end if;
  if v_old.activity_period <> v_new.activity_period then
    v_changes := v_changes || jsonb_build_object('activity_period', jsonb_build_array(v_old.activity_period, v_new.activity_period));
  end if;
  if v_old.guild_name <> v_new.guild_name then
    v_changes := v_changes || jsonb_build_object('guild_name', jsonb_build_array(v_old.guild_name, v_new.guild_name));
  end if;
  if v_changes <> '{}'::jsonb then
    perform private.audit('settings_changed', 'settings', '1', 'Изменены настройки гильдии', v_changes);
  end if;
  return to_jsonb(v_new);
end $$;

-- =====================================================================
-- ИМПОРТ УЧАСТНИКОВ ИЗ EXCEL
-- p_rows: [{"row": 2, "nickname": "...", "game_id": "...", "joined_on": "2026-12-01"}]
-- p_dry_run = true — только проверка, ничего не сохраняется
-- =====================================================================

create or replace function public.import_members(p_rows jsonb, p_update_existing boolean default false,
                                                 p_dry_run boolean default true)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_me       public.members := private.require_role(array['leader']::public.guild_role[]);
  v_item     jsonb;
  v_i        int := 0;
  v_row      int;
  v_nick     text;
  v_gid      text;
  v_join     date;
  v_ex       public.members;
  v_seen     text[] := '{}';
  v_valid    jsonb := '[]'::jsonb;
  v_updates  jsonb := '[]'::jsonb;
  v_errors   jsonb := '[]'::jsonb;
  v_skipped  jsonb := '[]'::jsonb;
  v_cnt      int;
  v_max      int;
  v_inserted int := 0;
  v_updated  int := 0;
  v_today    date := private.guild_today();
begin
  if p_rows is null or jsonb_typeof(p_rows) <> 'array' then
    raise exception 'Неверный формат данных импорта';
  end if;
  if jsonb_array_length(p_rows) > 300 then
    raise exception 'Слишком много строк (максимум 300)';
  end if;
  perform pg_advisory_xact_lock(hashtext('never_alone.members'));

  for v_item in select value from jsonb_array_elements(p_rows) loop
    v_i    := v_i + 1;
    v_row  := coalesce(nullif(v_item ->> 'row', '')::int, v_i);
    v_nick := private.clean_text(v_item ->> 'nickname', 100);
    v_gid  := regexp_replace(coalesce(v_item ->> 'game_id', ''), '\s', '', 'g');
    v_gid  := regexp_replace(v_gid, '\.0+$', '');   -- 123456789.0 из Excel
    v_join := null;

    if v_nick is null then
      v_errors := v_errors || jsonb_build_object('row', v_row, 'game_id', v_gid, 'error', 'Пустой никнейм');
      continue;
    end if;
    if char_length(v_nick) > 40 then
      v_errors := v_errors || jsonb_build_object('row', v_row, 'nickname', v_nick, 'error', 'Никнейм длиннее 40 символов');
      continue;
    end if;
    if v_gid !~ '^[0-9]{5,15}$' then
      v_errors := v_errors || jsonb_build_object('row', v_row, 'nickname', v_nick, 'game_id', v_gid,
                                                 'error', 'Игровой ID должен состоять из 5–15 цифр');
      continue;
    end if;
    if v_gid = any (v_seen) then
      v_errors := v_errors || jsonb_build_object('row', v_row, 'nickname', v_nick, 'game_id', v_gid,
                                                 'error', 'Дубликат игрового ID в файле');
      continue;
    end if;
    v_seen := v_seen || v_gid;

    if nullif(btrim(coalesce(v_item ->> 'joined_on', '')), '') is not null then
      begin
        v_join := (v_item ->> 'joined_on')::date;
        if v_join > v_today then
          v_errors := v_errors || jsonb_build_object('row', v_row, 'nickname', v_nick, 'game_id', v_gid,
                                                     'error', 'Дата вступления в будущем');
          continue;
        end if;
      exception when others then
        v_errors := v_errors || jsonb_build_object('row', v_row, 'nickname', v_nick, 'game_id', v_gid,
                                                   'error', 'Неверная дата вступления');
        continue;
      end;
    end if;

    select * into v_ex from public.members where game_id = v_gid;
    if found then
      if v_ex.status = 'excluded' then
        v_skipped := v_skipped || jsonb_build_object('row', v_row, 'nickname', v_nick, 'game_id', v_gid,
                       'reason', format('Был исключён (%s) — верните его вручную', v_ex.nickname));
      elsif coalesce(p_update_existing, false) and v_ex.nickname <> v_nick then
        v_updates := v_updates || jsonb_build_object('row', v_row, 'id', v_ex.id, 'game_id', v_gid,
                                                     'old_nickname', v_ex.nickname, 'nickname', v_nick);
      else
        v_skipped := v_skipped || jsonb_build_object('row', v_row, 'nickname', v_nick, 'game_id', v_gid,
                       'reason', case when v_ex.nickname = v_nick then 'Уже есть в гильдии'
                                      else format('Уже есть в гильдии как %s', v_ex.nickname) end);
      end if;
      continue;
    end if;

    v_valid := v_valid || jsonb_build_object('row', v_row, 'nickname', v_nick, 'game_id', v_gid, 'joined_on', v_join);
  end loop;

  select count(*) into v_cnt from public.members where status <> 'excluded';
  select max_members into v_max from public.guild_settings where id = 1;

  if v_cnt + jsonb_array_length(v_valid) > v_max then
    if coalesce(p_dry_run, true) then
      return jsonb_build_object('dry_run', true, 'ok', false,
        'error', format('Импорт превысит лимит гильдии: сейчас %s, новых %s, максимум %s', v_cnt, jsonb_array_length(v_valid), v_max),
        'to_insert', v_valid, 'to_update', v_updates, 'skipped', v_skipped, 'errors', v_errors,
        'current_count', v_cnt, 'max_members', v_max);
    end if;
    raise exception 'Импорт превысит лимит гильдии: сейчас %, новых %, максимум %', v_cnt, jsonb_array_length(v_valid), v_max;
  end if;

  if coalesce(p_dry_run, true) then
    return jsonb_build_object('dry_run', true, 'ok', true, 'to_insert', v_valid, 'to_update', v_updates,
                              'skipped', v_skipped, 'errors', v_errors, 'current_count', v_cnt, 'max_members', v_max);
  end if;

  insert into public.members (nickname, game_id, joined_on)
  select x ->> 'nickname', x ->> 'game_id', coalesce((x ->> 'joined_on')::date, v_today)
  from jsonb_array_elements(v_valid) x;
  get diagnostics v_inserted = row_count;

  update public.members m
     set nickname = u ->> 'nickname'
    from jsonb_array_elements(v_updates) u
   where m.id = (u ->> 'id')::uuid;
  get diagnostics v_updated = row_count;

  perform private.audit('members_imported', 'member', null,
    format('Импорт из Excel: добавлено %s, обновлено %s, пропущено %s, ошибок %s',
           v_inserted, v_updated, jsonb_array_length(v_skipped), jsonb_array_length(v_errors)),
    jsonb_build_object('inserted', v_valid, 'updated', v_updates, 'skipped', v_skipped, 'errors', v_errors));

  return jsonb_build_object('dry_run', false, 'ok', true, 'inserted', v_inserted, 'updated', v_updated,
                            'skipped', v_skipped, 'errors', v_errors);
end $$;

-- =====================================================================
-- УВЕДОМЛЕНИЯ И ЖУРНАЛ
-- =====================================================================

create or replace function public.register_device_token(p_token text, p_platform text default 'android')
returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_uid uuid := private.require_auth();
begin
  if p_token is null or char_length(p_token) < 20 or char_length(p_token) > 4096 then
    raise exception 'Неверный токен устройства';
  end if;
  insert into public.device_tokens (token, user_id, platform, updated_at)
  values (p_token, v_uid, coalesce(left(p_platform, 20), 'android'), now())
  on conflict (token) do update set user_id = excluded.user_id, platform = excluded.platform, updated_at = now();
  delete from public.device_tokens
   where user_id = v_uid
     and token not in (select token from public.device_tokens where user_id = v_uid order by updated_at desc limit 5);
end $$;

create or replace function public.unregister_device_token(p_token text)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
begin
  delete from public.device_tokens where token = p_token and user_id = private.require_auth();
end $$;

create or replace function public.mark_notifications_read(p_ids uuid[] default null)
returns integer language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_n int;
begin
  update public.notifications
     set read_at = now()
   where recipient_id = private.require_auth() and read_at is null
     and (p_ids is null or id = any (p_ids));
  get diagnostics v_n = row_count;
  return v_n;
end $$;

-- Журнал действий: лидер и заместитель. p_action — префикс (points, member, reward, period, access, role, settings)
create or replace function public.list_audit_log(p_action text default null, p_limit integer default 100,
                                                 p_before_id bigint default null)
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
begin
  perform private.require_role(array['leader', 'deputy']::public.guild_role[]);
  return coalesce((
    select jsonb_agg(to_jsonb(a) order by a.id desc)
    from (
      select * from public.audit_log
      where (p_action is null or action like p_action || '%')
        and (p_before_id is null or id < p_before_id)
      order by id desc
      limit least(greatest(coalesce(p_limit, 100), 1), 1000)
    ) a
  ), '[]'::jsonb);
end $$;

-- >>>>> 20261214000400_security.sql
-- =====================================================================
-- NEVER ALONE — безопасность: RLS, права доступа, realtime
-- Миграция 4 из 4.
-- Принцип: клиент (anon/authenticated) может только ЧИТАТЬ то, что разрешено
-- политиками RLS. Любые изменения — только через RPC-функции из миграции 3,
-- где проверяется должность. Service Role Key в приложении не используется.
-- =====================================================================

alter table public.guild_settings        enable row level security;
alter table public.profiles              enable row level security;
alter table public.members               enable row level security;
alter table public.point_requests        enable row level security;
alter table public.period_results        enable row level security;
alter table public.period_result_entries enable row level security;
alter table public.rewards               enable row level security;
alter table public.audit_log             enable row level security;
alter table public.notifications         enable row level security;
alter table public.device_tokens         enable row level security;

-- ---------- Политики чтения ----------

create policy settings_read on public.guild_settings
  for select to authenticated using (true);

create policy profiles_read on public.profiles
  for select to authenticated using (id = auth.uid() or public.is_leader());

create policy members_read on public.members
  for select to authenticated using (public.is_guild_member());

-- Лидер и заместитель видят все заявки; автор — свои; одобренные видят все участники гильдии
create policy point_requests_read on public.point_requests
  for select to authenticated using (
    public.can_view_history()
    or submitted_by = auth.uid()
    or (status = 'approved' and public.is_guild_member())
  );

create policy period_results_read on public.period_results
  for select to authenticated using (public.is_guild_member());

create policy period_entries_read on public.period_result_entries
  for select to authenticated using (public.is_guild_member());

create policy rewards_read on public.rewards
  for select to authenticated using (public.is_guild_member());

create policy audit_read on public.audit_log
  for select to authenticated using (public.can_view_history());

create policy notifications_read on public.notifications
  for select to authenticated using (recipient_id = auth.uid());

create policy device_tokens_read on public.device_tokens
  for select to authenticated using (user_id = auth.uid());

-- Политик INSERT/UPDATE/DELETE нет намеренно: прямые изменения таблиц запрещены.

-- ---------- Права на таблицы ----------
revoke all on all tables in schema public from anon, authenticated;
revoke all on all sequences in schema public from anon, authenticated;
grant select on public.guild_settings, public.profiles, public.members, public.point_requests,
                public.period_results, public.period_result_entries, public.rewards,
                public.audit_log, public.notifications, public.device_tokens
  to authenticated;

-- ---------- Права на функции ----------
revoke all on all functions in schema public from public, anon;
grant execute on all functions in schema public to authenticated;
revoke execute on function public.handle_new_user() from authenticated;

revoke all on schema private from public, anon, authenticated;
revoke all on all functions in schema private from public, anon, authenticated;

-- ---------- Realtime (синхронизация между устройствами) ----------
do $$
declare
  v_table text;
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    foreach v_table in array array['notifications', 'point_requests', 'rewards', 'period_results', 'members'] loop
      if not exists (select 1 from pg_publication_tables
                     where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = v_table) then
        execute format('alter publication supabase_realtime add table public.%I', v_table);
      end if;
    end loop;
  end if;
end $$;

-- >>>>> 20261214000500_search_path.sql
-- Фиксированный search_path для служебных функций (замечание линтера Supabase 0011).
alter function private.audit_log_immutable() set search_path = public, pg_temp;
alter function private.clean_text(text,integer) set search_path = public, pg_temp;
alter function private.fmt(bigint) set search_path = public, pg_temp;
alter function private.month_name(date,boolean) set search_path = public, pg_temp;
alter function private.month_start(date) set search_path = public, pg_temp;
alter function private.period_acc(public.period_type,date) set search_path = public, pg_temp;
alter function private.period_end(public.period_type,date) set search_path = public, pg_temp;
alter function private.period_title(public.period_type,date) set search_path = public, pg_temp;
alter function private.points_text(bigint) set search_path = public, pg_temp;
alter function private.require_auth() set search_path = public, pg_temp;
alter function private.reward_label(public.reward_type) set search_path = public, pg_temp;
alter function private.role_label(public.guild_role) set search_path = public, pg_temp;
alter function private.status_label(public.request_status) set search_path = public, pg_temp;
alter function private.week_start(date) set search_path = public, pg_temp;

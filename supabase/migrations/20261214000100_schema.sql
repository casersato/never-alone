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

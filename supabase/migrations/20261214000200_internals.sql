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

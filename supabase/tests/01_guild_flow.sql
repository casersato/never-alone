-- =====================================================================
-- NEVER ALONE — сквозные тесты базы данных (роли, начисления, рейтинги,
-- архив, награды, аудит, импорт). Запуск: scripts/test_db.sh
-- =====================================================================
\set ON_ERROR_STOP 1
\set QUIET 1
\o /dev/null

\set as_super 'reset role; set "request.jwt.claim.sub" = '''';'
\set as_anon  'reset role; set "request.jwt.claim.sub" = ''''; set role anon;'
\set as_l     'reset role; set "request.jwt.claim.sub" = ''00000000-0000-0000-0000-0000000000a1''; set role authenticated;'
\set as_d     'reset role; set "request.jwt.claim.sub" = ''00000000-0000-0000-0000-0000000000a2''; set role authenticated;'
\set as_o1    'reset role; set "request.jwt.claim.sub" = ''00000000-0000-0000-0000-0000000000a3''; set role authenticated;'
\set as_o2    'reset role; set "request.jwt.claim.sub" = ''00000000-0000-0000-0000-0000000000a4''; set role authenticated;'
\set as_o3    'reset role; set "request.jwt.claim.sub" = ''00000000-0000-0000-0000-0000000000a5''; set role authenticated;'
\set as_o4    'reset role; set "request.jwt.claim.sub" = ''00000000-0000-0000-0000-0000000000a6''; set role authenticated;'
\set as_m1    'reset role; set "request.jwt.claim.sub" = ''00000000-0000-0000-0000-0000000000a7''; set role authenticated;'
\set as_x     'reset role; set "request.jwt.claim.sub" = ''00000000-0000-0000-0000-0000000000a8''; set role authenticated;'

-- ---------- Подготовка ----------
:as_super
create or replace function tests.place(p_r jsonb, p_member uuid) returns int language sql as
  $$ select (e ->> 'place')::int from jsonb_array_elements(p_r -> 'rows') e where e ->> 'member_id' = p_member::text $$;
create or replace function tests.points(p_r jsonb, p_member uuid) returns bigint language sql as
  $$ select (e ->> 'points')::bigint from jsonb_array_elements(p_r -> 'rows') e where e ->> 'member_id' = p_member::text $$;
grant execute on all functions in schema tests to authenticated, anon;

update guild_settings set started_on = '2026-11-30';
set never_alone.fake_today = '2026-12-02';

insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000a1', 'leader@na.test', '{"nickname":"Eldar","game_id":"1000000001"}'),
  ('00000000-0000-0000-0000-0000000000a2', 'deputy@na.test', '{"nickname":"Deputy","game_id":"1000000002"}'),
  ('00000000-0000-0000-0000-0000000000a3', 'o1@na.test',     '{"nickname":"Officer1","game_id":"1000000003"}'),
  ('00000000-0000-0000-0000-0000000000a4', 'o2@na.test',     '{"nickname":"Officer2","game_id":"1000000004"}'),
  ('00000000-0000-0000-0000-0000000000a5', 'o3@na.test',     '{"nickname":"Officer3","game_id":"1000000005"}'),
  ('00000000-0000-0000-0000-0000000000a6', 'o4@na.test',     '{"nickname":"Officer4","game_id":"1000000006"}'),
  ('00000000-0000-0000-0000-0000000000a7', 'm1@na.test',     '{"nickname":"Member1","game_id":"1000000007"}'),
  ('00000000-0000-0000-0000-0000000000a8', 'x@na.test',      '{"nickname":"Stranger","game_id":"1000000008"}');
select tests.assert((select count(*) from profiles) = 8, 'регистрация: профили создаются автоматически');

-- ---------- 1. Регистрация и первичный лидер ----------
:as_x
select tests.assert((get_my_context() ->> 'access') = 'pending', 'новый игрок ждёт подтверждения');
select tests.assert((get_my_context() ->> 'has_leader')::boolean = false, 'лидера ещё нет');
select tests.expect_error('select get_ranking(''week'')', 'не подтверждён', 'неподтверждённый игрок не видит рейтинг');
select tests.assert((select count(*) from members) = 0, 'неподтверждённый игрок не читает участников (RLS)');

:as_l
select tests.assert((claim_leadership('Eldar', '1000000001') ->> 'role') = 'leader', 'первый пользователь становится лидером');
select tests.assert((get_my_context() ->> 'role') = 'leader', 'контекст: должность «лидер»');
:as_x
select tests.expect_error('select claim_leadership(''Hacker'', ''1999999999'')', 'уже назначен', 'второй раз стать лидером нельзя');

-- ---------- 2. Подтверждение доступа и лимиты должностей ----------
:as_l
select tests.assert(jsonb_array_length(list_access_requests()) = 7, 'лидер видит 7 заявок на доступ');
select approve_access('00000000-0000-0000-0000-0000000000a2', null, 'deputy');
select approve_access('00000000-0000-0000-0000-0000000000a3', null, 'officer');
select approve_access('00000000-0000-0000-0000-0000000000a4', null, 'officer');
select approve_access('00000000-0000-0000-0000-0000000000a5', null, 'officer');
select tests.expect_error('select approve_access(''00000000-0000-0000-0000-0000000000a6'', null, ''officer'')',
                          'Лимит офицеров', 'не больше 3 офицеров');
select approve_access('00000000-0000-0000-0000-0000000000a6', null, 'member');
select approve_access('00000000-0000-0000-0000-0000000000a7', null, 'member');
select tests.expect_error('select approve_access(''00000000-0000-0000-0000-0000000000a8'', null, ''deputy'')',
                          'Заместитель уже назначен', 'только один заместитель');
select reject_access('00000000-0000-0000-0000-0000000000a8', 'Не из нашей гильдии');
:as_x
select tests.assert((get_my_context() ->> 'access') = 'rejected', 'отклонённый игрок видит статус');
:as_d
select tests.assert((get_my_context() ->> 'role') = 'deputy', 'заместитель подтверждён');
select tests.assert(exists (select 1 from notifications where type = 'access_approved'), 'уведомление о подтверждении доступа');

-- ---------- 3. Участники ----------
:as_l
select add_member('Player' || i, (2000000000 + i)::text) from generate_series(1, 10) i;
select tests.assert((select count(*) from members where status <> 'excluded') = 17, 'в гильдии 17 участников');
select tests.expect_error('select add_member(''Dup'', ''2000000001'')', 'уже в гильдии', 'дубликат игрового ID отклоняется');
select tests.expect_error('select add_member(''Bad'', ''12ab'')', '5–15 цифр', 'неверный игровой ID отклоняется');
select tests.expect_error('select add_member(''Boss2'', ''2000000099'', ''leader'')', 'Лидер в гильдии один', 'второго лидера добавить нельзя');
:as_o1
select tests.expect_error('select add_member(''Sneaky'', ''2000000098'')', 'Недостаточно прав', 'офицер не может добавлять участников');

:as_super
select id as p1 from members where game_id = '2000000001' \gset
select id as p2 from members where game_id = '2000000002' \gset
select id as p3 from members where game_id = '2000000003' \gset
select id as p4 from members where game_id = '2000000004' \gset
select id as m_l from members where game_id = '1000000001' \gset
select id as m_d from members where game_id = '1000000002' \gset
select id as m_o1 from members where game_id = '1000000003' \gset
select id as m_o3 from members where game_id = '1000000005' \gset
select id as m_o4 from members where game_id = '1000000006' \gset
select id as m_m1 from members where game_id = '1000000007' \gset

-- ---------- 4. Заявки на начисление ----------
:as_o1
select submit_point_request(:'p1', 1500, '2026-12-01', 'Ивент', 'c0000000-0000-0000-0000-000000000001') ->> 'id' as r1 \gset
select tests.assert((select status from point_requests where id = :'r1') = 'pending', 'заявка офицера создана (pending)');
select tests.assert((submit_point_request(:'p1', 1500, '2026-12-01', 'Ивент', 'c0000000-0000-0000-0000-000000000001') ->> 'id') = :'r1',
                    'повторная отправка с тем же ключом возвращает ту же заявку');
select tests.assert((select count(*) from point_requests where member_id = :'p1') = 1, 'дубликат при повторной отправке не создан');
select tests.expect_error(format('select submit_point_request(%L, 1500, ''2026-12-01'')', :'p1'), 'Похожая заявка',
                          'похожая заявка требует подтверждения');
select submit_point_request(:'p1', 1500, '2026-12-01', 'точно второй раз', null, true) ->> 'id' as r_dup \gset
select tests.expect_error(format('select submit_point_request(%L, 100, ''2026-12-25'')', :'p1'), 'в будущем', 'дата в будущем запрещена');
select tests.expect_error(format('select submit_point_request(%L, 0, ''2026-12-01'')', :'p1'), 'от 1 до', 'ноль очков запрещён');
select tests.expect_error(format('select approve_point_request(%L)', :'r1'), 'Недостаточно прав', 'офицер не может одобрять');
select tests.assert((select count(*) from point_requests) = 2, 'офицер видит свои заявки');
:as_o2
select tests.assert((select count(*) from point_requests) = 0, 'другой офицер не видит чужие заявки на одобрении');
select tests.assert(jsonb_array_length(list_point_requests()) = 0, 'list_point_requests скрывает чужие заявки');
:as_d
select tests.assert((select count(*) from point_requests) = 2, 'заместитель видит все заявки');
select tests.expect_error(format('select approve_point_request(%L)', :'r1'), 'Недостаточно прав', 'заместитель не может одобрять');
select submit_point_request(:'p2', 2000, '2026-12-02', 'от заместителя') ->> 'id' as r2 \gset
:as_m1
select tests.expect_error(format('select submit_point_request(%L, 100, ''2026-12-02'')', :'p1'), 'Недостаточно прав',
                          'обычный участник не может начислять');
select tests.assert((select count(*) from point_requests) = 0, 'участник не видит неодобренные заявки');
:as_l
select tests.assert((select count(*) from notifications where type = 'request_pending') = 3, 'лидер получил уведомления о 3 заявках');
select tests.assert((get_dashboard() ->> 'pending_requests')::int = 3, 'на главной панели 3 ожидающие заявки');

-- ---------- 5. Одобрение, отклонение, защита от повторного применения ----------
:as_l
select approve_point_request(:'r1');
select tests.assert((select status from point_requests where id = :'r1') = 'approved', 'лидер одобрил заявку');
select tests.assert((select reviewed_by_name from point_requests where id = :'r1') = 'Eldar', 'сохранено, кто одобрил');
select tests.expect_error(format('select approve_point_request(%L)', :'r1'), 'уже обработана', 'повторное одобрение невозможно');
select tests.expect_error(format('select reject_point_request(%L)', :'r1'), 'уже обработана', 'одобренную заявку нельзя отклонить');
select reject_point_request(:'r_dup', 'Дубликат');
select approve_point_request(:'r2');
:as_o1
select tests.assert(exists (select 1 from notifications where type = 'request_approved'), 'автор получил уведомление об одобрении');
select tests.assert(exists (select 1 from notifications where type = 'request_rejected' and body like '%Дубликат%'),
                    'автор получил уведомление об отклонении с причиной');
:as_m1
select tests.assert((select count(*) from point_requests) = 2, 'участники видят одобренные начисления');

-- ---------- 6. Защита таблиц ----------
:as_l
select tests.expect_error(format('update point_requests set points = 999999 where id = %L', :'r1'), 'permission denied',
                          'прямое изменение очков запрещено даже лидеру');
select tests.expect_error('insert into members (nickname, game_id) values (''Hack'', ''3000000009'')', 'permission denied',
                          'прямое добавление участников запрещено');
select tests.expect_error('delete from audit_log', 'permission denied', 'удаление журнала через API запрещено');
select tests.expect_error('update guild_settings set min_activity_points = 0', 'permission denied', 'прямое изменение настроек запрещено');
:as_anon
select tests.expect_error('select get_ranking(''week'')', 'permission denied|Требуется вход', 'аноним не вызывает API');
select tests.expect_error('select count(*) from members', 'permission denied', 'аноним не читает таблицы');
:as_super
select tests.expect_error(format('update point_requests set points = 1 where id = %L', :'r1'), 'уже обработана',
                          'даже администратор не может изменить одобренную операцию');
select tests.expect_error(format('delete from point_requests where id = %L', :'r1'), 'нельзя удалять', 'операции нельзя удалять');
select tests.expect_error('update audit_log set summary = ''x''', 'нельзя изменять', 'журнал аудита неизменяем');
select tests.expect_error('delete from audit_log', 'нельзя изменять', 'журнал аудита нельзя удалить');
select tests.expect_error('truncate audit_log', 'нельзя изменять', 'журнал аудита нельзя очистить');

-- ---------- 7. Рейтинги и ничьи ----------
:as_l
select submit_point_request(:'p3', 2000, '2026-11-30', 'ноябрьские', null, false, true);
select tests.assert((select status from point_requests where member_id = :'p3') = 'approved', 'лидер может начислить с мгновенным одобрением');
select tests.assert(tests.place(get_ranking('week'), :'p2') = 1, 'неделя: P2 на 1 месте');
select tests.assert(tests.place(get_ranking('week'), :'p3') = 1, 'неделя: P3 тоже на 1 месте (ничья)');
select tests.assert((select (e ->> 'is_tie')::boolean from jsonb_array_elements(get_ranking('week') -> 'rows') e
                     where e ->> 'member_id' = :'p3'), 'ничья отмечена');
select tests.assert(tests.place(get_ranking('week'), :'p1') = 3, 'неделя: P1 на 3 месте');
select tests.assert(jsonb_array_length(get_ranking('week') -> 'rows') = 17, 'полный список: все 17 участников');
select tests.assert(tests.points(get_ranking('month'), :'p3') = 0, 'декабрь: очки за 30 ноября не входят');
select tests.assert(tests.points(get_ranking('month', '2026-11-15'), :'p3') = 2000, 'ноябрь: очки за 30 ноября входят');
select tests.assert(tests.points(get_ranking('all'), :'p2') = 2000, 'общий рейтинг');
select tests.assert(jsonb_array_length(get_dashboard() -> 'top_week') = 3, 'ТОП-10 недели: только игроки с очками');

-- ---------- 8. Конец недели: архив, предварительный победитель, ничья ----------
:as_super
set never_alone.fake_today = '2026-12-08';
:as_l
select submit_point_request(:'p4', 500, '2026-12-06', 'воскресенье', null, false, true);
select submit_point_request(:'p2', 300, '2026-12-07', 'понедельник', null, false, true);
select tests.assert(tests.points(get_ranking('week'), :'p2') = 300, 'новая неделя началась с нуля');
select tests.assert(tests.points(get_ranking('week', '2026-12-06'), :'p4') = 500, 'воскресенье входит в прошлую неделю');
select tests.assert(tests.points(get_ranking('week'), :'p4') = 0, 'воскресные очки не попали в новую неделю');
select tests.assert(close_due_periods() = 2, 'закрыты прошлая неделя и ноябрь');
select tests.assert(close_due_periods() = 0, 'повторное закрытие ничего не создаёт');
select id as wk1 from period_results where period_type = 'week' and period_start = '2026-11-30' \gset
select id as nov from period_results where period_type = 'month' and period_start = '2026-11-01' \gset
select tests.assert((select status from period_results where id = :'wk1') = 'pending_review', 'неделя ждёт решения лидера');
select tests.assert((select is_tie from period_results where id = :'wk1'), 'неделя: ничья P2/P3 зафиксирована');
select tests.assert((select array_length(candidate_ids, 1) from period_results where id = :'wk1') = 2, 'два претендента');
select tests.assert((select count(*) from period_result_entries where period_result_id = :'wk1') = 17, 'архив недели: все участники');
select tests.assert(exists (select 1 from notifications where type = 'week_closed'), 'уведомление «Завершилась неделя»');
select tests.assert(exists (select 1 from notifications where type = 'month_closed'), 'уведомление «Завершился месяц»');
select tests.assert(exists (select 1 from notifications where type = 'preliminary_winner' and body like '%ничья%'),
                    'уведомление о предварительном победителе (ничья)');

-- ---------- 9. Награды ----------
select tests.expect_error(format('select finalize_period(%L, %L)', :'wk1', :'p1'), 'только участника с наибольшим',
                          'нельзя наградить игрока не с максимумом очков');
select finalize_period(:'wk1', :'p3', 'Ничья: решение лидера');
select tests.assert((select winner_member_id from period_results where id = :'wk1') = :'p3', 'лидер утвердил победителя недели');
select tests.assert((select count(*) from rewards where member_id = :'p3' and reward_type = 'weekly_voucher' and status = 'approved') = 1,
                    'недельный ваучер зарегистрирован');
select tests.expect_error(format('select finalize_period(%L, %L)', :'wk1', :'p2'), 'уже утверждены', 'повторное утверждение невозможно');
select finalize_period(:'nov', :'p3');
select tests.assert((get_member_card(:'p3') ->> 'weekly_vouchers')::int = 1 and (get_member_card(:'p3') ->> 'monthly_vouchers')::int = 1,
                    'игрок может получить оба типа наград');
select id as rw1 from rewards where member_id = :'p3' and reward_type = 'weekly_voucher' \gset
:as_o1
select tests.expect_error(format('select mark_reward_issued(%L)', :'rw1'), 'Недостаточно прав', 'офицер не выдаёт награды');
select tests.expect_error(format('select finalize_period(%L, %L)', :'nov', :'p3'), 'Недостаточно прав', 'офицер не утверждает победителя');
:as_l
select mark_reward_issued(:'rw1', 'Выдан в игре');
select tests.assert((select status = 'issued' and issued_at is not null from rewards where id = :'rw1'), 'награда отмечена выданной с датой');
select tests.expect_error(format('select mark_reward_issued(%L)', :'rw1'), 'уже отмечена', 'повторная выдача невозможна');

-- ---------- 10. Утверждённый период заблокирован ----------
:as_o1
select tests.expect_error(format('select submit_point_request(%L, 100, ''2026-12-03'')', :'p1'), 'уже утверждены',
                          'офицер не может начислить за утверждённую неделю');
:as_l
select submit_point_request(:'p1', 100, '2026-12-03', 'поздно') ->> 'id' as r_late \gset
select tests.expect_error(format('select approve_point_request(%L)', :'r_late'), 'уже утверждены',
                          'одобрение в утверждённый период требует подтверждения');
select approve_point_request(:'r_late', true);
select tests.assert((select points from period_result_entries where period_result_id = :'wk1' and member_id = :'p1') = 1500,
                    'архив утверждённой недели не меняется');
select tests.assert(tests.points(get_ranking('all'), :'p1') = 1600, 'общий рейтинг учитывает позднее начисление');

-- ---------- 11. Корректировка одобренной операции ----------
select tests.expect_error(format('select correct_points(%L, -500, ''Ошибка'')', :'r1'), 'уже утверждены',
                          'корректировка в утверждённом периоде требует подтверждения');
select correct_points(:'r1', -500, 'Ошибка ввода', true);
select tests.assert(tests.points(get_ranking('all'), :'p1') = 1100, 'корректировка уменьшила общий счёт');
select tests.expect_error(format('select correct_points(%L, -2000, ''Слишком'', true)', :'r1'), 'меньше нуля', 'нельзя уйти в минус');
select tests.assert((select count(*) from point_requests where kind = 'correction') = 1, 'исправление сохранено отдельной операцией');
select tests.assert((select points from point_requests where id = :'r1') = 1500, 'исходная операция не переписана');

-- ---------- 12. Исключение не удаляет историю ----------
select exclude_member(:'p3', 'Неактивен');
select tests.assert((select status from members where id = :'p3') = 'excluded', 'P3 исключён');
select tests.assert((select count(*) from point_requests where member_id = :'p3') = 1, 'начисления исключённого сохранены');
select tests.assert((select count(*) from rewards where member_id = :'p3') = 2, 'награды исключённого сохранены');
select tests.assert(tests.place(get_ranking('all'), :'p3') is null, 'исключённый не в текущем рейтинге');
select tests.assert(tests.points(get_ranking('all', null, true), :'p3') = 2000, 'по запросу виден с очками');
select tests.assert((get_member_card(:'p3') -> 'member' ->> 'status') = 'excluded', 'карточка исключённого доступна');
select tests.expect_error(format('select submit_point_request(%L, 100, ''2026-12-08'')', :'p3'), 'исключён', 'исключённому нельзя начислять');
select restore_member(:'p3');
select tests.assert(tests.points(get_ranking('all'), :'p3') = 2000, 'после возвращения очки на месте');
select tests.expect_error(format('select exclude_member(%L)', :'m_l'), 'Нельзя исключить лидера', 'лидера нельзя исключить');
select tests.expect_error(format('select set_member_role(%L, ''leader'')', :'p1'), 'Передать лидерство', 'лидер назначается только передачей');

-- ---------- 13. Временная блокировка ----------
select suspend_member(:'p2', '2026-12-10', 'Нарушение');
select tests.expect_error(format('select submit_point_request(%L, 100, ''2026-12-08'')', :'p2'), 'заблокирован', 'заблокированному нельзя начислять');
select suspend_member(:'m_o1', null, 'Проверка');
:as_o1
select tests.assert((get_my_context() ->> 'access') = 'suspended', 'заблокированный офицер видит статус');
select tests.expect_error(format('select submit_point_request(%L, 100, ''2026-12-08'')', :'p1'), 'заблокирован',
                          'заблокированный офицер не может отправлять заявки');
select tests.assert(jsonb_array_length(get_ranking('week') -> 'rows') > 0, 'заблокированный может смотреть рейтинг');
:as_l
select unsuspend_member(:'m_o1');
:as_super
set never_alone.fake_today = '2026-12-11';
:as_l
select close_due_periods();
select tests.assert((select status from members where id = :'p2') = 'active', 'блокировка снята автоматически по сроку');

-- ---------- 14. Должности ----------
select tests.expect_error(format('select set_member_role(%L, ''officer'')', :'m_o4'), 'Лимит офицеров', 'четвёртого офицера быть не может');
select set_member_role(:'m_o3', 'member');
select set_member_role(:'m_o4', 'officer');
select tests.assert((select count(*) from audit_log where action = 'role_changed') = 2, 'смены должностей записаны в журнал');
:as_o4
select tests.assert((submit_point_request(:'p1', 50, '2026-12-11') ->> 'status') = 'pending', 'новый офицер может отправлять заявки');
:as_o3
select tests.expect_error(format('select submit_point_request(%L, 50, ''2026-12-11'')', :'p1'), 'Недостаточно прав',
                          'снятый с должности офицер больше не начисляет');
:as_l
begin;
select transfer_leadership(:'m_d');
select tests.assert((select role from members where id = :'m_d') = 'leader' and (select role from members where id = :'m_l') = 'deputy',
                    'передача лидерства: роли поменялись местами');
rollback;

-- ---------- 15. Журнал и уведомления: доступ ----------
:as_d
select tests.assert(jsonb_array_length(list_audit_log()) > 10, 'заместитель видит журнал действий');
:as_o1
select tests.expect_error('select list_audit_log()', 'Недостаточно прав', 'офицер не видит журнал');
select tests.assert((select count(*) from audit_log) = 0, 'офицер не читает журнал напрямую (RLS)');
select tests.assert((select count(*) from notifications where recipient_id <> auth.uid()) = 0, 'уведомления видны только получателю');

-- ---------- 16. Настройки ----------
:as_d
select tests.expect_error('select update_settings(1000)', 'Недостаточно прав', 'заместитель не меняет настройки');
:as_l
select update_settings(2500);
select tests.assert((select min_activity_points from guild_settings) = 2500, 'лидер изменил порог активности');
select tests.assert((select (e ->> 'below_min')::boolean from jsonb_array_elements(get_ranking('week') -> 'rows') e
                     where e ->> 'member_id' = :'p1'), 'ниже порога отмечается в недельном рейтинге');
select tests.expect_error('select update_settings(-5)', 'от 0', 'отрицательный порог запрещён');

-- ---------- 17. Импорт из Excel ----------
select import_members('[{"row":2,"nickname":"New1","game_id":"3000000001"},
                        {"row":3,"nickname":"New2","game_id":"3000000001"},
                        {"row":4,"nickname":"","game_id":"3000000003"},
                        {"row":5,"nickname":"Bad","game_id":"12x"},
                        {"row":6,"nickname":"Player1 renamed","game_id":"2000000001"},
                        {"row":7,"nickname":"New3","game_id":"3000000004.0","joined_on":"2026-12-01"}]'::jsonb)::text as dry \gset
select tests.assert(jsonb_array_length((:'dry')::jsonb -> 'to_insert') = 2, 'проверка импорта: 2 новых игрока');
select tests.assert(jsonb_array_length((:'dry')::jsonb -> 'errors') = 3, 'проверка импорта: 3 ошибки (дубликат, пустой ник, неверный ID)');
select tests.assert(jsonb_array_length((:'dry')::jsonb -> 'skipped') = 1, 'проверка импорта: существующий игрок пропущен');
select tests.assert((select count(*) from members where game_id like '3%') = 0, 'пробная проверка ничего не сохраняет');
select import_members('[{"row":2,"nickname":"New1","game_id":"3000000001"},
                        {"row":7,"nickname":"New3","game_id":"3000000004.0","joined_on":"2026-12-01"}]'::jsonb, false, false);
select tests.assert((select count(*) from members where game_id like '3%') = 2, 'импорт добавил 2 игроков');
select tests.assert((select joined_on from members where game_id = '3000000004') = '2026-12-01', 'дата вступления из файла');
select import_members('[{"row":2,"nickname":"Player1 renamed","game_id":"2000000001"}]'::jsonb, true, false);
select tests.assert((select nickname from members where id = :'p1') = 'Player1 renamed', 'импорт обновил никнейм');

begin;
do $$
declare i int := 0;
begin
  while (select count(*) from members where status <> 'excluded') < 55 loop
    i := i + 1;
    perform add_member('Filler' || i, (4000000000 + i)::text);
  end loop;
end $$;
select tests.assert((select count(*) from members where status <> 'excluded') = 55, 'гильдия заполнена до 55');
select tests.expect_error('select add_member(''Overflow'', ''4999999999'')', 'Гильдия заполнена', '56-й участник не добавляется');
select tests.expect_error('select import_members(''[{"nickname":"Over","game_id":"4999999998"}]''::jsonb, false, false)',
                          'превысит лимит', 'импорт сверх лимита отклоняется');
rollback;

-- ---------- 18. Конец месяца, автозакрытие пустых недель ----------
:as_super
set never_alone.fake_today = '2027-01-02';
:as_l
select close_due_periods() as closed \gset
select tests.assert(:closed = 4, 'закрыты 3 недели декабря и сам декабрь');
select tests.assert((select count(*) from period_results where auto_closed) = 2, 'пустые недели закрыты автоматически без награды');
select id as dec from period_results where period_type = 'month' and period_start = '2026-12-01' \gset
:as_o1
select submit_point_request(:'p2', 400, '2026-12-15', 'поздняя заявка') ->> 'id' as r_reopen \gset
:as_l
select approve_point_request(:'r_reopen');
select tests.assert((select status from period_results where period_type = 'week' and period_start = '2026-12-14') = 'pending_review',
                    'пустая неделя переоткрыта после позднего начисления');
select tests.assert((select top_points from period_results where id = :'dec') = 2700, 'итоги декабря пересчитаны (2 700)');
select tests.assert((select candidate_ids = array[:'p2'::uuid] from period_results where id = :'dec'), 'предварительный победитель декабря — P2');
select finalize_period(:'dec', :'p2');
select id as rw_dec from rewards where reward_type = 'monthly_voucher' and period_start = '2026-12-01' and status = 'approved' \gset
select tests.expect_error(format('select cancel_reward(%L, '''')', :'rw_dec'), 'причину', 'отмена награды требует причину');
select cancel_reward(:'rw_dec', 'Ошибка выбора');
select tests.assert((select status from period_results where id = :'dec') = 'pending_review', 'после отмены награды период снова ждёт решения');
select finalize_period(:'dec', :'p2');
select tests.assert((select count(*) from rewards where period_result_id = :'dec' and status <> 'cancelled') = 1, 'награда утверждена заново');
select tests.assert((select count(*) from rewards where period_result_id = :'dec') = 2, 'отменённая награда осталась в истории');

-- ---------- 19. Исключённый теряет доступ ----------
select exclude_member(:'m_m1', 'Ушёл');
:as_m1
select tests.assert((get_my_context() ->> 'access') = 'excluded', 'исключённый видит свой статус');
select tests.expect_error('select get_dashboard()', 'исключены', 'исключённый не видит данные гильдии');
select tests.assert((select count(*) from members) = 0, 'исключённый не читает участников');

-- ---------- 20. Главная панель и регистрация с необычными данными ----------
:as_l
select tests.assert((get_dashboard() -> 'counts' ->> 'total')::int = 18, 'панель: 18 участников в гильдии');
select tests.assert(get_dashboard() ? 'top_month' and get_dashboard() ? 'recent_points' and get_dashboard() ? 'recent_rewards',
                    'панель содержит ТОП месяца, последние начисления и награды');
:as_super
insert into auth.users (id, email, raw_user_meta_data)
values ('00000000-0000-0000-0000-0000000000b1', 'weird@na.test', jsonb_build_object('nickname', repeat('x', 300), 'game_id', 12345));
select tests.assert(exists (select 1 from profiles where id = '00000000-0000-0000-0000-0000000000b1'),
                    'регистрация с необычными данными не ломается');
select tests.assert((select count(*) from audit_log) > 40, 'журнал действий заполнен');

\o
select 'ВСЕ ТЕСТЫ БАЗЫ ПРОЙДЕНЫ' as result;

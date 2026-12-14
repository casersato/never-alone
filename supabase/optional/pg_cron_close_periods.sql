-- Необязательно. Приложение само закрывает завершившиеся недели и месяцы при
-- открытии главной панели. Этот планировщик делает то же самое по расписанию,
-- даже если в приложение никто не заходил.
--
-- 1) Supabase → Database → Extensions → включите pg_cron
-- 2) Выполните запрос ниже. 19:05 UTC = 00:05 по Asia/Almaty (UTC+5).

select cron.schedule(
  'never-alone-close-periods',
  '5 19 * * *',
  $$select private.close_due_periods()$$
);

-- Отключить: select cron.unschedule('never-alone-close-periods');

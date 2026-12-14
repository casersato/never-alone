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

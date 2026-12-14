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

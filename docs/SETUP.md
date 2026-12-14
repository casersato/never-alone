# Установка и настройка NEVER ALONE

## 1. База данных Supabase

1. Зайдите на [supabase.com](https://supabase.com) → **New project** (бесплатный план подходит).
   Регион — ближайший (например, Frankfurt или Singapore).
2. **SQL Editor → New query** → вставьте весь файл [`supabase/setup_all.sql`](../supabase/setup_all.sql) → **Run**.
   Должно быть «Success. No rows returned». Запускать один раз.
3. **Authentication → Sign In / Providers → Email** → выключите **Confirm email** и сохраните.
   Иначе каждому игроку будет приходить письмо, а бесплатный Supabase отправляет лишь несколько писем в час.
4. **Project Settings → API** (или **API Keys**): скопируйте
   - **Project URL** — `https://xxxx.supabase.co`
   - **anon public** (или **publishable**, начинается с `sb_publishable_`) — это публичный ключ, его можно встраивать в приложение.

   ⚠️ Ключ **service_role** / **secret** (`sb_secret_…`) не копируйте в приложение и никому не отправляйте.

## 2. Сборка APK в GitHub Actions

1. Репозиторий → **Settings → Secrets and variables → Actions → New repository secret**:

   | Имя | Значение |
   |---|---|
   | `SUPABASE_URL` | Project URL |
   | `SUPABASE_ANON_KEY` | anon / publishable key |
   | `ANDROID_KEYSTORE_BASE64` | ключ подписи (см. ниже) |
   | `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD` | пароли ключа |

2. **Actions → «Сборка NEVER ALONE» → Run workflow**. Через 8–12 минут:
   - APK в **Releases** (`NEVER_ALONE-v1.0.N.apk`) — ссылку можно раздать гильдии;
   - тот же APK во вкладке **Artifacts** у запуска.

**Ключ подписи** нужен, чтобы новые версии ставились поверх старых без удаления.
Создать один раз (нужна Java):

```bash
keytool -genkeypair -v -keystore release.jks -alias neveralone -keyalg RSA -keysize 2048 -validity 10000
base64 -w0 release.jks   # результат → ANDROID_KEYSTORE_BASE64
```

Без ключа сборка подписывается временным ключом — тогда перед обновлением старую версию нужно удалить
(данные не пропадут: они на сервере).

## 3. Первый запуск

1. Установите APK (разрешите установку из неизвестных источников).
2. **Регистрация**: email, пароль, никнейм, игровой ID.
3. На экране ожидания нажмите **«Я лидер гильдии»** — кнопка видна, только пока лидера нет.
4. Остальные игроки регистрируются сами, лидер подтверждает их в **Участники → Заявки на доступ**
   и назначает должность. Игроков без аккаунта можно добавить вручную или импортом из Excel.

## 4. Push-уведомления (по желанию)

Без Firebase уведомления всё равно приходят, пока приложение открыто или свернуто (realtime).
Push нужен, чтобы уведомления приходили, когда приложение закрыто.

1. [console.firebase.google.com](https://console.firebase.google.com) → новый проект → **Add app → Android**,
   package name `kz.neveralone.app`.
2. **Project settings → General**: перенесите в GitHub Secrets
   - `FIREBASE_API_KEY` — Web API Key
   - `FIREBASE_APP_ID` — App ID Android-приложения (`1:…:android:…`)
   - `FIREBASE_SENDER_ID` — Project number / Sender ID
   - `FIREBASE_PROJECT_ID` — Project ID
3. **Project settings → Service accounts → Generate new private key** — скачается JSON.
4. Supabase → **Edge Functions → Deploy new function** → имя `push`, вставьте код из
   [`supabase/functions/push/index.ts`](../supabase/functions/push/index.ts) и
   [`fcm.ts`](../supabase/functions/push/fcm.ts); отключите **Verify JWT**.
   Через CLI: `supabase functions deploy push --no-verify-jwt`.
5. **Edge Functions → Secrets**: `FCM_SERVICE_ACCOUNT` = весь JSON из шага 3,
   `PUSH_WEBHOOK_SECRET` = любая длинная случайная строка.
6. **Database → Webhooks → Create**: таблица `notifications`, событие Insert, тип *Supabase Edge Functions* → `push`,
   заголовок `x-webhook-secret` = тот же секрет. (Или SQL из [`supabase/optional/push_webhook.sql`](../supabase/optional/push_webhook.sql).)
7. Пересоберите APK (Actions → Run workflow).

Service-аккаунт Firebase и service_role Supabase живут только на сервере Supabase и в APK не попадают.

## 5. Дополнительно

- **Закрытие периодов по расписанию.** Приложение закрывает прошедшие недели и месяцы при открытии главной.
  Чтобы это происходило в 00:05 по Алматы даже без входа в приложение — [`supabase/optional/pg_cron_close_periods.sql`](../supabase/optional/pg_cron_close_periods.sql).
- **Восстановление пароля кодом.** Authentication → Emails → **Reset Password**: добавьте в шаблон строку
  `Код: {{ .Token }}`. Тогда в приложении «Забыли пароль?» → код из письма → новый пароль.
- **Потерян доступ лидера.** SQL Editor: `update members set user_id = (select id from auth.users where email = 'почта@лидера') where role = 'leader';`

## 6. Локальная разработка

```bash
flutter create --org kz.neveralone --project-name never_alone --platforms android .   # если нет папки android
python3 scripts/patch_android.py
flutter run --dart-define=SUPABASE_URL=https://xxxx.supabase.co --dart-define=SUPABASE_ANON_KEY=...
```

Тесты базы (нужен PostgreSQL 15+): `PGHOST=localhost PGUSER=postgres ./scripts/test_db.sh`.

## Частые проблемы

| Симптом | Решение |
|---|---|
| «Сервер не обновлён: выполните SQL-миграции» | Не выполнен `setup_all.sql` |
| «Email не подтверждён» | Выключите Confirm email (шаг 1.3) или откройте письмо |
| Экран «Подключение к серверу» при запуске | APK собран без `SUPABASE_URL`/`SUPABASE_ANON_KEY` в Secrets |
| «Нет доступа: аккаунт ещё не подтверждён лидером» | Лидер должен подтвердить заявку на доступ |
| Обновление не ставится поверх старой версии | Нет постоянного ключа подписи — удалите старую версию или добавьте ключ |

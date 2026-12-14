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

Сборка запускается сама при каждом изменении кода в ветке `main` (или вручную: **Actions → «Сборка NEVER ALONE» → Run workflow**).

- Адрес базы и **публичный** ключ лежат в [`config/app_defines.json`](../config/app_defines.json).
  Это publishable-ключ: его можно встраивать в приложение, данные защищают RLS и серверные функции.
  Для другого проекта Supabase замените в файле оба значения.
- Отчёт каждой сборки (логи, APK, `apksigner.jar`) — в ветке `ci-output`.

**Подпись.** Чтобы новые версии ставились поверх старых без удаления, APK подписывается постоянным ключом
(`NEVER_ALONE-signing-key.p12`, alias `neveralone`, пароль хранится у владельца отдельно). Ключ не лежит в репозитории.
Два способа:

1. Вручную: `java -jar apksigner.jar sign --ks NEVER_ALONE-signing-key.p12 --ks-key-alias neveralone --alignment-preserved --out NEVER_ALONE.apk app-release.apk`
   (`apksigner.jar` и неподписанный APK — в ветке `ci-output`).
2. Автоматически в CI: **Settings → Secrets and variables → Actions** →
   `ANDROID_KEYSTORE_BASE64` (`base64 -w0 NEVER_ALONE-signing-key.p12`) и `ANDROID_KEYSTORE_PASSWORD`.
   Тогда сборка подпишет APK сама и выложит его в **Releases**.

Без постоянного ключа APK подписан временным ключом — перед установкой такой версии старую нужно удалить
(данные не пропадут: они на сервере).

## Веб-версия (iPhone и ПК)

Та же программа работает в браузере — для iPhone (там нельзя ставить APK) и для компьютера.
Сборка (`flutter build web`) идёт вместе с APK и публикуется в ветку `gh-pages`.

1. Один раз: репозиторий → **Settings → Pages** → Source: **Deploy from a branch** →
   Branch: **gh-pages**, папка **/ (root)** → **Save**.
2. Адрес: **https://casersato.github.io/never-alone/**
3. На iPhone: открыть адрес в **Safari** → кнопка «Поделиться» → **«На экран „Домой“»** → «Добавить».
   Появится иконка NEVER ALONE, приложение открывается без адресной строки.

Аккаунты и данные общие с Android-версией. Push-уведомлений в веб-версии нет —
уведомления видны внутри приложения. Отчёт веб-сборки (лог и снимок экрана iPhone) — в ветке `ci-web`.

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
| Экран «Подключение к серверу» при запуске | APK собран без `config/app_defines.json` (адрес и ключ Supabase) |
| «Нет доступа: аккаунт ещё не подтверждён лидером» | Лидер должен подтвердить заявку на доступ |
| Обновление не ставится поверх старой версии | Нет постоянного ключа подписи — удалите старую версию или добавьте ключ |

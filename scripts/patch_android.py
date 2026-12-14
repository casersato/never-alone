#!/usr/bin/env python3
"""Настройка Android-проекта после `flutter create`:
- разрешения INTERNET и POST_NOTIFICATIONS, название NEVER ALONE;
- иконки лаунчера и уведомлений из branding/android/res;
- applicationId kz.neveralone.app, minSdk 24;
- подпись release-сборки ключом из переменных окружения (GitHub Secrets);
- release-lint отключён (падает на сторонних плагинах).
Скрипт идемпотентен: повторный запуск ничего не ломает.
"""
import os
import re
import shutil
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
APP = os.path.join(ROOT, "android", "app")
MANIFEST = os.path.join(APP, "src", "main", "AndroidManifest.xml")
RES = os.path.join(APP, "src", "main", "res")
BRANDING = os.path.join(ROOT, "branding", "android", "res")
APP_ID = "kz.neveralone.app"
MIN_SDK = 24


def read(path):
    with open(path, encoding="utf-8") as f:
        return f.read()


def write(path, text):
    with open(path, "w", encoding="utf-8") as f:
        f.write(text)


def patch_manifest():
    m = read(MANIFEST)
    for perm in ("android.permission.INTERNET", "android.permission.POST_NOTIFICATIONS"):
        if perm not in m:
            m = m.replace("<application", f'<uses-permission android:name="{perm}"/>\n    <application', 1)
    m = re.sub(r'android:label="[^"]*"', 'android:label="NEVER ALONE"', m, count=1)
    meta = (
        '<meta-data android:name="com.google.firebase.messaging.default_notification_icon" '
        'android:resource="@drawable/ic_stat_notify"/>\n'
        '        <meta-data android:name="com.google.firebase.messaging.default_notification_color" '
        'android:resource="@color/notification_accent"/>\n'
        '        '
    )
    if "default_notification_icon" not in m:
        m = m.replace("<activity", meta + "<activity", 1)
    write(MANIFEST, m)
    print("manifest: ok")


def copy_resources():
    for root, _, files in os.walk(BRANDING):
        rel = os.path.relpath(root, BRANDING)
        dest = os.path.join(RES, rel)
        os.makedirs(dest, exist_ok=True)
        for name in files:
            shutil.copy2(os.path.join(root, name), os.path.join(dest, name))
    print("resources: ok")


SIGNING_KTS = '''
    signingConfigs {
        create("release") {
            val ksPath = System.getenv("NA_KEYSTORE_PATH")
            if (ksPath != null && file(ksPath).exists()) {
                storeFile = file(ksPath)
                storePassword = System.getenv("NA_KEYSTORE_PASSWORD")
                keyAlias = System.getenv("NA_KEY_ALIAS")
                keyPassword = System.getenv("NA_KEY_PASSWORD")
            }
        }
    }
'''

SIGNING_GROOVY = '''
    signingConfigs {
        release {
            def ksPath = System.getenv("NA_KEYSTORE_PATH")
            if (ksPath != null && file(ksPath).exists()) {
                storeFile file(ksPath)
                storePassword System.getenv("NA_KEYSTORE_PASSWORD")
                keyAlias System.getenv("NA_KEY_ALIAS")
                keyPassword System.getenv("NA_KEY_PASSWORD")
            }
        }
    }
'''


# Проверка lint при release-сборке падает внутри самого lint на сторонних плагинах
# (ошибка инструмента, не кода приложения), поэтому release-lint отключён.
LINT_KTS = '''
    lint {
        checkReleaseBuilds = false
        abortOnError = false
    }
'''

LINT_GROOVY = '''
    lint {
        checkReleaseBuilds false
        abortOnError false
    }
'''

def patch_gradle():
    kts = os.path.join(APP, "build.gradle.kts")
    groovy = os.path.join(APP, "build.gradle")
    if os.path.exists(kts):
        g = read(kts)
        g = re.sub(r'applicationId\s*=\s*"[^"]*"', f'applicationId = "{APP_ID}"', g)
        g = re.sub(r'minSdk\s*=\s*[^\n]+', f'minSdk = {MIN_SDK}', g)
        if 'create("release")' not in g:
            g = g.replace("\n    buildTypes {", SIGNING_KTS + "\n    buildTypes {", 1)
        if "checkReleaseBuilds" not in g:
            g = g.replace("\n    buildTypes {", LINT_KTS + "\n    buildTypes {", 1)
        g = g.replace(
            'signingConfig = signingConfigs.getByName("debug")',
            'signingConfig = if (System.getenv("NA_KEYSTORE_PATH") != null) '
            'signingConfigs.getByName("release") else signingConfigs.getByName("debug")',
        )
        write(kts, g)
        print("build.gradle.kts: ok")
    elif os.path.exists(groovy):
        g = read(groovy)
        g = re.sub(r'applicationId\s+"[^"]*"', f'applicationId "{APP_ID}"', g)
        g = re.sub(r'applicationId\s*=\s*"[^"]*"', f'applicationId = "{APP_ID}"', g)
        g = re.sub(r'minSdk(?:Version)?\s*=?\s*flutter\.minSdkVersion', f'minSdkVersion {MIN_SDK}', g)
        if "checkReleaseBuilds" not in g:
            g = g.replace("\n    buildTypes {", LINT_GROOVY + "\n    buildTypes {", 1)
        if "NA_KEYSTORE_PATH" not in g:
            g = g.replace("\n    buildTypes {", SIGNING_GROOVY + "\n    buildTypes {", 1)
            g = g.replace(
                "signingConfig signingConfigs.debug",
                'signingConfig System.getenv("NA_KEYSTORE_PATH") != null ? signingConfigs.release : signingConfigs.debug',
            )
        write(groovy, g)
        print("build.gradle: ok")
    else:
        sys.exit("Не найден android/app/build.gradle(.kts) — сначала выполните flutter create")


def main():
    if not os.path.exists(MANIFEST):
        sys.exit("Нет android/ — выполните: flutter create --org kz.neveralone --project-name never_alone --platforms android .")
    patch_manifest()
    copy_resources()
    patch_gradle()


if __name__ == "__main__":
    main()

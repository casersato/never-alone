// Проверка веб-версии в настоящем браузере (Chrome, экран iPhone):
// приложение загружается и рисует первый кадр, сервер Supabase отвечает из браузера.
// Запуск: node ci/web_smoke.mjs <url> <screenshot.png> <config/app_defines.json>
import { readFileSync } from 'node:fs';
import puppeteer from 'puppeteer-core';

const [url, shot, configPath] = process.argv.slice(2);
const config = JSON.parse(readFileSync(configPath, 'utf8'));
const log = [];

const browser = await puppeteer.launch({
  executablePath: process.env.CHROME_PATH || '/usr/bin/google-chrome',
  headless: true,
  args: ['--no-sandbox', '--use-angle=swiftshader', '--enable-unsafe-swiftshader'],
});
try {
  const page = await browser.newPage();
  await page.setViewport({ width: 390, height: 844, deviceScaleFactor: 2, isMobile: true, hasTouch: true });
  await page.setUserAgent(
    'Mozilla/5.0 (iPhone; CPU iPhone OS 18_1 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.1 Mobile/15E148 Safari/604.1');
  page.on('console', (m) => log.push(`[console.${m.type()}] ${m.text()}`));
  page.on('pageerror', (e) => log.push(`[pageerror] ${e.message}`));
  page.on('requestfailed', (r) => log.push(`[requestfailed] ${r.url()} ${r.failure()?.errorText}`));
  page.on('response', (r) => { if (r.status() >= 400) log.push(`[http ${r.status()}] ${r.url()}`); });
  await page.evaluateOnNewDocument(() => {
    window.__firstFrame = false;
    window.addEventListener('flutter-first-frame', () => { window.__firstFrame = true; });
  });

  const t0 = Date.now();
  await page.goto(url, { waitUntil: 'load', timeout: 90000 });
  try {
    await page.waitForFunction('window.__firstFrame === true', { timeout: 90000 });
    log.push(`FIRST_FRAME ok (${((Date.now() - t0) / 1000).toFixed(1)} s)`);
  } catch {
    log.push('FIRST_FRAME timeout');
  }
  await new Promise((r) => setTimeout(r, 4000));
  await page.screenshot({ path: shot });

  // Сервер из браузера: CORS и ключ работают, вход по почте без подтверждения письмом.
  const auth = await page.evaluate(async (base, key) => {
    try {
      const res = await fetch(`${base}/auth/v1/settings`, { headers: { apikey: key } });
      const body = await res.json();
      return { status: res.status, email: body?.external?.email, autoconfirm: body?.mailer_autoconfirm, disable_signup: body?.disable_signup };
    } catch (e) {
      return { error: String(e) };
    }
  }, config.SUPABASE_URL, config.SUPABASE_ANON_KEY);
  log.push(`AUTH_SETTINGS ${JSON.stringify(auth)}`);
} finally {
  await browser.close();
  console.log(log.join('\n'));
}

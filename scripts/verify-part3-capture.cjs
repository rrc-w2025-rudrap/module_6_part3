const fs = require('node:fs');
const { chromium } = require('playwright');

const [name, view, file] = process.argv.slice(2);
const baseUrl = 'https://127.0.0.1:8080';
const appPath = '/applications/argocd/rudra-patel-module6';

async function renderFile(page) {
  await page.setContent('<body style="background:#101820;color:#f1f5f9;padding:32px"><h1></h1><pre></pre></body>');
  const contents = fs.readFileSync(file, 'utf8');
  await page.evaluate(({ title, text }) => {
    document.querySelector('h1').textContent = title;
    document.querySelector('pre').textContent = text;
  }, { title: file, text: contents });
}

async function renderArgo(page) {
  await page.goto(baseUrl, { waitUntil: 'domcontentloaded' });
  const password = page.locator('input[type="password"]');
  await password.waitFor({ timeout: 30000 });
  await page.locator('input').first().fill('admin');
  await password.fill(process.env.ARGO_PASSWORD);
  await password.press('Enter');
  await password.waitFor({ state: 'hidden', timeout: 30000 });
  if (view === 'applications') {
    await page.getByText(/applications/i).first().waitFor();
    return;
  }
  await page.goto(baseUrl + appPath, { waitUntil: 'domcontentloaded' });
  await page.getByText('Healthy', { exact: true }).first().waitFor({ timeout: 30000 });
  await page.getByText('Synced', { exact: true }).first().waitFor({ timeout: 30000 });
  if (view === 'history') {
    await page.getByText(/history and rollback/i).first().click();
  }
  if (view === 'sync') {
    await page.getByText('Sync', { exact: true }).first().click();
    await page.getByText('Synchronize', { exact: true }).first().waitFor();
  }
}

async function capture() {
  const browser = await chromium.launch();
  try {
    const page = await browser.newPage({ viewport: { width: 1500, height: 1000 } });
    if (view === 'file') {
      await renderFile(page);
    } else {
      await renderArgo(page);
    }
    await page.screenshot({ path: 'evidence/' + name + '.png', fullPage: true });
  } finally {
    await browser.close();
  }
}

capture().catch(error => {
  console.error(error.message);
  process.exitCode = 1;
});

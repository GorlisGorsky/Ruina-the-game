// Знімає HTML-сторінки в PNG (Playwright + Chromium). Викликає render_art.py.
const {chromium} = require('playwright');
const jobs = require(process.argv[2]);
(async () => {
  const browser = await chromium.launch({args: ['--allow-file-access-from-files']});
  for (const j of jobs) {
    const page = await browser.newPage({viewport: {width: j.w, height: j.h}});
    await page.goto('file://' + j.src);
    await page.evaluate(() => document.fonts.ready);
    await page.waitForTimeout(300);
    await page.screenshot({path: j.out, omitBackground: j.transparent});
    await page.close();
  }
  await browser.close();
})();

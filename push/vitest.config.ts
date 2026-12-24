import { generateKeyPairSync } from 'node:crypto';
import { cloudflareTest } from '@cloudflare/vitest-plugin';
import { defineConfig } from 'vitest/config';

// A new key for each run. No test uses the real one.
const key = generateKeyPairSync('ec', { namedCurve: 'P-256' }).privateKey.export({ type: 'pkcs8', format: 'pem' });

// The tests run in workerd, the runtime of Cloudflare Workers.
export default defineConfig({
  plugins: [
    cloudflareTest({
      wrangler: { configPath: './wrangler.jsonc' },
      miniflare: { bindings: { APNS_KEY: key.toString(), APNS_KEY_ID: 'TESTKEY000', APNS_TEAM_ID: 'TESTTEAM00' } },
    }),
  ],
  test: { include: ['test/**/*.test.ts'] },
});

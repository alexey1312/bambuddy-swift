import { env, runInDurableObject, runDurableObjectAlarm, SELF } from 'cloudflare:test';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';

const PHONE = 'a'.repeat(64);
const START = 'b'.repeat(80);
const ACTIVITY = 'c'.repeat(80);

interface Sent {
  url: string;
  headers: Headers;
  body: { aps: Record<string, any>; printer?: number };
}
let sent: Sent[] = [];
let answer: () => Response = () => new Response(null);

beforeEach(() => {
  sent = [];
  answer = () => new Response(null);
  vi.spyOn(globalThis, 'fetch').mockImplementation(async (input, init) => {
    sent.push({ url: String(input), headers: new Headers(init?.headers), body: JSON.parse(String(init?.body)) });
    return answer();
  });
});
afterEach(() => vi.restoreAllMocks());

const profile = {
  token: PHONE, language: 'ru', isSandbox: false, printers: [{ id: 7, name: 'Workshop' }],
};
let address = 0;

function call(method: string, path: string, body?: unknown, key?: string): Promise<Response> {
  const headers: Record<string, string> = { 'cf-connecting-ip': `10.0.0.${(address += 1)}` };
  if (key) headers.authorization = `Bearer ${key}`;
  return SELF.fetch(`https://push.test${path}`, {
    method, headers, body: body === undefined ? undefined : typeof body === 'string' ? body : JSON.stringify(body),
  });
}

async function register(extra = {}): Promise<{ hook: string; manage: string }> {
  const response = await call('POST', '/v1/devices', { ...profile, ...extra });
  expect(response.status).toBe(201);
  return response.json();
}

const event = (hook: string, name: string, fields = {}) =>
  call('POST', `/v1/hook/${hook}`, { event: name, printer: 'Workshop', filename: 'Vase', ...fields });

const storage = (key: string) => {
  const stub = env.DEVICE.get(env.DEVICE.idFromString(key.split('.')[0]!));
  return runInDurableObject(stub, async (_, state) => JSON.stringify([...(await state.storage.list())]));
};

describe('messages', () => {
  it('sends a finished print in the language of the phone', async () => {
    const { hook } = await register();
    expect((await event(hook, 'print_complete')).status).toBe(204);
    expect(sent).toHaveLength(1);
    expect(sent[0]!.url).toBe(`https://api.push.apple.com/3/device/${PHONE}`);
    expect(sent[0]!.headers.get('apns-topic')).toBe('dev.proteinunit.layerbay');
    expect(sent[0]!.headers.get('apns-collapse-id')).toBe('printer-7');
    expect(sent[0]!.body.printer).toBe(7);
    // The phone adds a picture from its own server. The service sends none.
    expect(sent[0]!.body.aps['mutable-content']).toBe(1);
    expect(sent[0]!.body.aps.alert).toEqual({ title: '«Vase»: печать готова', body: 'Снимите модель с принтера Workshop.' });
  });

  it('uses the test server of Apple for a debug build', async () => {
    const { hook } = await register({ isSandbox: true });
    await event(hook, 'print_failed');
    expect(sent[0]!.url).toContain('api.sandbox.push.apple.com');
  });

  it('keeps one token of the provider for many messages', async () => {
    const { hook } = await register();
    await event(hook, 'print_complete');
    await event(hook, 'print_failed');
    const [first, second] = sent.map((item) => item.headers.get('authorization'));
    expect(first).toMatch(/^bearer [\w-]+\.[\w-]+\.[\w-]+$/);
    expect(second).toBe(first);
  });

  it('forgets a phone that has no app any more', async () => {
    const { hook } = await register();
    answer = () => Response.json({ reason: 'Unregistered' }, { status: 410 });
    await event(hook, 'print_complete');
    expect((await event(hook, 'print_complete')).status).toBe(401);
    expect(sent).toHaveLength(1);
  });

  it('shows a problem only for a test message', async () => {
    const { hook } = await register();
    expect((await event(hook, 'test')).status).toBe(204);
    answer = () => Response.json({ reason: 'InvalidProviderToken' }, { status: 403 });
    expect((await event(hook, 'print_complete')).status).toBe(204);
    expect((await event(hook, 'test')).status).toBe(502);
  });

  it('has no sound in the quiet hours', async () => {
    const all = { start: 0, end: 0, zone: 'Asia/Almaty' };
    const { hook, manage } = await register({ quiet: all });
    await event(hook, 'print_complete');
    expect(sent[0]!.body.aps['interruption-level']).toBe('passive');
    expect(sent[0]!.body.aps.sound).toBeUndefined();
    // The person waits for the test message.
    await event(hook, 'test');
    expect(sent[1]!.body.aps.sound).toBe('default');
    expect((await call('PUT', '/v1/device', profile, manage)).status).toBe(204);
    await event(hook, 'print_complete');
    expect(sent[2]!.body.aps.sound).toBe('default');
  });

  it.each([{ start: 0, end: 24, zone: 'UTC' }, { start: 0, end: 0, zone: 'Moon/Base' }, 'night', null])(
    'keeps the sound with the incorrect hours %j', async (quiet) => {
      const { hook } = await register({ quiet });
      await event(hook, 'print_complete');
      expect(sent[0]!.body.aps.sound).toBe('default');
    },
  );

  it('keeps the phone after a different error', async () => {
    const { hook } = await register();
    answer = () => Response.json({ reason: 'InternalServerError' }, { status: 500 });
    await event(hook, 'print_complete');
    expect((await event(hook, 'print_complete')).status).toBe(204);
  });
});

describe('a service without a correct key', () => {
  it('answers Bambuddy and sends nothing', async () => {
    const { hook } = await register();
    const signer = env.SIGNER.get(env.SIGNER.idFromName('apple'));
    await runInDurableObject(signer, async (object, state) => {
      await state.storage.deleteAll();
      Object.assign(object, { cached: undefined, env: { ...env, APNS_KEY: 'x' } });
    });
    expect((await event(hook, 'print_complete')).status).toBe(204);
    expect(sent).toHaveLength(0);
    await runInDurableObject(signer, async (object) => void Object.assign(object, { env }));
  });
});

describe('Live Activity', () => {
  it('starts while the app is closed', async () => {
    const { hook } = await register({ startToken: START });
    await event(hook, 'print_start', { estimated_time: '1h 0m' });
    const { aps } = sent[0]!.body;
    expect(sent[0]!.url).toContain(START);
    expect(sent[0]!.headers.get('apns-topic')).toBe('dev.proteinunit.layerbay.push-type.liveactivity');
    expect(aps.event).toBe('start');
    expect(aps['attributes-type']).toBe('PrintAttributes');
    expect(aps.attributes).toEqual({ language: 'ru', printerID: 7, printerName: 'Workshop', job: 'Vase' });
    expect(aps['content-state'].phase).toBe('printing');
    // Swift counts from 2001.
    expect(aps['content-state'].end - (aps.timestamp - 978_307_200)).toBe(3600);
  });

  it('gets the progress, a pause and the end', async () => {
    const { hook, manage } = await register({ startToken: START });
    const put = await call('PUT', '/v1/device/activity', { printer: 'Workshop', token: ACTIVITY, progress: 12 }, manage);
    expect(put.status).toBe(204);
    await event(hook, 'print_start');
    await event(hook, 'print_progress', { progress: '55', remaining_time: '30m' });
    await event(hook, 'print_paused', { reason: 'Pause in the file' });
    await event(hook, 'print_complete');
    const activity = sent.filter((item) => item.headers.get('apns-push-type') === 'liveactivity');
    expect(activity.every((item) => item.url.endsWith(ACTIVITY))).toBe(true);
    const states = activity.map((item) => [
      item.body.aps.event, item.body.aps['content-state'].phase, item.body.aps['content-state'].progress,
    ]);
    expect(states).toEqual([
      ['update', 'printing', 0], ['update', 'printing', 55], ['update', 'paused', 55], ['end', 'finished', 100],
    ]);
    expect(activity.map((item) => item.headers.get('apns-priority'))).toEqual(['10', '5', '10', '10']);
    sent = [];
    await event(hook, 'print_progress', { progress: '60' });
    expect(sent).toHaveLength(0);
  });

  it('gets a step of the helper without a message', async () => {
    const { hook, manage } = await register();
    await call('PUT', '/v1/device/activity', { printer: 'Workshop', token: ACTIVITY }, manage);
    const message = JSON.stringify({ layerbay: 1, printer: 'Workshop', job: 'Vase', progress: 35, layer: 9, layers: 30 });
    await call('POST', `/v1/hook/${hook}`, { event: 'app:Helper', title: 'Layerbay', message });
    expect(sent).toHaveLength(1);
    expect(sent[0]!.headers.get('apns-priority')).toBe('5');
    expect(sent[0]!.body.aps['content-state']).toMatchObject({ phase: 'printing', progress: 35, layer: 9, totalLayers: 30 });
  });

  it('disappears immediately after a stop', async () => {
    const { hook, manage } = await register();
    await call('PUT', '/v1/device/activity', { printer: 'Workshop', token: ACTIVITY }, manage);
    await event(hook, 'print_stopped');
    expect(sent).toHaveLength(1);
    expect(sent[0]!.body.aps['dismissal-date']).toBe(sent[0]!.body.aps.timestamp);
  });

  it('does not start for an unknown printer', async () => {
    const { hook } = await register({ startToken: START });
    await event(hook, 'print_start', { printer: 'Other' });
    expect(sent).toHaveLength(0);
  });
});

describe('privacy and access', () => {
  it('stores no name of a printer, no name of a print and no secret', async () => {
    const { hook, manage } = await register({ startToken: START });
    await call('PUT', '/v1/device/activity', { printer: 'Workshop', token: ACTIVITY }, manage);
    await event(hook, 'print_progress', { progress: '50' });
    const stored = await storage(hook);
    expect(stored).toContain(PHONE);
    for (const word of ['Workshop', 'Vase', hook.split('.')[1]!, manage.split('.')[1]!]) expect(stored).not.toContain(word);
  });

  it('refuses each wrong secret', async () => {
    const { hook, manage } = await register();
    const id = hook.split('.')[0];
    expect((await event(manage, 'print_complete')).status).toBe(401);
    expect((await event(`${id}.${'0'.repeat(64)}`, 'print_complete')).status).toBe(401);
    expect((await event('nothing', 'print_complete')).status).toBe(404);
    expect((await event(`${'0'.repeat(64)}.x`, 'print_complete')).status).toBe(404);
    expect((await call('DELETE', '/v1/device', undefined, hook)).status).toBe(401);
    expect((await call('PUT', '/v1/device', profile)).status).toBe(401);
    expect(sent).toHaveLength(0);
  });

  it('removes a phone', async () => {
    const { hook, manage } = await register();
    expect((await call('DELETE', '/v1/device', undefined, manage)).status).toBe(204);
    expect(await storage(hook)).toBe('[]');
    expect((await event(hook, 'print_complete')).status).toBe(401);
  });

  it('changes the language and the printers', async () => {
    const { hook, manage } = await register();
    const changed = { ...profile, language: 'en', printers: [{ id: 9, name: 'Office' }] };
    expect((await call('PUT', '/v1/device', changed, manage)).status).toBe(204);
    await event(hook, 'print_complete', { printer: 'Office' });
    expect(sent[0]!.body.printer).toBe(9);
    expect(sent[0]!.body.aps.alert.title).toBe('“Vase” is ready');
  });

  it('forgets a phone after a long time without the app', async () => {
    const { hook } = await register();
    await runDurableObjectAlarm(env.DEVICE.get(env.DEVICE.idFromString(hook.split('.')[0]!)));
    expect((await event(hook, 'print_complete')).status).toBe(401);
  });

  it.each([{ token: 'x' }, { token: PHONE }, { ...profile, startToken: 5 }, 'text', { ...profile, extra: 'x'.repeat(70_000) }])(
    'refuses an incorrect phone', async (body) => { expect((await call('POST', '/v1/devices', body)).status).toBe(400); },
  );

  it('answers an event without a meaning with success', async () => {
    const { hook } = await register();
    expect((await event(hook, 'filament_low')).status).toBe(204);
    expect(sent).toHaveLength(0);
  });

  it('limits the events of one phone and the new phones of one address', async () => {
    const { hook } = await register();
    const events = await Promise.all(Array.from({ length: 70 }, () => event(hook, 'filament_low')));
    expect(events.some((response) => response.status === 429)).toBe(true);
    const phones = await Promise.all(Array.from({ length: 8 }, () =>
      SELF.fetch('https://push.test/v1/devices', {
        method: 'POST', headers: { 'cf-connecting-ip': '192.0.2.1' }, body: JSON.stringify(profile),
      })));
    expect(phones.some((response) => response.status === 429)).toBe(true);
  });
});

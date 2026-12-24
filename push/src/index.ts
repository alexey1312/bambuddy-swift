import type { Profile, Quiet } from './device';
import { readEvent } from './events';

export { Signer } from './apns';
export { Device } from './device';

const MAX_BODY_BYTES = 64 * 1024;
const LANGUAGES = new Set(['en', 'ru', 'kk']);

/**
 * POST   /v1/devices          the app adds a phone and gets two secrets
 * PUT    /v1/device           the app changes the token, the language or the printers
 * PUT    /v1/device/activity  the app gives the token of a Live Activity
 * DELETE /v1/device           the app removes the phone
 * POST   /v1/hook/{secret}    Bambuddy sends an event
 */
export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    const path = new URL(request.url).pathname;
    const route = `${request.method} ${path}`;
    if (request.method === 'POST' && path.startsWith('/v1/hook/')) return hook(request, env, path.slice(9));
    if (route === 'POST /v1/devices') return create(request, env);
    if (path !== '/v1/device' && path !== '/v1/device/activity') return refuse(404, 'Not found.');

    const access = find(env, request.headers.get('authorization')?.replace(/^Bearer /, '') ?? '');
    if (!access) return refuse(401, 'Unknown phone.');
    if (!(await isPermitted(env.REQUESTS, access.id))) return refuse(429, 'Too many requests.');
    if (route === 'DELETE /v1/device') return done(await access.device.remove(access.secret));
    const body = await read(request);
    if (route === 'PUT /v1/device') {
      const profile = readProfile(body);
      return profile ? done(await access.device.update(access.secret, profile)) : refuse(400, 'Incorrect phone.');
    }
    if (route === 'PUT /v1/device/activity') {
      const { printer, token, progress } = (body ?? {}) as Record<string, unknown>;
      if (typeof printer !== 'string' || (token !== null && !isToken(token))) return refuse(400, 'Incorrect activity.');
      const part = typeof progress === 'number' ? Math.min(Math.max(Math.floor(progress), 0), 100) : 0;
      return done(await access.device.setActivity(access.secret, printer, token as string | null, part));
    }
    return refuse(405, 'Method not allowed.');
  },
} satisfies ExportedHandler<Env>;

async function create(request: Request, env: Env): Promise<Response> {
  if (!(await isPermitted(env.NEW_DEVICES, request.headers.get('cf-connecting-ip') ?? 'unknown'))) {
    return refuse(429, 'Too many requests.');
  }
  const profile = readProfile(await read(request));
  if (!profile) return refuse(400, 'Incorrect phone.');
  const id = env.DEVICE.newUniqueId();
  const [hook, manage] = [secret(), secret()];
  await env.DEVICE.get(id).create(profile, hook, manage);
  return Response.json({ hook: `${id}.${hook}`, manage: `${id}.${manage}` }, { status: 201 });
}

async function hook(request: Request, env: Env, key: string): Promise<Response> {
  const access = find(env, key);
  if (!access) return refuse(404, 'Not found.');
  if (!(await isPermitted(env.REQUESTS, access.id))) return refuse(429, 'Too many requests.');
  const body = await read(request);
  if (body === null) return refuse(400, 'Incorrect event.');
  const event = readEvent(body);
  // An event without a meaning for the app is not an error: Bambuddy must not repeat it.
  if (!event) return new Response(null, { status: 204 });
  const result = await access.device.receive(access.secret, event);
  // The user waits for a test message, so its answer shows a problem. Other events must not disturb Bambuddy.
  if (result === 'refused' && event.kind === 'test') return refuse(502, 'Apple refused the message.');
  return done(result !== 'unknown');
}

function find(env: Env, key: string) {
  const [id, secret, rest] = key.split('.');
  if (!id || !secret || rest !== undefined || !/^[0-9a-f]{64}$/.test(id)) return null;
  try {
    return { id, secret, device: env.DEVICE.get(env.DEVICE.idFromString(id)) };
  } catch {
    // This identifier does not come from this service.
    return null;
  }
}

function readProfile(body: unknown): Profile | null {
  const fields = (body ?? {}) as Record<string, unknown>;
  const { token, startToken, language, printers } = fields;
  if (!isToken(token) || (startToken !== undefined && !isToken(startToken))) return null;
  if (!Array.isArray(printers) || printers.length > 100) return null;
  const list = printers.flatMap((item: { id?: unknown; name?: unknown }) =>
    Number.isInteger(item?.id) && typeof item?.name === 'string' ? [{ id: item.id as number, name: item.name }] : [],
  );
  return {
    token,
    startToken,
    isSandbox: fields.isSandbox === true,
    language: typeof language === 'string' && LANGUAGES.has(language) ? language : 'en',
    printers: list,
    quiet: readQuiet(fields.quiet),
  };
}

/** Incorrect hours are no reason to refuse the phone: its messages have their sound. */
function readQuiet(value: unknown): Quiet | undefined {
  const { start, end, zone } = (value ?? {}) as Record<string, unknown>;
  if (!isHour(start) || !isHour(end) || typeof zone !== 'string' || zone.length > 64) return undefined;
  try {
    new Intl.DateTimeFormat('en', { timeZone: zone });
  } catch {
    return undefined;
  }
  return { start, end, zone };
}

function isHour(value: unknown): value is number {
  return Number.isInteger(value) && (value as number) >= 0 && (value as number) <= 23;
}

/** A token of Apple is hexadecimal. Its length can change. */
function isToken(value: unknown): value is string {
  return typeof value === 'string' && /^[0-9a-f]{32,512}$/.test(value);
}

async function isPermitted(limit: RateLimit, key: string): Promise<boolean> {
  return (await limit.limit({ key })).success;
}

/** Returns null for a body that is too large or has no JSON. */
async function read(request: Request): Promise<unknown> {
  if (Number(request.headers.get('content-length') ?? 0) > MAX_BODY_BYTES) return null;
  const text = await request.text();
  if (text.length > MAX_BODY_BYTES) return null;
  try {
    return JSON.parse(text);
  } catch {
    return null;
  }
}

function secret(): string {
  return [...crypto.getRandomValues(new Uint8Array(32))].map((byte) => byte.toString(16).padStart(2, '0')).join('');
}

function done(isKnown: boolean): Response {
  return isKnown ? new Response(null, { status: 204 }) : refuse(401, 'Unknown phone.');
}

function refuse(status: number, detail: string): Response {
  return Response.json({ detail }, { status });
}

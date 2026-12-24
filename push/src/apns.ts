import { DurableObject } from 'cloudflare:workers';

export interface Push {
  token: string;
  isSandbox: boolean;
  type: 'alert' | 'liveactivity';
  /** 10 arrives immediately. 5 saves the battery and has no limit for a Live Activity. */
  priority: 5 | 10;
  /** A new message with the same identifier replaces the old one. */
  collapse?: string;
  /** The time in seconds after which the message has no value. */
  expires?: number;
  payload: unknown;
}

/** `gone` says that the token never works again. */
export type Result = 'sent' | 'gone' | 'failed';

const GONE = new Set(['Unregistered', 'BadDeviceToken', 'DeviceTokenNotForTopic', 'ExpiredToken']);

export async function send(env: Env, push: Push): Promise<Result> {
  const host = push.isSandbox ? 'api.sandbox.push.apple.com' : 'api.push.apple.com';
  try {
    const signer = env.SIGNER.get(env.SIGNER.idFromName('apple'));
    const headers: Record<string, string> = {
      authorization: `bearer ${await signer.token()}`,
      'apns-topic': push.type === 'alert' ? env.BUNDLE_ID : `${env.BUNDLE_ID}.push-type.liveactivity`,
      'apns-push-type': push.type,
      'apns-priority': String(push.priority),
      'apns-expiration': String(push.expires ?? Math.floor(Date.now() / 1000) + 3600),
    };
    if (push.collapse) headers['apns-collapse-id'] = push.collapse;
    const answer = await fetch(`https://${host}/3/device/${push.token}`, {
      method: 'POST',
      headers,
      body: JSON.stringify(push.payload),
    });
    if (answer.ok) {
      await answer.body?.cancel();
      return 'sent';
    }
    const { reason } = await answer.json<{ reason?: string }>();
    return reason && GONE.has(reason) ? 'gone' : 'failed';
  } catch {
    return 'failed';
  }
}

const base64 = (data: ArrayBuffer | Uint8Array): string =>
  btoa(String.fromCharCode(...new Uint8Array(data)))
    .replaceAll('+', '-')
    .replaceAll('/', '_')
    .replaceAll('=', '');

const encode = (value: unknown): string => base64(new TextEncoder().encode(JSON.stringify(value)));

/**
 * Makes the token that shows to Apple who sends.
 * Apple refuses a provider that changes its token more than one time in 20 minutes, so one object keeps it.
 */
export class Signer extends DurableObject<Env> {
  private cached?: { value: string; date: number };

  async token(): Promise<string> {
    const now = Math.floor(Date.now() / 1000);
    this.cached ??= await this.ctx.storage.get('token');
    // Apple refuses a token that is older than one hour.
    if (this.cached && now - this.cached.date < 45 * 60) return this.cached.value;
    const der = Uint8Array.from(atob(this.env.APNS_KEY.replace(/-----[^-]+-----|\s/g, '')), (c) => c.charCodeAt(0));
    const algorithm = { name: 'ECDSA', namedCurve: 'P-256' };
    const key = await crypto.subtle.importKey('pkcs8', der, algorithm, false, ['sign']);
    const head = `${encode({ alg: 'ES256', kid: this.env.APNS_KEY_ID })}.${encode({ iss: this.env.APNS_TEAM_ID, iat: now })}`;
    const signature = await crypto.subtle.sign({ name: 'ECDSA', hash: 'SHA-256' }, key, new TextEncoder().encode(head));
    this.cached = { value: `${head}.${base64(signature)}`, date: now };
    await this.ctx.storage.put('token', this.cached);
    return this.cached.value;
  }
}

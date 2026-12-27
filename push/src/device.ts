import { DurableObject } from 'cloudflare:workers';
import { send, type Push } from './apns';
import { message, type Phase, type PrintEvent } from './events';

/** What the app tells about itself. The names of the printers do not stay here: only their hashes do. */
export interface Profile {
  token: string;
  isSandbox: boolean;
  language: string;
  printers: { id: number; name: string }[];
  /** Apple starts a Live Activity with this token while the app is closed. */
  startToken?: string;
  /** In these hours, a message has no sound. */
  quiet?: Quiet;
}

/** Hours from 0 to 23 in the time zone of the phone. The end can be on the next day. */
export interface Quiet {
  start: number;
  end: number;
  zone: string;
}

interface Stored {
  token: string;
  isSandbox: boolean;
  language: string;
  printers: Record<string, number>;
  startToken?: string;
  quiet?: Quiet;
  hookHash: string;
  manageHash: string;
}

/** The token of a Live Activity with the last progress: a pause does not tell the progress. */
interface Activity {
  token: string;
  progress: number;
}

/** After half a year without a start of the app, this object removes its data. */
const LIFETIME = 180 * 24 * 3600 * 1000;
/** Swift counts the seconds from 2001 and not from 1970. */
const SWIFT_EPOCH = 978_307_200;

/** One phone. */
export class Device extends DurableObject<Env> {
  async create(profile: Profile, hook: string, manage: string): Promise<void> {
    const [hookHash, manageHash] = await Promise.all([hash(hook), hash(manage)]);
    await this.write(profile, hookHash, manageHash);
  }

  /** Each method returns false for a wrong secret and for a phone that does not exist. */
  async update(manage: string, profile: Profile): Promise<boolean> {
    const device = await this.open(manage, 'manageHash');
    if (!device) return false;
    await this.write(profile, device.hookHash, device.manageHash);
    return true;
  }

  async setActivity(manage: string, printer: string, token: string | null, progress: number): Promise<boolean> {
    if (!(await this.open(manage, 'manageHash'))) return false;
    const name = await this.activityName(printer);
    if (token) await this.ctx.storage.put<Activity>(name, { token, progress });
    else await this.ctx.storage.delete(name);
    return true;
  }

  async remove(manage: string): Promise<boolean> {
    if (!(await this.open(manage, 'manageHash'))) return false;
    await this.forget();
    return true;
  }

  /** `refused` says that Apple did not take the message. */
  async receive(hook: string, event: PrintEvent): Promise<'done' | 'unknown' | 'refused'> {
    const device = await this.open(hook, 'hookHash');
    if (!device) return 'unknown';
    const results = await Promise.all([this.sendMessage(device, event), this.sendActivity(device, event)]);
    if (results[0] === 'gone') await this.forget();
    return results[0] === 'sent' ? 'done' : 'refused';
  }

  override async alarm(): Promise<void> {
    await this.forget();
  }

  private async sendMessage(device: Stored, event: PrintEvent) {
    const words = message(event, device.language);
    if (!words) return 'sent';
    const printer = device.printers[await this.hashName(event.printer)];
    // The person waits for a test message, so it always has its sound.
    const isQuiet = event.kind !== 'test' && device.quiet !== undefined && isQuietAt(device.quiet, new Date());
    return send(this.env, {
      token: device.token,
      isSandbox: device.isSandbox,
      type: 'alert',
      priority: 10,
      collapse: printer === undefined ? undefined : `printer-${printer}`,
      // A finished print has a value for one day, also when the phone was off.
      expires: Math.floor(Date.now() / 1000) + 24 * 3600,
      payload: {
        // The phone adds the picture of its own server before it shows the message.
        aps: { alert: words, ...(printer === undefined ? {} : { 'mutable-content': 1 }), ...(isQuiet ? { 'interruption-level': 'passive' } : { sound: 'default' }) },
        printer,
      },
    });
  }

  private async sendActivity(device: Stored, event: PrintEvent): Promise<void> {
    const name = await this.activityName(event.printer);
    const activity = await this.ctx.storage.get<Activity>(name);
    if (!activity) return event.kind === 'start' ? this.startActivity(device, event) : undefined;
    const phase = phaseOf(event);
    if (!phase) return;
    const isEnd = phase === 'finished' || phase === 'failed' || event.kind === 'stopped';
    const now = Math.floor(Date.now() / 1000);
    const state = contentState(phase, event, now, activity.progress);
    const push: Push = {
      token: activity.token,
      isSandbox: device.isSandbox,
      type: 'liveactivity',
      priority: event.kind === 'progress' ? 5 : 10,
      payload: {
        aps: {
          timestamp: now,
          event: isEnd ? 'end' : 'update',
          'content-state': state,
          ...(isEnd ? { 'dismissal-date': event.kind === 'stopped' ? now : now + 3600 } : staleDate(event, now)),
        },
      },
    };
    const result = await send(this.env, push);
    if (isEnd || result === 'gone') await this.ctx.storage.delete(name);
    else await this.ctx.storage.put<Activity>(name, { token: activity.token, progress: state.progress });
  }

  private async startActivity(device: Stored, event: PrintEvent): Promise<void> {
    const printer = device.printers[await this.hashName(event.printer)];
    if (!device.startToken || printer === undefined) return;
    const now = Math.floor(Date.now() / 1000);
    await send(this.env, {
      token: device.startToken,
      isSandbox: device.isSandbox,
      type: 'liveactivity',
      priority: 10,
      payload: {
        aps: {
          timestamp: now,
          event: 'start',
          'attributes-type': 'PrintAttributes',
          attributes: { language: device.language, printerID: printer, printerName: event.printer, job: event.job },
          'content-state': contentState('printing', event, now, 0),
          alert: { title: event.job, body: event.printer },
          ...staleDate(event, now),
        },
      },
    });
  }

  private async open(secret: string, field: 'hookHash' | 'manageHash'): Promise<Stored | null> {
    const device = await this.ctx.storage.get<Stored>('device');
    if (!device) return null;
    const [given, wanted] = [new TextEncoder().encode(await hash(secret)), new TextEncoder().encode(device[field])];
    return crypto.subtle.timingSafeEqual(given, wanted) ? device : null;
  }

  private async write(profile: Profile, hookHash: string, manageHash: string): Promise<void> {
    const printers: Record<string, number> = {};
    for (const printer of profile.printers) printers[await this.hashName(printer.name)] = printer.id;
    const { token, isSandbox, language, startToken, quiet } = profile;
    await this.ctx.storage.put<Stored>('device', {
      token, isSandbox, language, startToken, quiet, printers, hookHash, manageHash,
    });
    await this.ctx.storage.setAlarm(Date.now() + LIFETIME);
  }

  private async forget(): Promise<void> {
    await this.ctx.storage.deleteAlarm();
    await this.ctx.storage.deleteAll();
  }

  /** The same name has a different hash on each phone. */
  private hashName(printer: string): Promise<string> {
    return hash(`${this.ctx.id.toString()}\n${printer}`);
  }

  private async activityName(printer: string): Promise<string> {
    return `activity:${await this.hashName(printer)}`;
  }
}

/** The same start and end mean the complete day. */
export function isQuietAt(quiet: Quiet, date: Date): boolean {
  const text = new Intl.DateTimeFormat('en-GB', { hour: '2-digit', hourCycle: 'h23', timeZone: quiet.zone }).format(date);
  const hour = Number(text);
  return quiet.start < quiet.end
    ? hour >= quiet.start && hour < quiet.end
    : hour >= quiet.start || hour < quiet.end;
}

function phaseOf(event: PrintEvent): Phase | null {
  switch (event.kind) {
    case 'start':
    case 'progress':
      return 'printing';
    case 'paused':
      return 'paused';
    case 'finished':
      return 'finished';
    case 'failed':
    case 'stopped':
      return 'failed';
    default:
      return null;
  }
}

/** The form of `PrintAttributes.ContentState` in the app. */
export function contentState(phase: Phase, event: PrintEvent, now: number, last: number) {
  const date = now - SWIFT_EPOCH;
  return {
    phase,
    progress: phase === 'finished' ? 100 : event.kind === 'start' ? 0 : (event.progress ?? last),
    layer: event.layer,
    totalLayers: event.layers,
    end: phase === 'printing' && event.minutes !== undefined ? date + event.minutes * 60 : undefined,
    date,
  };
}

/** After the end time, the activity says that its value is old. */
function staleDate(event: PrintEvent, now: number): { 'stale-date'?: number } {
  return event.minutes === undefined ? {} : { 'stale-date': now + event.minutes * 60 + 120 };
}

async function hash(value: string): Promise<string> {
  const data = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(value));
  return [...new Uint8Array(data)].map((byte) => byte.toString(16).padStart(2, '0')).join('');
}

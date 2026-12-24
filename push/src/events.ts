import kk from '../../scripts/translations_kk.json';
import ru from '../../scripts/translations_ru.json';

export type Phase = 'printing' | 'paused' | 'finished' | 'failed';

/** What an event of Bambuddy means for the phone. */
export interface PrintEvent {
  kind: 'start' | 'progress' | 'finished' | 'failed' | 'stopped' | 'paused' | 'problem' | 'test';
  printer: string;
  job: string;
  progress?: number;
  minutes?: number;
  reason?: string;
}

const KINDS: Record<string, PrintEvent['kind']> = {
  print_start: 'start',
  print_progress: 'progress',
  print_complete: 'finished',
  print_failed: 'failed',
  print_stopped: 'stopped',
  print_paused: 'paused',
  printer_error: 'problem',
  test: 'test',
};

/** The words that Bambuddy writes when it knows nothing. */
const NOTHING = new Set(['', 'Unknown', 'No details available', 'N/A']);

/** Reads the body of a webhook. Returns null for an event that the app does not show. */
export function readEvent(body: unknown): PrintEvent | null {
  if (typeof body !== 'object' || body === null) return null;
  const fields = body as Record<string, unknown>;
  const kind = KINDS[text(fields.event) ?? ''];
  if (!kind) return null;
  const printer = text(fields.printer) ?? '';
  if (!printer && kind !== 'test') return null;
  const progress = Number(text(fields.progress));
  return {
    kind,
    printer,
    job: text(fields.filename) ?? printer,
    progress: fields.progress !== undefined && progress >= 0 && progress <= 100 ? Math.floor(progress) : undefined,
    minutes: minutes(text(fields.remaining_time) ?? text(fields.estimated_time)),
    reason: text(fields.reason) ?? text(fields.error_detail),
  };
}

function text(value: unknown): string | undefined {
  if (typeof value === 'number') return String(value);
  if (typeof value !== 'string') return undefined;
  const short = value.trim().slice(0, 200);
  return NOTHING.has(short) ? undefined : short;
}

/** Bambuddy writes a duration as "2h 15m" or "45m". */
export function minutes(value: string | undefined): number | undefined {
  if (!value) return undefined;
  const match = /^(?:(\d+)d\s*)?(?:(\d+)h\s*)?(?:(\d+)m)?(?:\s*\d+s)?$/.exec(value);
  if (!match || (!match[1] && !match[2] && !match[3])) return undefined;
  return Number(match[1] ?? 0) * 1440 + Number(match[2] ?? 0) * 60 + Number(match[3] ?? 0);
}

const TEXTS: Record<string, Record<string, string>> = { ru, kk };

/** The app has the same texts, so a message looks the same with and without this service. */
export function say(language: string, key: string, value: string): string {
  // The value can have a dollar sign, which has a meaning in a replacement text.
  return (TEXTS[language]?.[key] ?? key).replace('%1', () => value);
}

/** The words of a message. nil when the user needs no message for this event. */
export function message(event: PrintEvent, language: string): { title: string; body: string } | null {
  const look = event.reason ?? say(language, 'Look at %1.', event.printer);
  switch (event.kind) {
    case 'finished':
      return { title: say(language, '“%1” is ready', event.job), body: say(language, 'Take the print from %1.', event.printer) };
    case 'failed':
      return { title: say(language, '“%1” failed', event.job), body: look };
    case 'paused':
      return { title: say(language, '“%1” is paused', event.job), body: look };
    case 'problem':
      return { title: event.printer, body: look };
    case 'test':
      return { title: 'Layerbay', body: say(language, 'Messages without a delay work.', '') };
    default:
      return null;
  }
}

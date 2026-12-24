import { describe, expect, it } from 'vitest';
import { message, minutes, readEvent, say } from '../src/events';
import { isQuietAt } from '../src/device';

describe('events of Bambuddy', () => {
  it('reads the progress and the time that is left', () => {
    const event = readEvent({
      event: 'print_progress', printer: 'Workshop', filename: 'Vase', progress: '50', remaining_time: '2h 15m',
      eta: '17:00', title: 'x', message: 'y',
    });
    expect(event).toEqual({
      kind: 'progress', printer: 'Workshop', job: 'Vase', progress: 50, minutes: 135, reason: undefined,
    });
  });

  it('shows an alarm of the failure detection', () => {
    const event = readEvent({ event: 'ai_failure_detection', printer: 'Workshop', task_name: 'Vase', confidence: '0.71' });
    expect(event).toMatchObject({ kind: 'alarm', printer: 'Workshop', job: 'Vase' });
    expect(message(event!, 'en')).toEqual({ title: 'AI sees a failed print', body: 'Look at Workshop.' });
  });

  it('translates an empty spool', () => {
    const event = readEvent({
      event: 'print_paused', printer: 'Workshop', filename: 'Vase', reason: 'AMS A slot 4 has run out of filament.',
    });
    expect(message(event!, 'en')?.body).toBe('The filament ended. Put new filament in Workshop.');
    expect(message(event!, 'ru')?.body).toBe('Пластик закончился. Вставьте новый в принтер Workshop.');
  });

  it('takes the estimated time at the start', () => {
    expect(readEvent({ event: 'print_start', printer: 'A', filename: 'Vase', estimated_time: '45m' })?.minutes).toBe(45);
  });

  it.each([null, 'text', {}, { event: 'filament_low', printer: 'A' }, { event: 'print_start' }])(
    'ignores %j', (body) => { expect(readEvent(body)).toBeNull(); },
  );

  it('ignores the words for an unknown value', () => {
    const event = readEvent({ event: 'print_failed', printer: 'A', filename: 'Vase', reason: 'Unknown' });
    expect(event?.reason).toBeUndefined();
  });

  it.each([['1h 0m', 60], ['59m', 59], ['1d 2h 3m', 1563], ['Unknown', undefined], ['', undefined], ['soon', undefined]])(
    'reads the duration %s', (value, result) => { expect(minutes(value)).toBe(result); },
  );
});

describe('messages of the helper', () => {
  const read = (message: unknown, event = 'app:Layerbay helper') =>
    readEvent({ event, title: 'Layerbay', message: typeof message === 'string' ? message : JSON.stringify(message) });

  it('reads a step', () => {
    const step = { layerbay: 1, printer: 'Workshop', job: 'Vase', progress: 35, minutes: 80, layer: 12, layers: 90 };
    expect(read(step)).toEqual({
      kind: 'progress', printer: 'Workshop', job: 'Vase', progress: 35, minutes: 80, layer: 12, layers: 90,
    });
  });

  it.each([
    'A text of a different app', 'null', '[]', { printer: 'A', progress: 5 }, { layerbay: 1, progress: 5 },
    { layerbay: 1, printer: 'A', progress: 500 }, { layerbay: 1, printer: 'A', progress: '5' },
  ])('ignores %j', (message) => { expect(read(message)).toBeNull(); });
});

describe('texts', () => {
  const event = { kind: 'finished', printer: 'Workshop', job: 'Vase $& $1' } as const;

  it('has each text in each language', () => {
    for (const kind of ['finished', 'failed', 'paused', 'problem', 'test'] as const) {
      const english = message({ ...event, kind }, 'en');
      for (const language of ['ru', 'kk']) {
        expect(message({ ...event, kind }, language)?.body).not.toBe(english?.body);
      }
    }
  });

  it('keeps special characters of a name', () => {
    expect(say('en', '“%1” is ready', event.job)).toBe('“Vase $& $1” is ready');
  });

  it('has the reason of the printer', () => {
    expect(message({ ...event, kind: 'paused', reason: 'No filament' }, 'ru')?.body).toBe('No filament');
  });

  it.each(['start', 'progress', 'stopped'] as const)('has no message for %s', (kind) => {
    expect(message({ ...event, kind }, 'en')).toBeNull();
  });
});

describe('quiet hours', () => {
  it.each([
    [22, 8, '2026-12-24T21:30:00Z', true], // 2:30 in Almaty
    [22, 8, '2026-12-24T03:00:00Z', false], // 8:00
    [22, 8, '2026-12-24T17:00:00Z', true], // 22:00
    [13, 15, '2026-12-24T09:00:00Z', true], // 14:00
  ])('from %i to %i at %s', (start, end, date, expected) => {
    expect(isQuietAt({ start, end, zone: 'Asia/Almaty' }, new Date(date))).toBe(expected);
  });
});

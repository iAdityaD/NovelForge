import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { createScheduler, type Clock } from '../../src/live/scheduler';

const clock: Clock = {
  now: () => Date.now(),
  setTimeout: (callback, ms) => setTimeout(callback, ms) as unknown as number,
  clearTimeout: (handle) => clearTimeout(handle),
};

describe('createScheduler', () => {
  beforeEach(() => vi.useFakeTimers());
  afterEach(() => vi.useRealTimers());

  it('collapses a burst into one run after the debounce', () => {
    const run = vi.fn();
    const scheduler = createScheduler({ clock, run });
    scheduler.request(100, 1000);
    vi.advanceTimersByTime(50);
    scheduler.request(100, 1000);
    vi.advanceTimersByTime(99);
    expect(run).not.toHaveBeenCalled();
    vi.advanceTimersByTime(1);
    expect(run).toHaveBeenCalledOnce();
  });

  it('still runs within the max wait under a steady stream of requests', () => {
    const run = vi.fn();
    const scheduler = createScheduler({ clock, run });
    for (let elapsed = 0; elapsed < 900; elapsed += 50) {
      scheduler.request(100, 300);
      vi.advanceTimersByTime(50);
    }
    // 900 ms of requests every 50 ms: runs at 300, 600 and 900.
    expect(run).toHaveBeenCalledTimes(3);
  });

  it('flush runs now and drops the pending run', () => {
    const run = vi.fn();
    const scheduler = createScheduler({ clock, run });
    scheduler.request(100, 1000);
    scheduler.flush();
    expect(run).toHaveBeenCalledOnce();
    vi.advanceTimersByTime(500);
    expect(run).toHaveBeenCalledOnce();
  });

  it('cancel drops the pending run', () => {
    const run = vi.fn();
    const scheduler = createScheduler({ clock, run });
    scheduler.request(100, 1000);
    scheduler.cancel();
    vi.advanceTimersByTime(500);
    expect(run).not.toHaveBeenCalled();
  });
});

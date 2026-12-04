/**
 * Debounced analysis runs: bursts of DOM changes and image loads collapse
 * into one run, but a steady stream of changes still runs within a maximum
 * wait, so lazy-loading readers update while they load.
 */

export interface Clock {
  now(): number;
  setTimeout(callback: () => void, ms: number): number;
  clearTimeout(handle: number): void;
}

export interface SchedulerOptions {
  readonly clock: Clock;
  readonly run: () => void;
}

export interface Scheduler {
  /**
   * Asks for a run [delayMs] after the latest request, but no later than
   * [maxWaitMs] after the first request since the last run.
   */
  request(delayMs: number, maxWaitMs: number): void;
  /** Runs now and clears anything pending. */
  flush(): void;
  cancel(): void;
}

export function createScheduler({ clock, run }: SchedulerOptions): Scheduler {
  let timer: number | null = null;
  let firstRequestAt: number | null = null;

  const fire = (): void => {
    timer = null;
    firstRequestAt = null;
    run();
  };

  const cancel = (): void => {
    if (timer !== null) clock.clearTimeout(timer);
    timer = null;
    firstRequestAt = null;
  };

  return {
    request(delayMs, maxWaitMs) {
      const now = clock.now();
      firstRequestAt ??= now;
      // Debounce, but never past the max wait since the first request.
      const dueAt = Math.max(now, Math.min(now + delayMs, firstRequestAt + maxWaitMs));
      if (timer !== null) clock.clearTimeout(timer);
      timer = clock.setTimeout(fire, dueAt - now);
    },
    flush() {
      cancel();
      run();
    },
    cancel,
  };
}

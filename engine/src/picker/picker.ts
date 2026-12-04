/**
 * "Fix this page" picker (UI_UX.md, Element picker): the user taps the
 * page; the picked element is outlined and can grow to its parents or
 * shrink back. Taps are swallowed while picking so links do not navigate.
 * DOM adapter only; selector choice is in selector.ts.
 */

import { OVERLAY_ATTRIBUTE } from '../devtools/overlay';
import { robustSelector } from './selector';

export type PickerStep = 'content' | 'next' | 'prev';

export const PICKER_STEPS: readonly PickerStep[] = ['content', 'next', 'prev'];

export interface PickerResult {
  readonly step: PickerStep;
  /** Null until the user taps something. */
  readonly selector: string | null;
  /** Images inside the pick (content step). */
  readonly imageCount: number;
  /** Short description such as "div.reading-content". */
  readonly label: string;
  /** For next / previous: where the picked link goes, if it is a link. */
  readonly href?: string;
}

export interface Picker {
  start(step: PickerStep): void;
  grow(): void;
  shrink(): void;
  stop(): void;
  readonly active: boolean;
}

const CONTROL = 'a[href], button, [role="button"], input[type="button"], input[type="submit"]';

function imagesIn(element: Element): number {
  if (element.matches('img, canvas, picture')) return 1;
  return element.querySelectorAll('img, canvas').length;
}

function labelOf(element: Element): string {
  const tag = element.tagName.toLowerCase();
  if (element.id) return `${tag}#${element.id}`.slice(0, 80);
  const classes = Array.from(element.classList).slice(0, 2).join('.');
  return (classes ? `${tag}.${classes}` : tag).slice(0, 80);
}

export function createPicker(document: Document, onResult: (result: PickerResult) => void): Picker {
  const window = document.defaultView;
  let step: PickerStep | null = null;
  let selected: Element | null = null;
  /** Elements the user grew from, to shrink back to. */
  const trail: Element[] = [];
  let host: HTMLElement | null = null;
  let box: HTMLElement | null = null;

  const report = (): void => {
    if (step === null) return;
    const element = selected;
    if (element === null) {
      onResult({ step, selector: null, imageCount: 0, label: '' });
      return;
    }
    const href = element instanceof HTMLAnchorElement && element.href ? element.href : undefined;
    onResult({
      step,
      selector: robustSelector(element),
      imageCount: step === 'content' ? imagesIn(element) : 0,
      label: labelOf(element),
      ...(href !== undefined ? { href } : {}),
    });
  };

  const draw = (): void => {
    if (box === null) return;
    if (selected === null) {
      box.style.display = 'none';
      return;
    }
    const rect = selected.getBoundingClientRect();
    Object.assign(box.style, {
      display: 'block',
      left: `${rect.left}px`,
      top: `${rect.top}px`,
      width: `${rect.width}px`,
      height: `${rect.height}px`,
    });
  };

  const select = (element: Element | null): void => {
    selected = element;
    draw();
    report();
  };

  const onClick = (event: Event): void => {
    if (step === null) return;
    event.preventDefault();
    event.stopImmediatePropagation();
    const target = event.target instanceof Element ? event.target : null;
    if (target === null || (host !== null && host.contains(target))) return;
    trail.length = 0;
    select(step === 'content' ? target : (target.closest(CONTROL) ?? target));
  };
  const swallow = (event: Event): void => {
    if (step !== null) event.stopImmediatePropagation();
  };
  const onScroll = (): void => draw();

  const mount = (): void => {
    if (host !== null) return;
    host = document.createElement('div');
    host.setAttribute(OVERLAY_ATTRIBUTE, 'picker');
    host.style.cssText = 'position:fixed;inset:0;pointer-events:none;z-index:2147483647;';
    const shadow = host.attachShadow({ mode: 'closed' });
    box = document.createElement('div');
    box.style.cssText =
      'position:fixed;display:none;box-sizing:border-box;border:3px solid #ff6a3d;' +
      'background:rgba(255,106,61,0.18);border-radius:4px;pointer-events:none;';
    shadow.appendChild(box);
    document.documentElement.appendChild(host);
    window?.addEventListener('click', onClick, true);
    window?.addEventListener('auxclick', onClick, true);
    window?.addEventListener('submit', onClick, true);
    window?.addEventListener('mousedown', swallow, true);
    window?.addEventListener('scroll', onScroll, true);
    window?.addEventListener('resize', onScroll);
  };

  const unmount = (): void => {
    window?.removeEventListener('click', onClick, true);
    window?.removeEventListener('auxclick', onClick, true);
    window?.removeEventListener('submit', onClick, true);
    window?.removeEventListener('mousedown', swallow, true);
    window?.removeEventListener('scroll', onScroll, true);
    window?.removeEventListener('resize', onScroll);
    host?.remove();
    host = null;
    box = null;
  };

  return {
    get active() {
      return step !== null;
    },
    start(next: PickerStep) {
      step = next;
      selected = null;
      trail.length = 0;
      mount();
      draw();
      report();
    },
    grow() {
      const parent = selected?.parentElement;
      if (step === null || selected === null || !parent || parent === document.documentElement) return;
      trail.push(selected);
      select(parent);
    },
    shrink() {
      if (step === null) return;
      const child = trail.pop();
      if (child !== undefined) select(child);
    },
    stop() {
      step = null;
      selected = null;
      trail.length = 0;
      unmount();
    },
  };
}

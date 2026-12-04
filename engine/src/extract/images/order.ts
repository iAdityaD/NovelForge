/** Page ordering (ENGINE.md 3.4). Pure. */

import { compareNatural } from '../../util/natural_sort';
import { fileNameOf, fileNumberOf } from '../../util/url';

export interface OrderInput {
  readonly url: string;
  readonly explicitPage: number | null;
}

function isCompleteSequence(numbers: readonly number[]): boolean {
  if (new Set(numbers).size !== numbers.length) return false;
  const sorted = [...numbers].sort((a, b) => a - b);
  return sorted.every((value, index) => index === 0 || value === (sorted[index - 1] ?? 0) + 1);
}

function isAscending(numbers: readonly number[]): boolean {
  return numbers.every((value, index) => index === 0 || value > (numbers[index - 1] ?? 0));
}

/**
 * Returns indexes into [items] in reading order. DOM order wins unless every
 * item carries a page number (explicit, else from the file name) forming a
 * complete sequence that disagrees with it. Never sorts without evidence.
 */
export function orderPages(items: readonly OrderInput[]): number[] {
  const domOrder = items.map((_, index) => index);
  if (items.length < 2) return domOrder;

  const explicit = items.map((item) => item.explicitPage);
  if (explicit.every((value): value is number => value !== null)) {
    if (isCompleteSequence(explicit) && !isAscending(explicit)) {
      return [...domOrder].sort((a, b) => (explicit[a] ?? 0) - (explicit[b] ?? 0));
    }
    return domOrder;
  }

  const fromNames = items.map((item) => fileNumberOf(item.url));
  if (fromNames.every((value): value is number => value !== null)) {
    if (isCompleteSequence(fromNames) && !isAscending(fromNames)) {
      return [...domOrder].sort((a, b) =>
        compareNatural(fileNameOf(items[a]?.url ?? ''), fileNameOf(items[b]?.url ?? '')),
      );
    }
  }
  return domOrder;
}

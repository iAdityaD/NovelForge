/** Compares strings so that embedded numbers sort by value: 1, 2, 10. */
export function compareNatural(a: string, b: string): number {
  const partsA = a.match(/\d+|\D+/g) ?? [];
  const partsB = b.match(/\d+|\D+/g) ?? [];
  const length = Math.min(partsA.length, partsB.length);
  for (let i = 0; i < length; i++) {
    const partA = partsA[i] ?? '';
    const partB = partsB[i] ?? '';
    const numberA = /^\d+$/.test(partA);
    const numberB = /^\d+$/.test(partB);
    if (numberA && numberB) {
      const difference = Number(partA) - Number(partB);
      if (difference !== 0) return difference;
    } else if (partA !== partB) {
      return partA < partB ? -1 : 1;
    }
  }
  return partsA.length - partsB.length;
}

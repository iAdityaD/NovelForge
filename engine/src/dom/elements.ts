/** Thin DOM helpers. Everything that touches the live DOM lives in dom/. */

const HASHED_CLASS = /^(?:css|sc|jsx|emotion|styled)-[a-z0-9]+$|^[a-z]{1,3}[A-Za-z0-9_-]{5,}$/;

/** id + classes + aria/role text of an element, lower-cased, for keyword tests. */
export function signatureOf(element: Element): string {
  const parts = [element.tagName.toLowerCase(), element.id, element.getAttribute('class') ?? ''];
  const role = element.getAttribute('role');
  if (role) parts.push(role);
  return parts.join(' ').toLowerCase();
}

export function attributesOf(element: Element): Map<string, string> {
  const map = new Map<string, string>();
  for (const attribute of Array.from(element.attributes)) {
    map.set(attribute.name.toLowerCase(), attribute.value);
  }
  return map;
}

/** Ancestors from the parent up to (and excluding) the document element. */
export function ancestorsOf(element: Element): Element[] {
  const list: Element[] = [];
  let current = element.parentElement;
  while (current && current !== element.ownerDocument.documentElement) {
    list.push(current);
    current = current.parentElement;
  }
  return list;
}

function cssEscape(value: string): string {
  return value.replace(/[^a-zA-Z0-9_-]/g, (char) => `\\${char}`);
}

function stableClasses(element: Element): string[] {
  return Array.from(element.classList).filter((name) => !HASHED_CLASS.test(name)).slice(0, 2);
}

/** A short, readable selector for debugging and the developer overlay. */
export function describeElement(element: Element): string {
  const tag = element.tagName.toLowerCase();
  if (element.id) return `${tag}#${cssEscape(element.id)}`;
  const classes = stableClasses(element);
  return classes.length > 0 ? `${tag}.${classes.map(cssEscape).join('.')}` : tag;
}

/**
 * Selector that uniquely matches [element] in its document, built from
 * stable ids and classes; adds :nth-of-type only where siblings clash.
 */
export function uniqueSelector(element: Element): string {
  const document = element.ownerDocument;
  const parts: string[] = [];
  let current: Element | null = element;
  while (current && current !== document.documentElement) {
    let part = describeElement(current);
    const parent: Element | null = current.parentElement;
    if (!current.id && parent) {
      const tag = current.tagName;
      const sameTag = Array.from(parent.children).filter((child) => child.tagName === tag);
      const clash = sameTag.filter((child) => describeElement(child) === part);
      if (clash.length > 1) part = `${part}:nth-of-type(${sameTag.indexOf(current) + 1})`;
    }
    parts.unshift(part);
    const selector = parts.join(' > ');
    if (matchesOnce(document, selector)) return selector;
    current = parent;
  }
  return parts.join(' > ');
}

function matchesOnce(document: Document, selector: string): boolean {
  try {
    return document.querySelectorAll(selector).length === 1;
  } catch {
    return false;
  }
}

/**
 * Recipes (ENGINE.md §7.1): CSS selectors that say where a known site
 * layout keeps its parts. A recipe is data, never code, so it can come
 * from the app, a theme list or (later) a recipe source without running
 * anything from outside. Heuristics still run when a recipe finds nothing.
 */

import { MAX_SELECTOR_LENGTH } from '../rules/site_rule';

export interface ChapterRecipe {
  /** The element that holds the pages. */
  readonly pages: string;
  /** The chapter heading, like "Chapter 12". */
  readonly heading?: string;
  readonly next?: string;
  readonly prev?: string;
}

export interface SeriesRecipe {
  /** The element that holds the series' own chapter list. */
  readonly chapters: string;
  /** The series name. */
  readonly name?: string;
}

export interface Recipe {
  /** Short id shown in signals, like "madara". */
  readonly id: string;
  /** The page uses this layout when any of these match. */
  readonly detect: readonly string[];
  readonly chapter?: ChapterRecipe;
  readonly series?: SeriesRecipe;
}

/** What a recipe found on one page. Elements are null when not found. */
export interface RecipeMatch {
  readonly id: string;
  readonly pages: Element | null;
  readonly heading: string | null;
  readonly next: Element | null;
  readonly prev: Element | null;
  readonly chapters: Element | null;
  readonly name: string | null;
}

/** The first element [selector] matches, or null (none or invalid). */
export function matchFirst(root: ParentNode, selector: string | undefined): Element | null {
  if (selector === undefined || selector.length > MAX_SELECTOR_LENGTH) return null;
  try {
    return root.querySelector(selector);
  } catch {
    return null;
  }
}

function textOf(element: Element | null): string | null {
  const text = element?.textContent?.replace(/\s+/g, ' ').trim() ?? '';
  return text === '' || text.length > 200 ? null : text;
}

/** The first recipe whose layout the page uses, or null. */
export function detectRecipe(document: Document, recipes: readonly Recipe[]): Recipe | null {
  return recipes.find((recipe) => recipe.detect.some((selector) => matchFirst(document, selector) !== null)) ?? null;
}

/** Runs [recipe]'s selectors on [document]. */
export function readRecipe(document: Document, recipe: Recipe): RecipeMatch {
  const { chapter, series } = recipe;
  return {
    id: recipe.id,
    pages: matchFirst(document, chapter?.pages),
    heading: textOf(matchFirst(document, chapter?.heading)),
    next: matchFirst(document, chapter?.next),
    prev: matchFirst(document, chapter?.prev),
    chapters: matchFirst(document, series?.chapters),
    name: textOf(matchFirst(document, series?.name)),
  };
}

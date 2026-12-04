/**
 * Developer overlay: outlines every image on the page with what the engine
 * decided about it, plus a small summary panel. Lives in a closed shadow
 * root so page CSS cannot touch it, and never takes pointer events.
 */

import { collectImageCandidates } from '../dom/image_candidates';
import type { PageAnalysis } from '../model';
import { explainImages, type ImageStatus } from './explain';

export const OVERLAY_ATTRIBUTE = 'data-nf-overlay';

const COLORS: Readonly<Record<ImageStatus, string>> = {
  page: '#1FA89A',
  uncertain: '#F2A30F',
  dropped: '#E5484D',
  pending: '#8E5CF6',
  outside: '#8F8984',
};

export interface DevOverlay {
  render(analysis: PageAnalysis): void;
  destroy(): void;
  /** Whether [node] belongs to the overlay (so observers can ignore it). */
  owns(node: Node): boolean;
}

function findContainer(document: Document, analysis: PageAnalysis): Element | null {
  const selector = analysis.extraction?.containerSelector;
  if (!selector) return null;
  try {
    return document.querySelector(selector);
  } catch {
    return null;
  }
}

function percent(value: number): string {
  return `${Math.round(value * 100)}%`;
}

export function createDevOverlay(document: Document): DevOverlay {
  const host = document.createElement('div');
  host.setAttribute(OVERLAY_ATTRIBUTE, '');
  host.style.cssText =
    'all:initial;position:absolute;top:0;left:0;width:0;height:0;z-index:2147483647;pointer-events:none;';
  const root = host.attachShadow({ mode: 'closed' });
  const layer = document.createElement('div');
  const panel = document.createElement('div');
  const style = document.createElement('style');
  style.textContent = [
    ':host{all:initial}',
    '.box{position:absolute;box-sizing:border-box;border:2px solid;border-radius:4px;pointer-events:none}',
    '.tag{position:absolute;top:0;left:0;font:600 11px/1.3 system-ui,sans-serif;color:#fff;padding:2px 6px;border-bottom-right-radius:4px;white-space:nowrap}',
    '.panel{position:fixed;top:8px;left:8px;max-width:70vw;background:rgba(17,18,22,.88);color:#ECE9E6;font:12px/1.45 system-ui,sans-serif;padding:8px 10px;border-radius:10px;pointer-events:none}',
    '.panel b{color:#FF7A50}',
  ].join('');
  panel.className = 'panel';
  root.append(style, layer, panel);
  (document.documentElement ?? document.body)?.appendChild(host);

  return {
    render(analysis) {
      if (!host.isConnected) (document.documentElement ?? document.body)?.appendChild(host);
      const view = document.defaultView;
      const scrollX = view?.scrollX ?? 0;
      const scrollY = view?.scrollY ?? 0;
      const candidates = collectImageCandidates(document).filter((candidate) => !host.contains(candidate.element));
      const explanations = explainImages(candidates, analysis, findContainer(document, analysis));

      const fragment = document.createDocumentFragment();
      candidates.forEach((candidate, index) => {
        const explanation = explanations[index];
        if (explanation === undefined) return;
        const rect = candidate.element.getBoundingClientRect();
        if (rect.width < 1 || rect.height < 1) return;
        const color = COLORS[explanation.status];
        const box = document.createElement('div');
        box.className = 'box';
        box.style.cssText = `left:${rect.left + scrollX}px;top:${rect.top + scrollY}px;width:${rect.width}px;height:${rect.height}px;border-color:${color}`;
        const tag = document.createElement('div');
        tag.className = 'tag';
        tag.style.background = color;
        tag.textContent = explanation.label;
        box.append(tag);
        fragment.append(box);
      });
      layer.replaceChildren(fragment);

      const extraction = analysis.extraction;
      const heading = document.createElement('div');
      const brand = document.createElement('b');
      brand.textContent = 'NovelForge';
      heading.append(
        brand,
        ` ${analysis.kind} · ${percent(analysis.confidence[analysis.kind] ?? 0)} · ${analysis.timingMs} ms`,
      );
      panel.replaceChildren(heading);
      if (extraction) {
        const uncertain = extraction.pages.filter((page) => page.uncertain).length;
        const counts = document.createElement('div');
        counts.textContent =
          `${extraction.pages.length} pages (${uncertain} uncertain) · ` +
          `${extraction.dropped.length} dropped · ${extraction.pendingCount} pending`;
        panel.append(counts);
      }
    },
    destroy() {
      host.remove();
    },
    owns(node) {
      return node === host || host.contains(node);
    },
  };
}

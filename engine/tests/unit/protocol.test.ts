import { describe, expect, it } from 'vitest';
import {
  clampString,
  createMessage,
  LIMITS,
  parseConfig,
  PROTOCOL_VERSION,
} from '../../src/protocol';

const nonce = 'a'.repeat(32);

describe('parseConfig', () => {
  it('accepts a well-formed config', () => {
    expect(parseConfig({ tabNonce: nonce })).toEqual({ tabNonce: nonce });
  });

  it.each([
    ['undefined', undefined],
    ['null', null],
    ['a string', 'nonce'],
    ['a missing nonce', {}],
    ['a numeric nonce', { tabNonce: 123 }],
    ['a short nonce', { tabNonce: 'short' }],
    ['an oversized nonce', { tabNonce: 'x'.repeat(LIMITS.maxNonceLength + 1) }],
  ])('rejects %s', (_label, value) => {
    expect(parseConfig(value)).toBeNull();
  });
});

describe('createMessage', () => {
  it('stamps protocol version and nonce', () => {
    const message = createMessage('READY', nonce, { engineVersion: '1.0.0', url: 'https://a.test/' });
    expect(message).toEqual({
      v: PROTOCOL_VERSION,
      type: 'READY',
      tabNonce: nonce,
      payload: { engineVersion: '1.0.0', url: 'https://a.test/' },
    });
  });
});

describe('clampString', () => {
  it('keeps short strings', () => {
    expect(clampString('abc', 5)).toBe('abc');
  });

  it('cuts long strings to the limit', () => {
    expect(clampString('abcdef', 3)).toBe('abc');
  });
});

// @vitest-environment node
import { describe, test, expect } from 'vitest';
import { buildSystemPrompt } from '@/services/ai/prompts';

describe('buildSystemPrompt visible text', () => {
  test('injects the on-screen text as a CURRENTLY_VISIBLE block even with no search results', () => {
    const prompt = buildSystemPrompt(
      'Soldiers’ Pay',
      'William Faulkner',
      [],
      12,
      '  "Get off," the man mumbled wetly.  ',
    );
    expect(prompt).toContain(
      '<CURRENTLY_VISIBLE>\n"Get off," the man mumbled wetly.\n</CURRENTLY_VISIBLE>',
    );
  });

  test('omits the block when there is no visible text', () => {
    expect(buildSystemPrompt('Book', '', [], 1)).not.toContain('<CURRENTLY_VISIBLE>\n');
    expect(buildSystemPrompt('Book', '', [], 1, '   ')).not.toContain('<CURRENTLY_VISIBLE>\n');
  });
});

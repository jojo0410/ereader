// @vitest-environment happy-dom
import { afterEach, describe, expect, it } from 'vitest';
import { act, cleanup, render } from '@testing-library/react';
import { AssistantRuntimeProvider, useLocalRuntime } from '@assistant-ui/react';
import type { ChatModelAdapter } from '@assistant-ui/react';

const adapter: ChatModelAdapter = {
  // biome-ignore lint/correctness/useYield: the runtime is mounted but never asked to run
  async *run() {
    return;
  },
};

const Chat = () => {
  const runtime = useLocalRuntime(adapter);
  return <AssistantRuntimeProvider runtime={runtime}>chat</AssistantRuntimeProvider>;
};

describe('@assistant-ui/react useLocalRuntime (the AI panel runtime)', () => {
  afterEach(cleanup);

  // assistant-ui 0.11.58 called __internal_setGetInitializePromise detached from its
  // runtime core, so mounting the chat threw "Cannot set properties of undefined
  // (setting '_getInitializePromise')". Fixed by patches/@assistant-ui__react@0.11.58.patch.
  it('mounts without throwing', async () => {
    await act(async () => {
      render(<Chat />);
    });
    expect(document.body.textContent).toContain('chat');
  });
});

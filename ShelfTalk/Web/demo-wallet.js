// A scripted stand-in for AI Wallet, injected only in debug builds launched with -demoWallet. It answers no
// question: it plays the model's side of the protocol, so the tools, the approval card and the bridge run for
// real with no AI account.
(() => {
  const link = { connected: true, providerName: 'Demo script', model: 'no-ai' };
  const reply = (message, finishReason) => ({ message: { role: 'assistant', ...message }, finishReason, model: 'no-ai' });
  const calls = (name, args) => reply({
    content: '', toolCalls: [{ id: crypto.randomUUID(), name, arguments: args }],
  }, 'toolCalls');
  const read = (content) => (typeof content === 'string' ? content : content.map((part) => part.text ?? '').join(''));
  // AI Connect hands the model each tool result inside a salted envelope, and holds back an answer that repeats it.
  const result = (message) => {
    const content = read(message.content);
    try {
      return JSON.parse(content.slice(content.search(/[[{]/), Math.max(content.lastIndexOf(']'), content.lastIndexOf('}')) + 1));
    } catch {
      return null;
    }
  };

  window.aiwallet = {
    isAIWallet: true,
    host: 'app',
    onLink: () => () => undefined,
    async request(method, params, onEvent) {
      if (method === 'status' || method === 'connect') return link;
      if (method !== 'chat') return {};
      onEvent?.({ kind: 'start', providerName: link.providerName, model: link.model });
      const asked = params.messages.findLastIndex((message) => message.role === 'user');
      const question = read(params.messages[asked].content).toLowerCase();
      const results = params.messages.slice(asked + 1).filter((message) => message.role === 'tool');
      if (results.length === 0) return calls('list_books', {});
      const adds = question.includes('add');
      if (adds && results.length === 1) return calls('add_book', { title: 'Piranesi', author: 'Susanna Clarke' });
      const last = result(results.at(-1));
      const content = adds
        ? `Demo script. ${last?.title ? `Added ${last.title} by ${last.author}.` : 'The book was not added.'}`
        : `Demo script. Unread on your shelf: ${last.filter((book) => !book.isFinished).map((book) => book.title).join(', ')}.`;
      onEvent?.({ kind: 'text', delta: content });
      return reply({ content }, 'stop');
    },
  };
})();

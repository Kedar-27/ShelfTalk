// Gives AI Connect the app's Swift tools as a ToolSource: `listTools` describes them to the model, and
// `callTool` runs one in Swift (ShelfTools.swift) and resolves with its JSON.
const text = (description) => ({ type: 'string', description });
const definition = (name, title, description, properties = {}, readOnlyHint = false) => ({
  name, title, description, annotations: { readOnlyHint },
  inputSchema: { type: 'object', properties, required: Object.keys(properties), additionalProperties: false },
});

const TOOLS = [
  definition('list_books', 'Read the shelf', 'Every book on the shelf, with its id and whether it is finished.', {}, true),
  definition('add_book', 'Add a book', 'Adds one unread book to the shelf.', {
    title: text('The title of the book'), author: text('The full name of its author'),
  }),
  definition('finish_book', 'Finish a book', 'Marks one book as finished.', {
    id: text('The id of the book, from list_books'),
  }),
];

const chat = document.querySelector('aiconnect-chat');
chat.tools = {
  listTools: async () => TOOLS,
  // A rejected call reaches the model as a tool error, so it can correct itself.
  callTool: (name, args) => window.webkit.messageHandlers.shelfTools.postMessage({
    name, arguments: JSON.stringify(args),
  }),
};
// Reading runs at once. Every change waits for the user's tap on Approve.
chat.approval = { mode: 'ask', rules: [{ tool: 'list_books', effect: 'allow' }] };

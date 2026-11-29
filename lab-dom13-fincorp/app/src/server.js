import { createApp } from './app.js';

const PORT = Number(process.env.PORT) || 3000;

const server = createApp().listen(PORT, '0.0.0.0', () => {
  console.log(`fincorp-ledger listening on :${PORT}`);
});

// Stop accepting connections on SIGTERM/SIGINT and let in-flight requests
// finish, with a hard deadline.
const shutdown = (signal) => {
  console.log(`${signal} received, shutting down`);
  server.close(() => process.exit(0));
  setTimeout(() => process.exit(1), 10000).unref();
};
process.on('SIGTERM', shutdown);
process.on('SIGINT', shutdown);

import express from 'express';

// Static sample data - the lab is about the supply chain that builds this
// image, not about the app itself.
const ACCOUNTS = [
  { id: 'ACC-1001', owner: 'Treasury', currency: 'USD', balance: 1250000.0 },
  { id: 'ACC-1002', owner: 'Payroll', currency: 'USD', balance: 480210.55 },
  { id: 'ACC-1003', owner: 'Settlements', currency: 'EUR', balance: 92033.1 },
];

export function createApp() {
  const app = express();
  app.disable('x-powered-by');

  app.get('/health', (_req, res) => {
    res.json({ status: 'ok' });
  });

  app.get('/api/accounts', (_req, res) => {
    res.json(ACCOUNTS);
  });

  app.get('/api/accounts/:id', (req, res) => {
    const account = ACCOUNTS.find((a) => a.id === req.params.id);
    if (!account) {
      return res.status(404).json({ error: 'account not found' });
    }
    res.json(account);
  });

  return app;
}

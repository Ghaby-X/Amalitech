// db-probe: seeds and verifies the FinCorp ledger database from inside the
// VPC, so the DB never needs a public endpoint. Invoked by scripts/dr-drill.sh.
//
// Event:  { "action": "seed" | "verify", "host"?, "port"?, "database"?, "secretArn"? }
// Missing connection fields fall back to the function's environment (the DB
// in this region). The DR drill passes them explicitly for the restored DB,
// whose secret only exists once the restore is done.

import { readFileSync } from 'node:fs';
import { GetSecretValueCommand, SecretsManagerClient } from '@aws-sdk/client-secrets-manager';
import pg from 'pg';

const secrets = new SecretsManagerClient({});
// RDS CA bundle, so the server certificate is verified, not just encrypted.
const ca = readFileSync(new URL('./global-bundle.pem', import.meta.url), 'utf8');

const SEED_SQL = `
  DROP TABLE IF EXISTS transactions, accounts, drill_marker;

  CREATE TABLE accounts (
    id        text PRIMARY KEY,
    owner     text NOT NULL,
    currency  char(3) NOT NULL
  );

  CREATE TABLE transactions (
    id          bigint PRIMARY KEY,
    account_id  text NOT NULL REFERENCES accounts (id),
    amount      numeric(14, 2) NOT NULL,
    booked_at   timestamptz NOT NULL
  );

  CREATE TABLE drill_marker (
    id         int PRIMARY KEY,
    seeded_at  timestamptz NOT NULL,
    note       text NOT NULL
  );

  INSERT INTO accounts VALUES
    ('ACC-1001', 'Treasury', 'USD'),
    ('ACC-1002', 'Payroll', 'USD'),
    ('ACC-1003', 'Settlements', 'EUR');

  -- Deterministic rows, so the restored copy must match exactly.
  INSERT INTO transactions
  SELECT g,
         (ARRAY['ACC-1001', 'ACC-1002', 'ACC-1003'])[1 + g % 3],
         round(((g * 7919) % 100000) / 100.0 - 500, 2),
         timestamptz '2026-01-01 00:00:00+00' + g * interval '7 minutes'
  FROM generate_series(1, 10000) AS g;

  INSERT INTO drill_marker VALUES (1, now(), 'seeded in the primary region before the DR drill');
`;

// One row summarising the data: counts, a sum and an ordered checksum over
// every transaction, plus where we are connected and whether TLS is in use.
const SNAPSHOT_SQL = `
  SELECT
    (SELECT count(*) FROM accounts)::int                           AS accounts,
    (SELECT count(*) FROM transactions)::int                       AS transactions,
    (SELECT sum(amount) FROM transactions)::text                   AS amount_total,
    (SELECT md5(string_agg(id || ':' || account_id || ':' || amount || ':' || booked_at, ',' ORDER BY id))
       FROM transactions)                                          AS transactions_md5,
    (SELECT seeded_at FROM drill_marker WHERE id = 1)              AS seeded_at,
    current_database()                                             AS database,
    current_setting('server_version')                              AS server_version,
    (SELECT ssl FROM pg_stat_ssl WHERE pid = pg_backend_pid())     AS tls,
    now()                                                          AS checked_at
`;

async function connect(event) {
  const host = event.host ?? process.env.DB_HOST;
  const secretArn = event.secretArn ?? process.env.DB_SECRET_ARN;
  if (!host || !secretArn) {
    throw new Error('host and secretArn are required (event or environment)');
  }

  const secret = await secrets.send(new GetSecretValueCommand({ SecretId: secretArn }));
  const { username, password } = JSON.parse(secret.SecretString);

  const client = new pg.Client({
    host,
    port: Number(event.port ?? process.env.DB_PORT ?? 5432),
    database: event.database ?? process.env.DB_NAME,
    user: username,
    password,
    ssl: { ca, rejectUnauthorized: true },
    connectionTimeoutMillis: 10000,
    statement_timeout: 30000,
  });
  await client.connect();
  // Timestamps in the checksum must not depend on the session's time zone.
  await client.query("SET TIME ZONE 'UTC'");
  return { client, host };
}

export const handler = async (event = {}) => {
  const action = event.action;
  if (action !== 'seed' && action !== 'verify') {
    throw new Error(`unknown action "${action}" - expected "seed" or "verify"`);
  }

  const { client, host } = await connect(event);
  try {
    if (action === 'seed') {
      await client.query('BEGIN');
      await client.query(SEED_SQL);
      await client.query('COMMIT');
    }
    const { rows } = await client.query(SNAPSHOT_SQL);
    return { action, host, region: process.env.AWS_REGION, ...rows[0] };
  } finally {
    await client.end();
  }
};

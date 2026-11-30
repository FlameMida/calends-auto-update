import { readFileSync, writeFileSync } from 'node:fs';
import { parse } from 'jsonc-parser';

const source = 'wrangler.jsonc';
const errors = [];
const config = parse(readFileSync(source, 'utf8'), errors, { allowTrailingComma: true });
if (errors.length || typeof config !== 'object' || !config) {
  throw new Error('Invalid upstream Wrangler configuration.');
}

const { WORKER_NAME, D1_DATABASE_NAME, D1_DATABASE_ID, APP_URL, MAIL_FROM } = process.env;
const database = config.d1_databases?.find(({ binding }) => binding === 'DB');
if (config.name !== 'calends' || database?.database_name !== 'calends') {
  throw new Error('The upstream Worker name or D1 binding has changed.');
}
if (!WORKER_NAME || !D1_DATABASE_NAME || !/^[0-9a-f-]{36}$/i.test(D1_DATABASE_ID) ||
    !APP_URL || new URL(APP_URL).protocol !== 'https:') {
  throw new Error('Incomplete deployment settings.');
}
if (!MAIL_FROM || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(MAIL_FROM)) {
  throw new Error('Set MAIL_FROM to a valid sender address before deploying.');
}

config.name = WORKER_NAME;
config.keep_vars = true;
config.vars = { ...config.vars, MAIL_FROM };
config.send_email = [
  ...(config.send_email ?? []).filter(({ name }) => name !== 'EMAIL'),
  { name: 'EMAIL' },
];
database.database_name = D1_DATABASE_NAME;
database.database_id = D1_DATABASE_ID;
writeFileSync(source, JSON.stringify(config, null, 2) + '\n');

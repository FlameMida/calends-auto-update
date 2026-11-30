import { readFileSync, writeFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import { resolve } from 'node:path';

const require = createRequire(resolve('package.json'));
const ts = require('typescript');
const source = 'wrangler.jsonc';
const { config, error } = ts.parseConfigFileTextToJson(source, readFileSync(source, 'utf8'));
if (error) throw new Error('Invalid upstream Wrangler configuration.');

const { WORKER_NAME, D1_DATABASE_NAME, D1_DATABASE_ID, APP_URL } = process.env;
const database = config.d1_databases?.find(({ binding }) => binding === 'DB');
if (config.name !== 'calends' || database?.database_name !== 'calends') {
  throw new Error('The upstream Worker name or D1 binding has changed.');
}
if (!WORKER_NAME || !D1_DATABASE_NAME || !/^[0-9a-f-]{36}$/i.test(D1_DATABASE_ID) ||
    !APP_URL || new URL(APP_URL).protocol !== 'https:') {
  throw new Error('Incomplete deployment settings.');
}

config.name = WORKER_NAME;
config.keep_vars = true;
database.database_name = D1_DATABASE_NAME;
database.database_id = D1_DATABASE_ID;
writeFileSync(source, JSON.stringify(config, null, 2) + '\n');

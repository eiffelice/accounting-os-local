import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';

const [compose, startup, envExample, readme, gitignore, webPackageText, nextConfig, workflow] = await Promise.all([
  readFile(new URL('../docker-compose.yml', import.meta.url), 'utf8'),
  readFile(new URL('../start-local.ps1', import.meta.url), 'utf8'),
  readFile(new URL('../.env.example', import.meta.url), 'utf8'),
  readFile(new URL('../README.md', import.meta.url), 'utf8'),
  readFile(new URL('../.gitignore', import.meta.url), 'utf8'),
  readFile(new URL('../apps/web/package.json', import.meta.url), 'utf8'),
  readFile(new URL('../apps/web/next.config.ts', import.meta.url), 'utf8'),
  readFile(new URL('../.github/workflows/ci.yml', import.meta.url), 'utf8'),
]);
const webPackage = JSON.parse(webPackageText);

assert.match(
  compose,
  /accounting_os_pgdata:\/var\/lib\/postgresql(?:\r?\n|$)/,
  'PostgreSQL 18 must mount its named volume at /var/lib/postgresql',
);
assert.doesNotMatch(
  compose,
  /accounting_os_pgdata:\/var\/lib\/postgresql\/data/,
  'the obsolete PostgreSQL data mount must not return',
);
assert.match(startup, /scripts[\\/]local-env\.ps1/, 'startup must load the tested environment helper');
assert.match(startup, /Initialize-AccountingLocalEnvironment/, 'startup must initialize and export .env');
assert.match(startup, /if \(-not \$dbReady\)/, 'startup must fail when database readiness times out');
assert.match(startup, /\bnpm ci\b/, 'startup must install from the committed lockfile');
assert.doesNotMatch(startup, /\bnpm install\b/, 'startup must not rewrite the committed lockfile');
assert.doesNotMatch(startup, /postgresql:\/\/accounting:\*\*\*/, 'startup must not use a placeholder database password');

const examplePassword = envExample.match(/^ACCOUNTING_DB_PASSWORD=(.+)$/m)?.[1];
const exampleUrl = envExample.match(/^DATABASE_URL=(.+)$/m)?.[1];
assert.ok(examplePassword, '.env.example must define ACCOUNTING_DB_PASSWORD');
assert.equal(
  exampleUrl,
  `postgresql://accounting:${examplePassword}@127.0.0.1:5432/accounting_os`,
  '.env.example password and DATABASE_URL must agree',
);

assert.match(readme, /008_v0_3_1_review_fixes\.sql/, 'README must list migration 008');
assert.match(readme, /009_bank_directory_and_logos\.sql/, 'README must list migration 009');
assert.match(gitignore, /^next-env\.d\.ts$/m, 'generated next-env.d.ts files must be ignored');
assert.match(webPackage.scripts?.typecheck ?? '', /\bnext typegen\b/, 'typecheck must generate Next.js types first');
assert.match(nextConfig, /agentRules:\s*false/, 'Next.js dev must not generate tracked agent instruction files');
assert.match(workflow, /git status --porcelain --untracked-files=all/, 'CI must detect untracked generated files');

console.log('PASS local configuration invariants');

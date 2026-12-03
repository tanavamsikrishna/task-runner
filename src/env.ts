/**
 * Load `.env` files before `tasks.ts` is imported.
 *
 * Walks from the working directory up to `/` and calls `process.loadEnvFile`
 * on each existing `.env`. Missing files are skipped. `loadEnvFile` does not
 * override variables already set, so the shell wins, then the nearest file.
 */

import { existsSync } from "node:fs";
import { dirname, join, resolve } from "node:path";

export function loadEnvFiles(cwd = process.cwd()): void {
  let dir = resolve(cwd);
  for (;;) {
    const file = join(dir, ".env");
    if (existsSync(file)) process.loadEnvFile(file);
    const parent = dirname(dir);
    if (parent === dir) break;
    dir = parent;
  }
}

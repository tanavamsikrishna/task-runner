import { describe, expect, test } from "bun:test";
import { mkdtempSync, mkdirSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { loadEnvFiles } from "../src/env.ts";

/** Isolate `process.env` so a walk to `/` cannot leak real `.env` values. */
function withEnv(run: () => void): void {
  const prev = { ...process.env };
  try {
    run();
  } finally {
    for (const key of Object.keys(process.env)) {
      if (!(key in prev)) delete process.env[key];
    }
    Object.assign(process.env, prev);
  }
}

describe("loadEnvFiles", () => {
  test("nearer .env files win; ancestors up to / are loaded; the shell wins", () => {
    const root = mkdtempSync(join(tmpdir(), "trn-env-load-"));
    const home = join(root, "home");
    const mid = join(home, "mid");
    const cwd = join(mid, "proj");
    mkdirSync(cwd, { recursive: true });
    writeFileSync(join(root, ".env"), "FROM_ABOVE=above\n");
    writeFileSync(
      join(home, ".env"),
      "FROM_HOME=home\nSHARED=home\nMID_WINS=home\nPRESET=file\n",
    );
    writeFileSync(join(mid, ".env"), "FROM_MID=mid\nMID_WINS=mid\n");
    writeFileSync(join(cwd, ".env"), "FROM_CWD=cwd\nSHARED=cwd\n");

    withEnv(() => {
      for (const key of [
        "FROM_ABOVE",
        "FROM_HOME",
        "FROM_MID",
        "FROM_CWD",
        "SHARED",
        "MID_WINS",
      ]) {
        delete process.env[key];
      }
      process.env.PRESET = "shell";
      loadEnvFiles(cwd);
      expect(process.env.FROM_HOME).toBe("home");
      expect(process.env.FROM_MID).toBe("mid");
      expect(process.env.FROM_CWD).toBe("cwd");
      expect(process.env.SHARED).toBe("cwd");
      expect(process.env.MID_WINS).toBe("mid");
      expect(process.env.PRESET).toBe("shell");
      expect(process.env.FROM_ABOVE).toBe("above");
    });
  });
});

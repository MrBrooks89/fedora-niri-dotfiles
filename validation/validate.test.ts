import { expect, test } from "bun:test";
import { copyFileSync, mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";

test("rejects whitespace in a committed contribution on a clean checkout", () => {
  const fixture = mkdtempSync(join(tmpdir(), "dotfiles-validation-"));
  const git = (...args: string[]) => {
    const result = Bun.spawnSync(["git", ...args], { cwd: fixture });
    if (result.exitCode !== 0) throw new Error(result.stderr.toString());
    return result.stdout.toString().trim();
  };

  try {
    mkdirSync(join(fixture, "validation"));
    copyFileSync(join(import.meta.dir, "validate.ts"), join(fixture, "validation/validate.ts"));
    git("init", "--quiet");
    git("config", "user.name", "Validation Fixture");
    git("config", "user.email", "validation@example.invalid");
    git("config", "commit.gpgSign", "false");
    git("config", "core.hooksPath", "/dev/null");
    git("add", "validation");
    git("commit", "--quiet", "-m", "Base");
    const base = git("rev-parse", "HEAD");
    writeFileSync(join(fixture, "contribution.txt"), "trailing space \n");
    git("add", "contribution.txt");
    git("commit", "--quiet", "-m", "Contribution");
    expect(git("status", "--porcelain")).toBe("");

    const result = Bun.spawnSync(
      [process.execPath, "validation/validate.ts", "--base", base, "--check", "whitespace"],
      { cwd: fixture },
    );
    expect(result.exitCode).toBe(1);
    expect(result.stdout.toString()).toContain("contribution.txt:1: trailing whitespace");
  } finally {
    rmSync(fixture, { recursive: true, force: true });
  }
});

test("reports an unavailable recorder test prerequisite", () => {
  const result = Bun.spawnSync(
    [process.execPath, "validation/validate.ts", "--check", "recorder finalization"],
    {
      cwd: join(import.meta.dir, ".."),
      env: { ...process.env, LUAU_BIN: "/dev/null/luau" },
    },
  );
  expect(result.exitCode).toBe(0);
  expect(result.stdout.toString()).toContain("SKIP recorder finalization: missing /dev/null/luau");
});

import { expect, test } from "bun:test";
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";

const template = readFileSync(join(import.meta.dir, "../noctalia-greeter/greeter.toml"), "utf8");

test.each([
  ["tracked", template],
  ["compact", template.replaceAll(" = ", "=")],
])("the greeter and greetd stage the same login defaults with %s TOML", (_, sourceToml) => {
  const stage = mkdtempSync(join(tmpdir(), "stage-greeter-"));
  try {
    const source = join(stage, "source.toml");
    writeFileSync(source, sourceToml);
    const result = Bun.spawnSync([
      "bash", join(import.meta.dir, "../configure-noctalia-greeter.sh"),
      "--stage-login", "example_user", source, stage,
    ]);
    expect(result.stderr.toString()).toBe("");
    expect(result.exitCode).toBe(0);
    const greeter = Bun.TOML.parse(readFileSync(join(stage, "greeter.toml"), "utf8"));
    const greetd = Bun.TOML.parse(readFileSync(join(stage, "greetd.toml"), "utf8"));
    expect(greeter).toMatchObject({
      ...Bun.TOML.parse(template),
      user: { default: "example_user" },
      session: { default: "Niri" },
    });
    expect(greetd).toMatchObject({
      default_session: {
        user: "greetd",
        command: "/usr/local/bin/noctalia-greeter-session -- --session Niri --user example_user",
      },
    });
  } finally {
    rmSync(stage, { recursive: true, force: true });
  }
});

import { expect, test } from "bun:test";
import { mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";

function derive(vendorUnit: string) {
  const scratch = mkdtempSync(join(tmpdir(), "greeter-vendor-unit-"));
  try {
    const input = join(scratch, "systemd-user-sessions.service");
    writeFileSync(input, vendorUnit);
    return Bun.spawnSync([
      "bash", join(import.meta.dir, "../configure-noctalia-greeter.sh"),
      "--stage-user-sessions", input,
    ]);
  } finally {
    rmSync(scratch, { recursive: true, force: true });
  }
}

test("preserves vendor directives and removes only the network.target After dependency", () => {
  const vendor = [
    "# vendor comments", "[Unit]", "Description=Permit User Sessions",
    "After =remote-fs.target network.target home.mount network-online.target",
    "After=network.target", "After=custom.target", "Wants=network.target",
    "[Service]", "Type=oneshot", "ExecStart=/vendor/sessions start",
    "ExecStop=/vendor/sessions stop", "TimeoutStartSec=42", "",
  ].join("\n");
  const result = derive(vendor);
  expect(result.exitCode).toBe(0);
  expect(result.stdout.toString()).toBe(vendor
    .replace("remote-fs.target network.target home.mount", "remote-fs.target home.mount")
    .replace("After=network.target\n", ""));
});

test.each([
  ["missing", "[Unit]\nAfter=home.mount\n[Service]\n"],
  ["continued", "[Unit]\nAfter=home.mount \\\n network.target\n[Service]\n"],
  ["quoted", '[Unit]\nAfter="network.target"\n[Service]\n'],
])("rejects %s vendor ordering without emitting an override", (_kind, vendor) => {
  const result = derive(vendor);
  expect(result.exitCode).toBe(1);
  expect(result.stderr.toString()).toContain("cannot derive systemd-user-sessions override");
  expect(result.stdout.toString()).toBe("");
});

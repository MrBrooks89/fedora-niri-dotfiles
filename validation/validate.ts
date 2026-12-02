import { copyFileSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { resolve } from "node:path";
import { parseArgs } from "node:util";

const root = resolve(import.meta.dir, "..");
const { values } = parseArgs({
  options: { base: { type: "string", default: "origin/main" }, check: { type: "string" } },
});
const base = values.base;
const bash = (path: string, ...args: string[]) => ["bash", path, ...args];
const luau = process.env.LUAU_BIN || "luau";

type Check = { name: string; requires?: string[]; optional?: string[] } & (
  { commands: string[][]; quiet?: boolean } | { files: string[] } | { run: () => void }
);

function run(command: string[], quiet = false) {
  const result = Bun.spawnSync(command, { cwd: root, stdout: "pipe", stderr: "pipe" });
  if (!quiet || result.exitCode !== 0) {
    process.stdout.write(result.stdout);
    process.stderr.write(result.stderr);
  }
  if (result.exitCode !== 0) throw new Error(`${command.join(" ")} exited ${result.exitCode}`);
}

function validateNiri() {
  const scratch = mkdtempSync(resolve(tmpdir(), "validate-niri-"));
  try {
    const config = resolve(scratch, "config.kdl");
    copyFileSync(resolve(root, "niri/config.kdl"), config);
    // Match the bootstrap fallback for this generated include.
    writeFileSync(resolve(scratch, "noctalia.kdl"), "// Generated theme placeholder\n");
    run(["niri", "validate", "-c", config]);
  } finally {
    rmSync(scratch, { recursive: true, force: true });
  }
}

const checks: Check[] = [
  { name: "whitespace", commands: [
    ["git", "diff", "--check", `${base}...HEAD`, "--"],
    ["git", "diff", "--check", "HEAD", "--"],
  ] },
  { name: "shell syntax", commands: [
    "bootstrap-fedora44-niri-v3.sh",
    "bootstrap/dotfiles-checkout.sh",
    "bootstrap/activate-dotfiles.sh",
    "bootstrap/download-installers.sh",
    "bootstrap/provisioning-plan.sh",
    "install-noctalia-greeter.sh",
    "configure-noctalia-greeter.sh",
    "niri/screenshot.sh",
    "noctalia/plugins/command-center/dispatch-action.sh",
    "noctalia/plugins/command-center/capture-tools.sh",
    "noctalia/plugins/command-center/list-applications.sh",
    "webapps/fedora-web-app",
    "reminders/install.sh",
  ].map(path => ["bash", "-n", path]) },
  { name: "TOML and JSON", files: [
    "noctalia/config.toml", "noctalia-greeter/greeter.toml", "noctalia-greeter/sync.toml",
    "noctalia/palettes/DraculaMrBrooks.json",
  ] },
  { name: "bootstrap help and preview", quiet: true, commands: [
    bash("bootstrap-fedora44-niri-v3.sh", "--help"), bash("bootstrap-fedora44-niri-v3.sh", "--dry-run"),
  ] },
  { name: "bootstrap checkout selection", commands: [bash("bootstrap/tests/test-dotfiles-checkout.sh")] },
  { name: "bootstrap provisioning plan", commands: [bash("bootstrap/tests/test-provisioning-plan.sh")] },
  { name: "bootstrap download installers", commands: [bash("bootstrap/tests/test-download-installers.sh")] },
  { name: "Niri activation", requires: ["niri"], commands: [bash("bootstrap/tests/test-niri-activation.sh")] },
  { name: "capture saves", commands: [bash("noctalia/plugins/command-center/tests/test-capture-saves.sh")] },
  { name: "capture OCR", commands: [bash("noctalia/plugins/command-center/tests/test-capture-ocr.sh")] },
  { name: "Zsh dotfiles alias", requires: ["zsh"], commands: [bash("bootstrap/tests/test-zsh-dotfiles-alias.sh")] },
  { name: "Zsh Starship", requires: ["zsh"], commands: [bash("bootstrap/tests/test-zsh-starship.sh")] },
  { name: "reminders", optional: ["systemd-analyze"], commands: [bash("reminders/tests/test-fedora-reminder.sh")] },
  { name: "web apps", requires: ["gio", "desktop-file-validate"], commands: [bash("webapps/tests/test-fedora-web-app.sh")] },
  { name: "recorder finalization", requires: [luau], commands: [bash("noctalia/plugins/screen-recorder/test-finalization.sh")] },
  { name: "Command Center selection", requires: [luau], commands: [bash("noctalia/plugins/command-center/test-selection.sh")] },
  { name: "Niri configuration", requires: ["niri"], run: validateNiri },
  { name: "Noctalia configuration", requires: ["noctalia"], commands: [["noctalia", "config", "validate", "noctalia/config.toml"]] },
  { name: "Noctalia command-center lint", requires: ["noctalia"], commands: [["noctalia", "plugins", "lint", "noctalia/plugins/command-center"]] },
  { name: "validation runner", commands: [[process.execPath, "test", "validation/validate.test.ts"]] },
  { name: "greeter login staging", commands: [[process.execPath, "test", "validation/greeter-login.test.ts"]] },
  { name: "greeter vendor unit staging", commands: [[process.execPath, "test", "validation/greeter-user-sessions.test.ts"]] },
];

const selected = values.check ? checks.filter(check => check.name === values.check) : checks;
if (!selected.length) {
  console.error(`Unknown check: ${values.check}`);
  process.exit(2);
}

let failed = false;
for (const check of selected) {
  const missing = check.requires?.filter(tool => !Bun.which(tool, { cwd: root }));
  if (missing?.length) {
    console.log(`SKIP ${check.name}: missing ${missing.join(", ")}`);
    continue;
  }
  for (const tool of check.optional ?? []) {
    if (!Bun.which(tool, { cwd: root })) console.log(`NOTE ${check.name}: optional ${tool} unavailable`);
  }

  console.log(`RUN  ${check.name}`);
  try {
    if ("commands" in check) {
      for (const command of check.commands) run(command, check.quiet);
    } else if ("run" in check) {
      check.run();
    } else {
      for (const file of check.files) {
        const source = readFileSync(resolve(root, file), "utf8");
        try {
          if (file.endsWith(".toml")) Bun.TOML.parse(source);
          else JSON.parse(source);
        } catch (error) {
          throw new Error(`${file}: ${error}`);
        }
      }
    }
    console.log(`PASS ${check.name}`);
  } catch (error) {
    failed = true;
    console.error(`FAIL ${check.name}: ${error instanceof Error ? error.message : error}`);
  }
}

process.exitCode = failed ? 1 : 0;

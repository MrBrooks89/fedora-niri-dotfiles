import { constants, copyFileSync, existsSync, mkdirSync, readdirSync, readFileSync } from "node:fs";
import { homedir } from "node:os";
import { isAbsolute, join } from "node:path";

const source = join(import.meta.dir, "templates");
const configHome = process.env.XDG_CONFIG_HOME;
const target = join(
  configHome && isAbsolute(configHome) ? configHome : join(homedir(), ".config"),
  "herdr-core",
  "templates",
);

const templates = readdirSync(source)
  .filter((name) => name.endsWith(".md"))
  .map((name) => ({ source: join(source, name), target: join(target, name) }));

for (const template of templates) {
  if (
    existsSync(template.target) &&
    !readFileSync(template.source).equals(readFileSync(template.target))
  ) {
    console.error(`Existing template differs. Preserve or move it before installing: ${template.target}`);
    process.exit(1);
  }
}

mkdirSync(target, { recursive: true });
for (const template of templates) {
  if (!existsSync(template.target)) {
    copyFileSync(template.source, template.target, constants.COPYFILE_EXCL);
  }
}

console.log(`Available in ${target}: ${templates.length} Fedora role templates.`);

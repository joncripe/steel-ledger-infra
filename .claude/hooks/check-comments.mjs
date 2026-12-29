import { execSync } from "node:child_process";
import { readFileSync } from "node:fs";

process.chdir(process.env.CLAUDE_PROJECT_DIR ?? ".");

const allowed =
  /^(?:v\d\S*|See \S+|(?!TODO|FIXME|HACK|XXX|NOTE)[A-Z][\w'&/.-]*(?: [\w'&/.-]+){0,4}(?<!\.))$/;
const quoted = /"[^"]*"|'[^']*'/g;

const git = (command) =>
  execSync(`git ${command} -- "*.yml" "*.yaml"`, { encoding: "utf8" });

const diff = git("diff --unified=0 --no-color --merge-base origin/main");
const changedLines = (diff.match(/^\+.*/gm) ?? []).map((line) => line.slice(1));
const newFiles = git("ls-files -z --others --exclude-standard").split("\0");
const newLines = newFiles
  .filter(Boolean)
  .flatMap((file) => readFileSync(file, "utf8").split(/\r?\n/));

const broken = [...changedLines, ...newLines].filter((line) => {
  const code = line.replace(quoted, (text) => "_".repeat(text.length));
  const start = code.search(/(?<!\S)#/);
  return start !== -1 && !allowed.test(line.slice(start + 1).trim());
});

if (broken.length) {
  console.error(
    `Remove these YAML comments. Only a label of up to five words or "See <path or URL>" is allowed. Put how it works in names, and why in an ADR.\n${broken.join("\n")}`,
  );
  process.exitCode = 2;
}

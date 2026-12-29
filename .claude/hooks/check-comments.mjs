import { execSync } from "node:child_process";

const allowed =
  /^(?:v\d\S*|See \S+|(?!TODO|FIXME|HACK|XXX|NOTE)[A-Z][\w'&/.-]*(?: [\w'&/.-]+){0,4}(?<!\.))$/;

const diff = execSync(
  'git diff --unified=0 --no-color --merge-base origin/main -- "*.yml" "*.yaml"',
  { cwd: process.env.CLAUDE_PROJECT_DIR, encoding: "utf8" },
);
const comments = [
  ...diff.matchAll(/^\+(?:.*?[ \t])?#(?:[ \t]+(.*\S))?[ \t]*$/gm),
];
const broken = comments.filter(([, text]) => !allowed.test(text));

if (broken.length) {
  console.error(
    `Remove these YAML comments. Only a label of up to five words or "See <path or URL>" is allowed. Put how it works in names, and why in an ADR.\n${broken.map(([line]) => line).join("\n")}`,
  );
  process.exitCode = 2;
}

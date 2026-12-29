import { existsSync, readFileSync } from "node:fs";
import { execFileSync } from "node:child_process";
import { dirname } from "node:path";

const label =
  /^(?!TODO|FIXME|HACK|XXX|NOTE)[A-Z][\w'&/.-]*(?: [\w'&/.-]+){0,4}(?<!\.)$/;
const rootsFile = ".github/terraform-roots.json";
const setupFile = ".github/actions/terraform-setup/action.yml";
const errors = [];

// Error output
function report(file, line, message) {
  errors.push(
    process.env.GITHUB_ACTIONS
      ? `::error file=${file},line=${line}::${message}`
      : `${file}:${line}: ${message}`,
  );
}

// Label or pointer test
function isAllowed(text) {
  if (/^checkov:skip=\w+:\S/.test(text)) return true;
  const target = /^See (\S+)$/.exec(text)?.[1];
  if (target) return target.startsWith("https://") || existsSync(target);
  return label.test(text.replace(/^--- (.+?) -+$/, "$1"));
}

// Comment shape
function checkComments(file, source) {
  let previous = -2;
  source.split("\n").forEach((line, index) => {
    const code = line.replace(/"(?:\\.|[^"\\])*"/g, (text) =>
      "_".repeat(text.length),
    );
    const start = code.search(/#|\/\/|\/\*/);
    if (start === -1) return;
    const text = line.slice(start).replace(/^(?:#|\/\/|\/\*)/, "").trim();
    const isSkip = text.startsWith("checkov:skip=");
    const isBlock = code.startsWith("/*", start);
    const trailing = code.slice(0, start).trim() !== "";
    const stacked = !isSkip && previous === index - 1;
    if (!isSkip) previous = index;
    if (!isBlock && !trailing && !stacked && isAllowed(text)) return;
    report(
      file,
      index + 1,
      "Comments only say where something is: one line of its own, either a label of up to five words (# Env subzones) or a pointer (# See <repo path or https URL>). Put how it works in names or descriptions, and why in an ADR.",
    );
  });
}

// Root folders and state keys
function checkRoot(file, source, roots) {
  const key = /backend "s3" \{[^}]*?\bkey\s*=\s*"([^"]+)"/.exec(source)?.[1];
  if (!key) return;
  const root = roots.find(({ dir }) => dir === dirname(file));
  if (!root) {
    report(file, 1, `Add ${dirname(file)} to ${rootsFile}.`);
  } else if (!key.startsWith(`${root.env}/`)) {
    report(file, 1, `The state key must start with ${root.env}/. See docs/adr/0008-ci-plan-apply-role-split.md.`);
  }
}

// Local Terraform version
function checkTerraform() {
  const expected = /terraform-version:[^]*?default: "([^"]+)"/.exec(
    readFileSync(setupFile, "utf8"),
  )[1];
  let installed = "missing";
  try {
    const output = execFileSync("terraform", ["version", "-json"], {
      encoding: "utf8",
    });
    installed = JSON.parse(output).terraform_version;
  } catch (error) {
    if (error.code !== "ENOENT") throw error;
  }
  if (installed === expected) return;
  report(
    setupFile,
    1,
    `CI uses Terraform ${expected}, but yours is ${installed}. Install ${expected}, or change the version here to upgrade CI.`,
  );
}

const { roots } = JSON.parse(readFileSync(rootsFile, "utf8"));
const files = execFileSync(
  "git",
  ["ls-files", "--cached", "--others", "--exclude-standard", "*.tf"],
  { encoding: "utf8" },
)
  .split("\n")
  .filter((file) => file && existsSync(file));

for (const file of files) {
  const source = readFileSync(file, "utf8").replaceAll("\r\n", "\n");
  checkComments(file, source);
  checkRoot(file, source, roots);
}

if (!process.env.GITHUB_ACTIONS) checkTerraform();

// Missing root folders
for (const { dir } of roots) {
  if (!existsSync(dir)) report(rootsFile, 1, `${dir} doesn't exist.`);
}

console.log(errors.join("\n") || `${files.length} Terraform files passed.`);
process.exitCode = errors.length ? 1 : 0;

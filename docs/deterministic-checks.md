# Deterministic checks

These repos are built with a coding agent. An agent can miss or misread a written rule, but a failing check gives the same answer every time.

## The approach

When a rule matters, use the first of these that can enforce it:

1. **GitHub settings**, such as branch protection and required SHA pinning.
2. **Types, linters and tests**, with error messages that say how to fix the problem.
3. **A small script in CI**, when no tool covers it.
4. **A line in `CLAUDE.md`**, only for judgment calls. Delete it once a check covers it.

When an agent gets something wrong, fix the cause with a check, not another line of prose.

## Comments

Comments go stale, nothing tests them, and agents treat them as fact. In TypeScript, Swift and Terraform they only say where something is:

- a label of up to five words: `// Sign-in form`
- a pointer to a file or an https URL: `// See docs/adr/0001-web-stack.md`

How code works belongs in names, types and tests. Why it works that way belongs in an ADR. Checkov skips keep their reasons.

The linters check a comment's shape, not its meaning, so a short "how" comment can still get through. Workflow files aren't covered.

## Features

Each feature keeps its code, styles and tests in one folder. Features don't import each other, and shared code moves up a level. A change then touches one folder, and an agent has less to read.

The web linter enforces this. Swift has no import between folders to check, so there it's a convention.

## Agent docs

`CLAUDE.md` loads in every session, so it stays short, links to the rest and doesn't repeat what a check enforces.

## Trade-offs

- Each check is code to maintain.
- Oxlint's plugin support is in alpha, so an upgrade may break the web rules.
- Losing a useful comment is possible. Facts the Terraform code can't show are in [gotchas.md](gotchas.md).

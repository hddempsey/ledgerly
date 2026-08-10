# Ledgerly — Codex project brief

Use this file as the pinned context for work in this repository.

## What this project is

Ledgerly is a private, single-owner, localhost-first Rails finance dashboard. It
connects to Plaid, stores normalized banking and investment data in SQLite, shows
transactions and balances, projects account growth, and supports optional local or
OpenAI-compatible model analysis.

The current stack is Ruby 3.4.10, Rails 8.1.3.1, Plaid 38.0.0, SQLite, Hotwire,
Stimulus, Solid Queue, and Active Record Encryption.

## Non-negotiable boundaries

- Keep the app single-user and loopback-only unless the user explicitly changes
  that scope.
- Keep Plaid access tokens, model API keys, insight context, and insight results
  encrypted at rest. Never log or expose them.
- Never commit API keys or other credentials. Before every commit, inspect the
  staged filenames and diff; keep `.env`, `config/master.key`, setup tokens,
  access tokens, passwords, and encryption keys unstaged and ignored. If a
  suspected secret is found, stop without printing its value.
- Never send financial data to a model automatically. The user must select the
  scope, inspect the redacted preview, and explicitly click **Send**.
- Do not expose Plaid IDs, account masks, institution names, tokens, or unselected
  transactions in model context.
- Prefer Plaid Sandbox and the existing environment-isolated launch scripts.
- Preserve the existing password, durable-session, CSRF, lockout, and webhook
  signature-verification protections.
- Follow `TESTING.md` for every change. Behavior changes start with a failing test,
  defects receive regression tests, and executable application Ruby remains at
  100% line, branch, and per-file coverage.
- Any architectural, security, setup, or user-visible behavior change also updates
  `README_FOR_USER.md`.

## Where to look first

- `app/models/` — encrypted and persisted domain records.
- `app/controllers/` — authenticated request handlers and page orchestration.
- `app/services/` — Plaid clients/sync, growth projections, redacted insight context,
  and model-provider adapters.
- `app/jobs/` — Solid Queue work for Plaid refreshes and insight analysis.
- `app/views/` and `app/javascript/controllers/` — UI and Hotwire/Stimulus behavior.
- `config/routes.rb` and `db/migrate/` — public entry points and schema history.
- `test/` — executable documentation for authentication, sync, redaction, growth,
  providers, webhooks, and browser setup.
- `README_FOR_USER.md` — complete setup, security, behavior, and limitations guide.

## Main workflows

1. First-run setup creates the single owner and closes registration.
2. Plaid Link creates a short-lived browser public token; Rails exchanges it and
   stores the encrypted access token on the backend.
3. Account refresh stages remote account, transaction, and investment responses
   before applying one short atomic local transaction. Solid Queue serializes
   duplicate jobs per Plaid Item, stale prepared snapshots are rejected at commit,
   staging is bounded, and the services remain idempotent.
4. Growth projections use the latest real balance plus per-account assumptions;
   they do not invent historical snapshots.
5. Insight runs build and encrypt a bounded, redacted transaction context, show the
   exact JSON plus its fixed safety instruction, and send that frozen JSON only
   after approval. The background job never reconstructs approved financial data
   or automatically resends an interrupted delivery.

## Normal commands

```sh
# Initial setup or later local start
script/bootstrap_ruby
bin/setup
bin/dev

# Explicit Plaid environments
bin/dev-sandbox
bin/dev-production

# Verification
CI=1 bin/rails test
bin/rails db:test:prepare test:system
bin/rubocop
bin/brakeman --quiet --no-pager --exit-on-warn --exit-on-error
bin/bundler-audit check --update
bin/importmap audit
bin/secret-scan
RAILS_ENV=test bin/rails db:seed:replant
bin/rails assets:precompile
```

The app is expected at `http://127.0.0.1:3000`. Keep `.env`, SQLite databases,
setup tokens, and encryption keys local and ignored. For changes, inspect the
current branch and working tree first, make the smallest focused edit, begin every
behavior change with a failing test, and run the full `TESTING.md` definition of
done before reporting completion. Do not push, delete, or rewrite anything
without explicit user permission. Before committing, review `git status --short`,
`git diff --cached --name-only`, and the staged diff for accidental credentials.

## Working style for Codex

Explain non-obvious Rails or security code with learning-oriented comments. Avoid
unrequested dependencies, broad refactors, formatting sweeps, and public-deployment
assumptions. When a request is ambiguous, favor the existing localhost-first and
explicit-sharing design and call out the assumption before editing.

## Developing features with Superpowers Optimized

Superpowers Optimized is a workflow layer made of skills. Codex loads a skill's
full instructions when the request matches its description, so ordinary language
is usually enough. For an explicit route, say, for example, `Use the
superpowers-optimized:brainstorming skill for this feature.` The repository's
`AGENTS.md` and the user's current instructions take precedence over a skill.

For a non-trivial feature, use Codex **Plan mode** first (`/plan` or Shift+Tab):

1. State the goal, relevant context, constraints, and observable definition of done.
2. Let `using-superpowers` route the request. Use `premise-check` first when it is
   unclear whether the feature should exist, then `brainstorming` to compare
   approaches and obtain explicit design approval.
3. Review and approve the design saved under `docs/specs/`. `writing-plans` then
   creates a TDD-ordered implementation plan under `docs/plans/` with exact files,
   steps, and verification commands. Review and approve that plan too.
4. Switch back to **Default mode** for edits. Ask to execute the approved plan
   inline with `executing-plans`. Request subagent or parallel execution explicitly
   only when independent tasks justify it.
5. During implementation, `test-driven-development` enforces red, green, refactor;
   `verification-before-completion` requires fresh command evidence; and
   `requesting-code-review` checks the finished diff against the requirements.
6. Invoke `finishing-a-development-branch` only when choosing whether to merge,
   open a PR, keep the branch, or discard it. Summarize the scope before each
   commit, and never push without the user's explicit permission.

The main feature-development skills are:

| Need | Skill |
| --- | --- |
| Route any technical task | `using-superpowers` |
| Validate that a proposed feature is worthwhile | `premise-check` |
| Turn the feature idea into an approved design | `brainstorming` |
| Convert the design into executable, test-first tasks | `writing-plans` |
| Implement an approved plan inline | `executing-plans` |
| Add or change behavior safely | `test-driven-development` |
| Prove the result with fresh checks | `verification-before-completion` |
| Review requirements, regressions, and security | `requesting-code-review` |
| Decide the verified branch's final outcome | `finishing-a-development-branch` |

Use narrower skills when the task calls for them: `systematic-debugging` for a
bug before attempting a fix, `refactoring` for behavior-preserving restructuring,
`frontend-design` for UI work, `dependency-management` for upgrades or CVEs, and
`performance-investigation` for measured performance problems.

Example Plan-mode prompt:

```text
Design <feature> for Ledgerly using Superpowers Optimized. Read the actual code
before proposing changes. Preserve the single-user, localhost-first model and
explicit approval before sharing financial data. Done means <observable result>
with <target tests/checks>. Use premise-check if the value is uncertain, then
brainstorming and writing-plans. Do not implement until I approve the design and plan.
```

Example Default-mode handoff after approval:

```text
Execute docs/plans/<approved-plan>.md inline with executing-plans and TDD. Follow
the repository AGENTS.md, use the current branch unless I explicitly request a
worktree, keep changes scoped, and stop after verification and code review. Do not
commit until you summarize its scope, and do not push unless I explicitly approve it.
```

Plan mode improves context gathering and plan quality; the skills define the
specific design, testing, verification, and review discipline applied around it.
See the official OpenAI guidance on [Codex best practices](https://learn.chatgpt.com/guides/best-practices)
and [skills](https://developers.openai.com/plugins/concepts/skills).

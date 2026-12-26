# Ledgerly user and learning guide

Ledgerly is a single-user finance workspace that runs on your Mac. It caches Plaid
data in SQLite, renders it with Rails and Hotwire, projects asset-growth scenarios,
and sends a deliberately narrow transaction subset to a model only after you inspect
the exact context and click **Send**.

## Before you start

Enable macOS FileVault before storing real financial data. Ledgerly encrypts Plaid
access tokens, model API keys, insight contexts, and results at the application
level. Searchable account balances, names, and transactions must remain queryable
and therefore rely on full-disk encryption while the computer is off.

This milestone is localhost-first, single-user, US/USD-oriented, and Plaid
Sandbox-first. It is not financial advice.

## Setup

The repository pins Ruby 3.4.13 in both `.ruby-version` and `.tool-versions`.
Rails is 8.1.x.

If you use `mise` or `asdf` (or have Homebrew `ruby@3.4` installed):

```sh
script/bootstrap_ruby
```

If Ruby 3.4 is already active:

```sh
bin/setup
```

`bin/setup` installs gems, creates a mode-`0600` `.env`, creates the primary and
Solid Queue databases, prints a one-time owner token, and starts the app. Visit
<http://127.0.0.1:3000/setup>, enter that token, and create a password of at least
12 characters. Registration closes after that owner is created.

Later starts use:

```sh
bin/dev
```

`bin/dev` starts both Puma (the web server) and Solid Queue (background jobs).
Puma binds to `127.0.0.1`, not every network interface.

## Plaid Sandbox and production

Create a Plaid developer account, then enter the client ID and the newly rotated
environment-specific secrets directly in the ignored `.env`. Never paste them into
chat, source code, screenshots, or issues:

```dotenv
PLAID_ENV=sandbox
PLAID_CLIENT_ID=your-client-id
PLAID_SANDBOX_SECRET=your-sandbox-secret
PLAID_PRODUCTION_SECRET=your-production-secret
```

Launch explicitly against Sandbox:

```sh
bin/dev-sandbox
```

Launch explicitly against Plaid production:

```sh
bin/dev-production
```

Both commands prepare the correct database before starting Puma and Solid Queue.
Sandbox continues to use `storage/development.sqlite3`; production mode uses
`storage/development_production.sqlite3`. Their queue databases are separate too.
This isolation matters because access tokens created by one Plaid environment are
invalid in the other. Each database has its own owner setup and connected accounts,
while both use the encryption keys from the same local `.env`. The first launch of
either database prints its one-time owner setup token.

The older `PLAID_SECRET` variable remains a compatibility fallback, but separate
variables are safer. `bin/dev` uses the `PLAID_ENV` value in `.env`; prefer the two
explicit commands above to avoid launching the wrong mode. The Accounts heading
always displays the active Plaid environment.

On **Accounts**, choose:

- **Connect banking account** for the Transactions product.
- **Connect investment account** for the Investments product.

Keeping these actions separate avoids asking institutions for unrelated products.
Plaid Link gives the browser a short-lived public token. Rails exchanges it on the
backend and stores the resulting access token encrypted. The browser never receives
the access token.

Sandbox institutions and credentials are shown inside Plaid Link. Production access,
real-institution coverage (including Fidelity availability), and Plaid approval are
outside this milestone.

## What refresh does

A successful connection queues an immediate sync. **Refresh** queues the same
idempotent services manually, and Solid Queue repeats them every four hours while
the app is running.

The sync flow is:

1. `/accounts/get` refreshes account metadata and balances.
2. `/transactions/sync` follows Plaid's cursor through every page, reconciles added,
   modified, and removed records, and restarts safely if data mutates mid-pagination.
3. Investments holdings, securities, and investment transactions are normalized
   into local records.
4. At most one real balance snapshot per account is stored per day.

Ledgerly fetches all required Plaid pages before opening the short SQLite write
transaction that applies the normalized snapshot. If a later product fails, earlier
financial writes roll back together. Solid Queue serializes refresh jobs for each
Plaid Item, so duplicate verified webhooks cannot race an older cursor over a newer
one. Plaid's raw diagnostic text is discarded; only an explicit bounded display
message or Ledgerly's fixed safe fallback can reach the UI or stored sync status.
An older long-running snapshot is discarded if a newer sync has already claimed the
Item. Staging is capped at 100,000 Plaid records per product sync so an unexpectedly
large response fails safely instead of exhausting the worker's memory.

The UI reports stale sync times and connection errors without showing tokens. Update
mode endpoints are present for reconnect flows. Optional public webhooks use
`PLAID_WEBHOOK_URL`; they are accepted only after Plaid's ES256 signature and exact
body hash verify. Localhost operation never depends on a webhook.
Verified webhook tokens must use ES256, identify a current unexpired Plaid key,
match the exact request body, and have been issued within five minutes (with only a
small future-clock tolerance). Repeated valid delivery is harmless because sync is
idempotent.

The Accounts page lists each institution-level Plaid Item separately. **Remove
connection** calls Plaid's `/item/remove` endpoint first, then permanently deletes
that Item's encrypted token and all cached accounts, transactions, holdings, and
snapshots. On Plaid's Trial plan, removal ends access but does not restore one of the
10 lifetime Production Item slots. Multiple accounts selected during one
institution connection remain accounts inside one Item.

## Transactions and accounts

Choose any accounts and click **Apply selection**. Clearing every checkbox gives
an empty result. **Save group** stores the applied accounts. Reuse a name to
replace its membership or select **Make default** to open that group on sign-in.
Filtering leaves bank connections and imported history intact.

Search runs on the server across full name, merchant name, and original
description. Sort and account
parameters survive 50-row pagination:

```text
view, account_id, account_ids[], group_id, q, sort, page
```

Plaid's amount convention is positive for money leaving an account. Ledgerly flips
it for display: spending is negative and deposits are positive. Non-USD records are
preserved and labeled; Ledgerly does not invent an exchange rate.

Institution links open in a new tab with `noopener` and `noreferrer`.

### Spending and monthly limits

Open Transactions to compare the selected accounts with the overall budget.
**Budget accounts** controls the overall set independently. Checking, savings
and credit cards start included. Changing your view never resets your limits.
Expand a category to see the calculation, inspect selected history, and save a
monthly limit. Clear the limit and save to remove it. Largest projected overages
come first. Search and sort affect the receipt list only.

For each account the forecast adds posted spending this month, bills still
expected this month and the flexible daily spending rate times the days left.
The rate uses up to 90 calendar days ending today, including quiet days, starting
at the first known posted record. Short histories can exaggerate the pace.
Only USD banking activity is used. Pending charges appear separately. A set with
no accounts, missing posted history or an account more than 24 hours out of
date shows an unavailable forecast. Check coverage before relying on estimates.

**Recurring bills and deposits** estimates monthly patterns from two or more
similar charges, and weekly or fortnightly patterns from three. It groups by
account, merchant or transaction name, and direction. Check the suggested
dates and amounts, dismiss incorrect matches or reset to automatic detection.
Deposits are informational. Recurring bills stay out of the flexible rate.

**Edit** on a posted banking transaction changes its spending category or
excludes it. Choose one transaction or that merchant from this imported record
onward, including other accounts. A single correction wins. Review, edit or
disable rules in **Exceptions** with their source account selected. The original
import and signed transaction amount remain unchanged. Category limits,
schedules and exceptions are stored in an encrypted owner preference field.
These changes do not change the data used for Insights.

Recognized transfers, card payments, income and investment trades are excluded.
Refunds reduce spending in their imported category. If a refund has a different
category, use Edit to match it to the purchase. Uncategorized deposits are
excluded by default. Estimates depend on import quality and may need correction.

## Asset Growth

Investment, retirement, savings, and cash-management accounts are eligible by
default. Historical chart segments contain only balance snapshots actually collected
by Ledgerly—no synthetic history is backfilled.

Each account stores an annual-return percentage and monthly-contribution assumption.
The projection compounds monthly from the latest balance for 1, 5, 10, or 20 years.
Missing, negative, and stale balances produce warnings. Zero and negative return
assumptions are valid scenarios. Projections are scenarios, not advice.

## Private model insights

Configure **Settings** for one of:

- Ollama native: for example `http://127.0.0.1:11434`, using `/api/chat`.
- OpenAI-compatible: for example a llama.cpp server, using
  `/v1/chat/completions`.

The API key is optional and encrypted. A saved key is never placed back into page
HTML: leave the blank field alone to preserve it, enter a nonblank replacement to
rotate it, or choose the explicit remove control to clear it. **Test connection**
sends only a fixed test sentence, never transaction data.

Loopback model servers may use HTTP. Every non-loopback server must use HTTPS with
certificate verification and TLS 1.2 or newer. Ledgerly rejects URL credentials,
queries, fragments, non-root base paths, unsafe schemes, malformed hosts, and
redirects. Provider requests have bounded connect/read timeouts and response size;
they also have a total wall-clock deadline, so a slow-drip response cannot occupy a
worker indefinitely. The bearer header is sent only when a key is configured.

Every analysis requires account selection and a date range. The preview contains
only:

- date;
- signed amount and currency;
- full transaction name;
- category, when available;
- labels such as `Account 1`.

It excludes Plaid IDs, account masks, institution names, balances, tokens, and
unselected records. More than 500 transactions is rejected. Names and categories
are treated as untrusted strings inside a JSON delimiter, the model receives no
tools, and returned Markdown is rendered through a strict tag-only sanitizer.
Nothing is transmitted automatically or periodically. Runs and results are stored
locally and can be deleted. The preview page also displays the fixed safety
instruction that accompanies the JSON. Approval freezes the encrypted preview, and
the background job sends that exact financial JSON byte-for-byte rather than
querying transactions again after approval.
If the worker is interrupted after delivery begins, a durable recovery job marks
the run failed with an explicit interrupted-delivery message. Ledgerly does not
automatically resend financial context whose delivery status is uncertain.

## Security and recovery

- Cookies are encrypted, HTTP-only, `SameSite=Strict`, and secure in production.
- Sessions are database-backed, expire after 30 days or 12 idle hours, and are
  revoked after password reset.
- Sign-in is rate-limited by source IP. Five failed owner-password attempts create
  a database-backed 15-minute account lockout; a successful login or local password
  reset clears the failure counter.
- Rails CSRF protection is active. Only the cryptographically verified Plaid webhook
  skips CSRF.
- Content Security Policy limits scripts, connections, frames, images, and other
  browser resources to Ledgerly and the narrow Plaid Link allowlist. Other standard
  Rails security headers remain enabled.
- `.env`, SQLite files, setup tokens, and `config/master.key` are ignored.
- SQLite files and `.env` are set to mode `0600`.
- Sensitive request parameter names are filtered. Transaction write SQL is silenced,
  and model context is never logged.
- Plaid credentials and encryption keys live only in the ignored `.env` or Rails
  credentials. Never paste them into frontend code, chat, issues, or repositories;
  rotate them immediately in the Plaid Dashboard if exposure is suspected.
- Before committing, inspect the staged filenames and diff. Stop and unstage the
  affected file if it contains an API key, token, password, or encryption key.
- The supported app is loopback-only HTTP. Any future public-facing deployment must
  terminate HTTPS, enable secure-cookie/TLS settings, and add production host
  authorization before accepting traffic.
- Keep Ruby, Rails, Plaid, and other dependencies patched. The verification commands
  below include static analysis and a current vulnerability-advisory audit.

Reset the local password (this also revokes sessions):

```sh
bin/rails app:reset_password EMAIL=owner@example.com PASSWORD='a new long password'
```

Generate a new first-run token only before an owner exists:

```sh
bin/rails app:first_run_token
```

For backups, stop `bin/dev`, then copy the entire `storage/` directory and `.env` to
an encrypted destination with access limited to the owner. Delete obsolete backups
when they are no longer needed. You need both. Losing the three
`ACTIVE_RECORD_ENCRYPTION_*` values makes encrypted Plaid tokens, model keys, and
insight content unrecoverable. Treat `.env` like a password vault export.

## How the Rails code fits together

Rails follows Model–View–Controller:

```text
Browser request
  → config/routes.rb chooses a controller action
  → app/controllers authorizes and prepares a query
  → app/models reads/writes SQLite
  → app/views renders HTML
  → Turbo replaces only the requested frame
```

The most useful folders for learning:

- `app/models`: database-backed Ruby classes. `has_many`, `belongs_to`, validations,
  encryption, and scopes live here.
- `app/controllers`: small request handlers. `before_action` callbacks enforce the
  session before actions run.
- `app/views`: ERB templates—HTML with `<%= Ruby expressions %>`.
- `app/services`: plain Ruby objects for substantial workflows such as Plaid sync,
  projections, context construction, and model adapters.
- `app/jobs`: durable work executed outside a web request by Solid Queue.
- `app/javascript/controllers`: Stimulus behavior attached through HTML `data-*`
  attributes.
- `db/migrate`: versioned instructions that build or change SQLite tables.
- `test`: Minitest examples that are also useful executable documentation.

Ruby punctuation you will see:

- `method!` conventionally means “raise if this cannot complete.”
- `method?` conventionally returns true/false.
- `record&.method` calls the method only when `record` is not `nil`.
- `value.presence` is a Rails helper returning `nil` for blank values.
- `-> { ... }` creates a lambda (a small callable block), often used by scopes.
- `symbol:` is shorthand for `symbol: symbol` in modern Ruby.

Important security and orchestration code has learning-oriented comments explaining
why it exists, not merely restating each line.

## Verification

Run:

```sh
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

`bin/ci` runs this canonical sequence. The Rails suite enforces 100% line, branch,
and per-file coverage for executable application Ruby. Browser tests exercise the
owner workflows without external services, WebMock rejects unstubbed external Ruby
HTTP, and the deterministic secret scanner checks high-confidence credential formats
in both the working tree and Git history. GitHub Actions reruns that guard and adds a
pinned TruffleHog scan for every other credential family. Credentialed URLs are owned
by the deterministic scanner so its one exact synthetic security-test fixture can be
reserved without excluding a path or weakening the rest of the history scan. CI also
refuses Brakeman warnings, scanner errors, or an outdated Brakeman release.

The complete definition of done is in `TESTING.md`: tests-first behavior changes,
a regression test for every defect, positive/negative/boundary/failure paths, and
mandatory security assertions for authentication, financial data, credentials,
encryption, logging, rendering, and network behavior. Skipped tests, real external
calls, live credentials, coverage exclusions, and unresolved Critical, High, or
Medium findings are not accepted.

## Known limitations

Plaid history depends on the institution and enabled product. Asset history starts
when Ledgerly begins collecting snapshots. V1 does not include automatic currency
conversion, tax analysis, mobile packaging, individualized financial advice, or a
public deployment. Public webhooks require a separately configured HTTPS URL.

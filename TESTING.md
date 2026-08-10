# Ledgerly testing and security standard

This is the definition of done for every future change. Ledgerly handles financial
records and credentials, so a passing happy-path test is not enough: behavior,
failure handling, and security boundaries must all be demonstrated by executable
tests.

## Required development practice

1. Write a failing test before changing behavior. For a defect, first reproduce the
   defect with a regression test.
2. Cover the positive case, negative case, meaningful boundaries, and failures of
   every dependency the code controls.
3. Make the smallest production change that passes the new test, then run the
   relevant narrow test and the complete suite.
4. Do not weaken, skip, quarantine, or exclude a test to make a change pass.
5. Keep test data synthetic. Tests must never use live credentials, real financial
   records, or external network services.

## Coverage gate

`CI=1 bin/rails test` measures the complete eager-loaded suite in one process.
Every executable project-owned Ruby line and branch under `app/` and `lib/` must
remain at 100%, both overall and per file. Do not add coverage exclusions for
defensive or inconvenient code: test reachable behavior or remove code proven to
be unreachable.

Coverage is a floor, not proof that behavior is correct. Assertions must still
exercise authorization, state changes, outputs, boundary values, and failure paths.
ERB and Stimulus behavior is verified with request and browser tests.

## Mandatory security tests

Any change touching the following areas must add focused security tests:

- authentication, setup, sessions, cookies, CSRF, ownership, lockout, or rate limits;
- transactions, accounts, balances, holdings, insights, or other financial data;
- Plaid tokens, model API keys, encryption keys, passwords, or setup tokens;
- encryption at rest, responses, redirects, flashes, logs, exceptions, or job arguments;
- inbound webhooks, Plaid Link, provider URLs, HTTP clients, TLS, redirects, timeouts,
  response limits, or network allowlists;
- Markdown/HTML rendering, Content Security Policy, or other security headers.

Use unique synthetic canaries to prove sensitive values do not cross a boundary.
Assert both what is allowed and what is rejected. Outbound HTTP must be stubbed;
WebMock rejects unstubbed connections except loopback browser-test infrastructure.

The security matrix follows OWASP ASVS Level 2 for sensitive-data applications,
the Rails security guidance, and OWASP guidance for secrets and outbound-request
protection:

- [OWASP ASVS](https://devguide.owasp.org/en/06-verification/01-guides/03-asvs/)
- [Rails Security Guide](https://guides.rubyonrails.org/security.html)
- [OWASP Secrets Management](https://cheatsheetseries.owasp.org/cheatsheets/Secrets_Management_Cheat_Sheet.html)
- [OWASP SSRF Prevention](https://cheatsheetseries.owasp.org/cheatsheets/Server_Side_Request_Forgery_Prevention_Cheat_Sheet.html)

## Required verification

Run `bin/ci` for the canonical local sequence. Before completion, its individual
checks must also be understandable and reproducible:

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

Brakeman runs offline locally. GitHub Actions additionally requires a recent
Brakeman release, reruns the deterministic high-confidence tree/history secret scan,
and runs immutable-version TruffleHog over the complete history. The deterministic
scanner owns credentialed-URL detection and one exact synthetic fixture exception;
TruffleHog scans every other credential family without path exclusions. A change is
not complete with a skipped test, known scanner error, warning, vulnerability, secret
finding, coverage gap, or unresolved Critical, High, or Medium security finding.

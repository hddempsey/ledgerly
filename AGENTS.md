# Repository rules

- Before planning, implementing, debugging, or reviewing code, read `README_FOR_CODEX.md` and follow its repository-specific guidance.
- Follow `TESTING.md` as the definition of done: tests first for behavior changes, a regression test for every defect, positive/negative/boundary/failure coverage, and the complete security matrix for sensitive changes.
- Keep executable application Ruby at 100% line, branch, and per-file coverage. Never add coverage exclusions, skipped tests, live credentials, real financial data, or unstubbed external network calls.
- Any architectural, security, setup, or user-visible behavior change must update `README_FOR_USER.md` in the same change.
- Never commit API keys, Plaid secrets or access tokens, encryption keys, passwords, setup tokens, `.env`, `config/master.key`, or any other credentials.
- Never log Plaid payloads, access tokens, model API keys, model context, or transaction data.
- Keep this application single-user and localhost-first unless the user explicitly changes that scope.
- Preserve explicit user approval before any financial data is sent to a model provider.

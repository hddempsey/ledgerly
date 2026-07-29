# Repository rules

- Any architectural, security, setup, or user-visible behavior change must update `README_FOR_USER.md` in the same change.
- Never log Plaid payloads, access tokens, model API keys, model context, or transaction data.
- Keep this application single-user and localhost-first unless the user explicitly changes that scope.
- Preserve explicit user approval before any financial data is sent to a model provider.

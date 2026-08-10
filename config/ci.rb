# Run using bin/ci

CI.run do
  step "Setup", "bin/setup --skip-server"

  step "Style: Ruby", "bin/rubocop"

  step "Security: Secret scan", "bin/secret-scan"
  step "Security: Gem audit", "bin/bundler-audit check --update"
  step "Security: Importmap vulnerability audit", "bin/importmap audit"
  brakeman = "bin/brakeman --quiet --no-pager --exit-on-warn --exit-on-error"
  brakeman += " --ensure-latest 7" if ENV["GITHUB_ACTIONS"] == "true"
  step "Security: Brakeman code analysis", brakeman
  step "Tests: Rails with complete coverage", "env CI=1 bin/rails test"
  step "Tests: Seeds", "env RAILS_ENV=test bin/rails db:seed:replant"
  step "Tests: System", "bin/rails db:test:prepare test:system"
  step "Assets: Compile", "bin/rails assets:precompile"

  # Optional: set a green GitHub commit status to unblock PR merge.
  # Requires the `gh` CLI and `gh extension install basecamp/gh-signoff`.
  # if success?
  #   step "Signoff: All systems go. Ready for merge and deploy.", "gh signoff"
  # else
  #   failure "Signoff: CI failed. Do not merge or deploy.", "Fix the issues and try again."
  # end
end

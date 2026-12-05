# Run using bin/ci. Mirrors .github/workflows/ci.yml so a green local run
# predicts a green PR.

CI.run do
  step "Setup", "bin/setup"

  step "Style: Ruby", "bin/rubocop"
  step "Tests: RSpec", "bundle exec rspec"

  step "Style: TypeScript", "npm --prefix frontend run lint"
  step "Types: tsc", "npm --prefix frontend run typecheck"
  step "Tests: Vitest", "npm --prefix frontend test"
end

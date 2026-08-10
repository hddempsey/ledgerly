SimpleCov.enable_coverage :branch
SimpleCov.cover "{app,lib}/**/*.rb"

# Targeted and browser-only runs still produce a report, but only the measured
# one-process suite (`CI=1 bin/rails test`) enforces the absolute standard.
# GitHub and Rails' CI runner use other truthy CI values for every subprocess,
# so checking the exact gate keeps the separate system suite from being judged
# as though it were the complete coverage run.
if ENV["CI"] == "1"
  SimpleCov.coverage :line do
    minimum 100
    minimum_per_file 100
  end
  SimpleCov.coverage :branch do
    minimum 100
    minimum_per_file 100
  end
end

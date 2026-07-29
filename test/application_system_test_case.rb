require "test_helper"

# System tests exercise the application through a real browser. Keeping the
# browser headless gives us the same behavior in GitHub Actions without opening
# a visible Chrome window during local test runs.
class ApplicationSystemTestCase < ActionDispatch::SystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [ 1400, 1400 ]
end

require "test_helper"

class ApplicationSecurityTest < ActionDispatch::IntegrationTest
  test "protected pages require authentication" do
    get accounts_path

    assert_redirected_to new_session_path
  end

  test "sign in redirects to first-run setup when no owner exists" do
    get new_session_path

    assert_redirected_to new_setup_path
  end

  test "session activity refresh is harmless without a current session" do
    Current.session = nil
    assert_nothing_raised { ApplicationController.new.send(:refresh_session_activity) }
  end

  test "an expired database session is destroyed and redirected" do
    user = create_owner
    post session_path, params: { email: user.email, password: "correct horse battery" }
    session = user.sessions.last
    session.update!(last_seen_at: 13.hours.ago)

    get root_path

    assert_redirected_to new_session_path
    assert_not Session.exists?(session.id)
  end

  test "state-changing actions reject missing CSRF tokens when protection is enabled" do
    user = create_owner
    post session_path, params: { email: user.email, password: "correct horse battery" }
    previous = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true

    post refresh_accounts_path

    assert_response :unprocessable_entity
  ensure
    ActionController::Base.allow_forgery_protection = previous
  end

  test "responses include restrictive browser security headers" do
    user = create_owner
    post session_path, params: { email: user.email, password: "correct horse battery" }

    get root_path

    assert_equal "SAMEORIGIN", response.headers["X-Frame-Options"]
    assert_equal "nosniff", response.headers["X-Content-Type-Options"]
    assert_equal "strict-origin-when-cross-origin", response.headers["Referrer-Policy"]
    assert_includes response.headers.fetch("Content-Security-Policy"), "default-src 'self'"
    assert_includes response.headers.fetch("Content-Security-Policy"), "https://cdn.plaid.com"
  end

  test "the supported Puma configuration binds to loopback by default" do
    configuration = Rails.root.join("config/puma.rb").read

    assert_includes configuration, 'ENV.fetch("BIND_HOST", "127.0.0.1")'
    assert_not_includes configuration, 'ENV.fetch("BIND_HOST", "0.0.0.0")'
  end
end

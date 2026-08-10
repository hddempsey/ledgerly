require "test_helper"

class SetupAndSessionEdgeCasesTest < ActionDispatch::IntegrationTest
  test "first-run setup page renders before an owner exists" do
    get new_setup_path

    assert_response :success
    assert_select "h1", "Create your owner account"
  end

  test "setup rejects invalid tokens and invalid owner details" do
    post setup_path, params: {
      setup_token: "wrong",
      user: { email: "owner@example.com", password: "correct horse battery", password_confirmation: "correct horse battery" }
    }
    assert_response :unprocessable_entity
    assert_select ".alert.error", text: /setup token is invalid/

    token = SetupToken.generate!
    post setup_path, params: {
      setup_token: token,
      user: { email: "owner@example.com", password: "short", password_confirmation: "short" }
    }
    assert_response :unprocessable_entity
    assert_select ".alert.error", text: /too short/
  ensure
    SetupToken.consume!
  end

  test "setup redirects to sign in once the owner exists" do
    create_owner

    get new_setup_path

    assert_redirected_to new_session_path
  end

  test "sign in normalizes email and the actual rate limiter invokes its safe handler" do
    user = create_owner(email: "owner@example.com")
    post session_path, params: { email: " OWNER@EXAMPLE.COM ", password: "correct horse battery" }
    assert_redirected_to root_path

    controller = SessionsController.new
    request = ActionDispatch::TestRequest.create
    response = ActionDispatch::TestResponse.new
    controller.set_request!(request)
    controller.set_response!(response)
    store = ActiveSupport::Cache::MemoryStore.new
    11.times do
      controller.send(
        :rate_limiting,
        to: 10,
        within: 1.minute,
        by: -> { "127.0.0.1" },
        with: :login_rate_limited,
        store:,
        name: nil,
        scope: "sessions"
      )
    end
    assert_equal 429, response.status
  end

  test "session cookies are HTTP-only strict same-site and secure in production" do
    user = create_owner
    https!

    with_singleton_method(Rails.env, :production?, -> { true }) do
      post session_path, params: { email: user.email, password: "correct horse battery" }
    end

    cookie = response.headers.to_h.find { |key, _value| key.casecmp?("set-cookie") }&.last
    assert cookie, response.headers.to_h.inspect
    assert_includes cookie, "session_id="
    assert_match(/httponly/i, cookie)
    assert_match(/samesite=strict/i, cookie)
    assert_match(/secure/i, cookie)
  end

  test "unknown login identities and sessionless logout helpers fail safely" do
    create_owner
    post session_path, params: { email: "unknown@example.com", password: "wrong" }
    assert_response :unprocessable_entity

    Current.session = nil
    controller = SessionsController.new
    request = ActionDispatch::TestRequest.create
    response = ActionDispatch::TestResponse.new
    controller.set_request!(request)
    controller.set_response!(response)
    controller.send(:destroy)
    assert_equal 303, response.status
  end
end

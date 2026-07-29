require "test_helper"

class AuthenticationFlowTest < ActionDispatch::IntegrationTest
  test "first run creates the only owner, persists login, and logs out" do
    token = SetupToken.generate!
    post setup_path, params: {
      setup_token: token,
      user: {
        email: "owner@example.com",
        password: "correct horse battery",
        password_confirmation: "correct horse battery"
      }
    }

    assert_redirected_to root_path
    follow_redirect!
    assert_response :success
    assert_select "h1", "Transactions"

    delete session_path
    assert_redirected_to new_session_path
    get root_path
    assert_redirected_to new_session_path
  ensure
    SetupToken.consume!
  end

  test "temporarily blocks sign-in after repeated bad passwords" do
    user = create_owner

    User::MAX_FAILED_LOGIN_ATTEMPTS.times do
      post session_path, params: { email: user.email, password: "wrong password" }
      assert_response :unprocessable_entity
    end

    post session_path, params: { email: user.email, password: "correct horse battery" }

    assert_response :too_many_requests
    assert_select "[role=status]", text: /temporarily locked/
    assert_equal 0, user.sessions.count
  end
end

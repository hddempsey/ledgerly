require "test_helper"

class AuthenticationTest < ActiveSupport::TestCase
  test "passwords are hashed and sessions expire after idle timeout" do
    user = create_owner

    assert user.authenticate("correct horse battery")
    assert_not_equal "correct horse battery", user.password_digest

    session = user.sessions.create!(
      last_seen_at: Session::IDLE_TIMEOUT.ago - 1.minute,
      expires_at: 1.day.from_now
    )
    assert session.expired?
  end

  test "a second owner cannot be registered" do
    create_owner
    second = User.new(email: "second@example.com", password: "a sufficiently long password")

    assert_not second.valid?
    assert_includes second.errors.full_messages, "The owner account has already been created"
  end

  test "five failed attempts temporarily lock the owner account" do
    user = create_owner

    User::MAX_FAILED_LOGIN_ATTEMPTS.times { user.record_failed_login! }

    assert user.reload.login_locked?
    assert_equal User::MAX_FAILED_LOGIN_ATTEMPTS, user.failed_login_attempts
    assert_in_delta User::LOGIN_LOCKOUT_DURATION.from_now, user.locked_until, 2.seconds
  end

  test "a successful login clears old failures" do
    user = create_owner
    2.times { user.record_failed_login! }

    user.clear_login_failures!

    assert_equal 0, user.reload.failed_login_attempts
    assert_nil user.locked_until
  end
end

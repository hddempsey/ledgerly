require "application_system_test_case"

class FirstRunSetupTest < ApplicationSystemTestCase
  test "the owner can complete first-run setup" do
    # The setup token proves that someone with local filesystem access is
    # creating the one permitted owner account.
    token = SetupToken.generate!

    visit setup_path

    assert_text "Create your owner account"
    fill_in "One-time setup token", with: token
    fill_in "Email", with: "owner@example.com"
    fill_in "Password (12+ characters)", with: "correct horse battery"
    fill_in "Password confirmation", with: "correct horse battery"
    click_on "Create secure workspace"

    # Reaching the authenticated workspace confirms that setup also starts a
    # database-backed session, not merely that the form submitted successfully.
    assert_text "Transactions"
    assert_text "Your local finance workspace is ready."
  ensure
    # If the browser assertion fails before setup consumes the token, remove the
    # test-only token so later tests always start from a clean state.
    SetupToken.consume!
  end
end

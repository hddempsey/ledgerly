require "application_system_test_case"
require "ostruct"

class SecurityWorkflowsTest < ApplicationSystemTestCase
  class LinkClient
    def link_token_create(_request)
      OpenStruct.new(link_token: "synthetic-link-token")
    end

    def item_public_token_exchange(_request)
      raise Plaid::ApiError.new(
        response_body: JSON.generate(
          error_code: "INVALID_REQUEST",
          error_message: "synthetic-sensitive-link-error",
          error_type: "INVALID_REQUEST"
        )
      )
    end
  end

  test "saved API keys remain outside browser HTML and can be explicitly removed" do
    user = create_owner
    setting = user.create_model_setting!(api_key: "synthetic-browser-key-canary")
    sign_in(user)

    visit model_setting_path

    api_key_field = find("input[name='model_setting[api_key]']")
    assert_equal "Saved — enter a replacement", api_key_field["placeholder"]
    assert_not_includes page.html, "synthetic-browser-key-canary"
    check "Remove the saved API key"
    click_on "Save settings"

    assert_text "Model settings saved locally."
    assert_nil setting.reload.api_key
  end

  test "insight approval queues only after the exact local preview is shown" do
    user = create_owner
    account = create_plaid_account(user:)
    transaction = user.transactions.create!(
      account:,
      plaid_transaction_id: "browser-approved",
      transaction_date: Date.current,
      name: "Reviewed grocery",
      amount: 25
    )
    sign_in(user)

    visit new_insight_run_path
    find("input[name='insight_run[account_ids][]'][value='#{account.id}']").check
    date_fields = all("input[type='date']")
    date_fields.each do |field|
      page.execute_script(<<~JAVASCRIPT, field, transaction.transaction_date.iso8601)
        arguments[0].value = arguments[1]
        arguments[0].dispatchEvent(new Event("change", { bubbles: true }))
      JAVASCRIPT
    end
    click_on "Build local preview"

    assert_text "Exact approved context"
    assert_text "Reviewed grocery"
    find("summary", text: "Fixed safety instruction sent with this preview").click
    assert_text InsightContextBuilder::SYSTEM_PROMPT.lines.first.strip

    user.transactions.create!(
      account:,
      plaid_transaction_id: "browser-unreviewed",
      transaction_date: Date.current,
      name: "Not in approved preview",
      amount: 99
    )
    assert_no_text "Not in approved preview"

    accept_confirm { click_on "Send this context" }
    assert_text "Approved context queued for analysis."
    assert_text "Queued"
  end

  test "Plaid Link JavaScript works under CSP without contacting the real SDK" do
    user = create_owner
    sign_in(user)
    visit accounts_path
    page.execute_script <<~JAVASCRIPT
      window.Plaid = {
        create: (options) => ({ open: () => options.onExit() })
      }
    JAVASCRIPT

    with_singleton_method(PlaidClient, :build, -> { LinkClient.new }) do
      click_on "Connect banking account"
      assert_button "Connect banking account", disabled: false
    end

    nonce = find("meta[name='csp-nonce']", visible: false)["content"]
    assert nonce.present?
  end

  test "Plaid Link exchange failures are safe and restore the connect control" do
    user = create_owner
    sign_in(user)
    visit accounts_path
    page.execute_script <<~JAVASCRIPT
      window.Plaid = {
        create: (options) => ({
          open: () => options.onSuccess("synthetic-public-token", {
            accounts: [{ id: "synthetic-sensitive-account-id", mask: "4321" }],
            institution: { institution_id: "ins-test", name: "Synthetic Bank" }
          })
        })
      }
    JAVASCRIPT

    with_singleton_method(PlaidClient, :build, -> { LinkClient.new }) do
      accept_alert("Plaid could not complete the request.") do
        click_on "Connect banking account"
      end
      assert_button "Connect banking account", disabled: false
      assert_not_includes page.html, "synthetic-sensitive-account-id"
    end
  end

  private

  def sign_in(user)
    visit new_session_path
    fill_in "Email", with: user.email
    fill_in "Password", with: "correct horse battery"
    click_on "Sign in"
    assert_text "Transactions"
  end
end

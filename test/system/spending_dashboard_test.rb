require "application_system_test_case"

class SpendingDashboardBrowserTest < ApplicationSystemTestCase
  test "save a selection and reopen it on a phone" do
    user = create_owner
    %w[Travel Household].each do |name|
      account = create_plaid_account(user:, name:)
      user.transactions.create!(account:, name: "Example #{name}", amount: 10, transaction_date: Date.current, plaid_transaction_id: name)
    end
    visit new_session_path
    fill_in "Email", with: user.email
    fill_in "Password", with: "correct horse battery"
    click_on "Sign in"
    uncheck "Household"
    click_on "Apply selection"
    assert_no_text "Example Household"
    find("summary", text: "Save group").click
    fill_in "Group name", with: "Personal"
    check "Make default"
    click_on "Save selection"
    assert_text "Personal"
    page.current_window.resize_to(390, 844)
    visit root_path
    assert_text "Example Travel"
    assert_no_text "Example Household"
    assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth")
  end

  test "set a category limit and exclude a purchase from the phone layout" do
    user = create_owner
    account = create_plaid_account(user:)
    user.transactions.create!(account:, name: "Synthetic lunch", category: "Dining", amount: 25,
      transaction_date: Date.current, plaid_transaction_id: "synthetic-lunch")
    visit new_session_path
    fill_in "Email", with: user.email
    fill_in "Password", with: "correct horse battery"
    click_on "Sign in"
    find(".category-row summary", text: "Dining").click
    fill_in "Monthly limit", with: "10"
    click_on "Save limit"
    assert_text "over"
    page.current_window.resize_to(390, 844)
    find(".mobile-transactions .correction summary").click
    check "Exclude from spending"
    click_on "Save exception"
    assert_text "Exceptions · 1"
    assert_text "$10.00 left"
    assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth")
  end
end

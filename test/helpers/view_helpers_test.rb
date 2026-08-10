require "test_helper"

class ViewHelpersTest < ActionView::TestCase
  tests TransactionsHelper

  test "formats signed USD and non-USD amounts" do
    outgoing = Struct.new(:iso_currency_code, :unofficial_currency_code, :signed_amount).new("USD", nil, -12.5)
    incoming = Struct.new(:iso_currency_code, :unofficial_currency_code, :signed_amount).new(nil, "EUR", 8)

    assert_equal "−$12.50", signed_currency(outgoing)
    assert_equal "+8.00 EUR", signed_currency(incoming)
  end

  test "keeps only stable transaction query parameters" do
    @controller.params = ActionController::Parameters.new(view: "account", account_id: "2", q: "food", unsafe: "drop")

    assert_equal({ "view" => "account", "account_id" => "2", "q" => "food", "page" => 3 }, transaction_query(page: 3))
  end
end

class InsightRunsHelperTest < ActionView::TestCase
  tests InsightRunsHelper

  test "sanitizes model-controlled HTML and attributes" do
    rendered = safe_model_markdown("# Safe\n\n**Bold**\n\n<script>alert(1)</script><strong onclick='steal()'>Unsafe</strong>[bad](javascript:alert(1))")

    assert_includes rendered, "<h1>Safe</h1>"
    assert_includes rendered, "<strong>Bold</strong>"
    assert_not_includes rendered, "script"
    assert_not_includes rendered, "onclick"
    assert_not_includes rendered, "javascript:"
  end
end

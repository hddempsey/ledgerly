require "test_helper"
require "ostruct"

class PlaidControllersTest < ActionDispatch::IntegrationTest
  class FakeClient
    attr_reader :link_requests, :removed_token

    def initialize(fail_method: nil)
      @fail_method = fail_method
      @link_requests = []
    end

    def link_token_create(request)
      fail_if_requested!(:link_token_create)
      @link_requests << request
      OpenStruct.new(link_token: "short-lived-link-token")
    end

    def item_public_token_exchange(_request)
      fail_if_requested!(:item_public_token_exchange)
      OpenStruct.new(item_id: "new-item", access_token: "new-access-token")
    end

    def institutions_get_by_id(_request)
      fail_if_requested!(:institutions_get_by_id)
      OpenStruct.new(
        institution: OpenStruct.new(name: "Example Bank", url: "https://bank.example", primary_color: "#123456")
      )
    end

    def item_remove(request)
      fail_if_requested!(:item_remove)
      @removed_token = request.access_token
      Object.new
    end

    private

    def fail_if_requested!(method)
      raise Plaid::ApiError.new(
        message: "synthetic SDK error",
        response_body: JSON.generate(error_code: "INVALID_REQUEST", error_message: "Safe Plaid failure", error_type: "INVALID_REQUEST")
      ) if @fail_method == method
    end
  end

  setup do
    @user = create_owner
    @account = create_plaid_account(user: @user)
    post session_path, params: { email: @user.email, password: "correct horse battery" }
  end

  test "creates transaction and investment Link tokens without exposing credentials" do
    client = FakeClient.new
    with_plaid_client(client) do
      post plaid_link_token_path, params: { product: "transactions" }
      assert_response :success
      assert_equal "short-lived-link-token", response.parsed_body.fetch("link_token")

      post plaid_link_token_path, params: { product: "investments" }
      assert_response :success
    end

    assert_equal [ "transactions", "investments" ], client.link_requests.map { |request| request.products.first }
    assert_not_includes response.body, "new-access-token"
  end

  test "Link token errors are reduced to safe JSON" do
    with_singleton_method(PlaidClient, :build, -> { raise KeyError, "missing" }) do
      post plaid_link_token_path
    end
    assert_response :unprocessable_entity
    assert_equal "Plaid credentials are not configured.", response.parsed_body.fetch("error")

    with_plaid_client(FakeClient.new(fail_method: :link_token_create)) do
      post plaid_link_token_path
    end
    assert_response :unprocessable_entity
    assert_equal "Plaid could not complete the request.", response.parsed_body.fetch("error")
    assert_not_includes response.body, "synthetic SDK error"
  end

  test "exchanges a public token and stores institution metadata server-side" do
    client = FakeClient.new
    with_plaid_client(client) do
      assert_enqueued_with(job: PlaidSyncJob) do
        post plaid_exchange_path, params: {
          public_token: "public-token",
          product: "investments",
          metadata: { institution: { institution_id: "ins-1", name: "Untrusted fallback" } }
        }
      end
    end

    assert_response :created
    item = @user.plaid_items.find_by!(plaid_item_id: "new-item")
    assert_equal "new-access-token", item.access_token
    assert_equal [ "investments" ], item.products
    assert_equal "Example Bank", item.institution.name
    assert_not_includes response.body, item.access_token
  end

  test "exchange handles missing tokens and optional institution lookup failure" do
    with_singleton_method(PlaidClient, :build, -> { raise "missing input must be rejected before credentials are loaded" }) do
      post plaid_exchange_path, params: {}
    end
    assert_response :unprocessable_entity
    assert_equal "A Link public token is required.", response.parsed_body.fetch("error")

    client = FakeClient.new(fail_method: :institutions_get_by_id)
    with_plaid_client(client) do
      post plaid_exchange_path, params: {
        public_token: "public-token",
        metadata: { institution: { institution_id: "ins-fallback", name: "Fallback Bank" } }
      }
    end
    assert_response :created
    assert_equal "Fallback Bank", @user.institutions.find_by!(plaid_institution_id: "ins-fallback").name

    failing_exchange = FakeClient.new(fail_method: :item_public_token_exchange)
    with_plaid_client(failing_exchange) do
      post plaid_exchange_path, params: { public_token: "public-token" }
    end
    assert_response :unprocessable_entity
    assert_equal "Plaid could not complete the request.", response.parsed_body.fetch("error")
  end

  test "exchange succeeds without optional institution metadata" do
    with_plaid_client(FakeClient.new) do
      post plaid_exchange_path, params: { public_token: "public-token" }
    end

    assert_response :created
    assert_nil @user.plaid_items.find_by!(plaid_item_id: "new-item").institution
  end

  test "update mode remains owner scoped and queues synchronization" do
    client = FakeClient.new
    with_plaid_client(client) do
      post update_link_token_plaid_item_path(@account.plaid_item)
    end
    assert_response :success
    assert_equal "short-lived-link-token", response.parsed_body.fetch("link_token")

    @account.plaid_item.update!(status: :needs_attention, last_error_code: "ITEM_LOGIN_REQUIRED", last_error_message: "Reconnect")
    assert_enqueued_with(job: PlaidSyncJob, args: [ @account.plaid_item.id ]) do
      post complete_update_plaid_item_path(@account.plaid_item)
    end
    assert_response :success
    assert @account.plaid_item.reload.connected?
    assert_nil @account.plaid_item.last_error_code
  end

  test "update and removal failures never expose raw SDK details" do
    with_plaid_client(FakeClient.new(fail_method: :link_token_create)) do
      post update_link_token_plaid_item_path(@account.plaid_item)
    end
    assert_response :unprocessable_entity
    assert_equal "Plaid could not complete the request.", response.parsed_body.fetch("error")

    item = @account.plaid_item
    with_plaid_client(FakeClient.new(fail_method: :item_remove)) do
      delete plaid_item_path(item)
    end
    assert_redirected_to accounts_path
    assert PlaidItem.exists?(item.id)
    assert_not_includes flash[:alert], "synthetic SDK error"
  end

  test "successful removal redirects with a bounded local summary" do
    item = @account.plaid_item
    with_plaid_client(FakeClient.new) do
      delete plaid_item_path(item)
    end

    assert_redirected_to accounts_path
    assert_not PlaidItem.exists?(item.id)
    assert_match(/was disconnected/, flash[:notice])
  end

  test "verified webhooks enqueue known items and safely handle malformed or unknown payloads" do
    valid_verifier = Object.new
    valid_verifier.define_singleton_method(:valid?) { true }
    verifier_factory = ->(*_args, **_kwargs) { valid_verifier }

    with_singleton_method(PlaidWebhookVerifier, :new, verifier_factory) do
      assert_enqueued_with(job: PlaidSyncJob, args: [ @account.plaid_item.id ]) do
        post plaid_webhook_path,
          params: JSON.generate(item_id: @account.plaid_item.plaid_item_id),
          headers: { "Content-Type" => "application/json", "Plaid-Verification" => "signed" }
      end
      assert_response :accepted

      assert_no_enqueued_jobs do
        post plaid_webhook_path,
          params: JSON.generate(item_id: "unknown"),
          headers: { "Content-Type" => "application/json", "Plaid-Verification" => "signed" }
      end
      assert_response :accepted

      post plaid_webhook_path,
        params: "not-json",
        headers: { "Content-Type" => "application/json", "Plaid-Verification" => "signed" }
      assert_response :bad_request
    end
  end

  test "webhooks with a present but invalid signature are rejected" do
    invalid_verifier = Object.new
    invalid_verifier.define_singleton_method(:valid?) { false }
    with_singleton_method(PlaidWebhookVerifier, :new, ->(*_args, **_kwargs) { invalid_verifier }) do
      post plaid_webhook_path,
        params: JSON.generate(item_id: @account.plaid_item.plaid_item_id),
        headers: { "Content-Type" => "application/json", "Plaid-Verification" => "invalid" }
    end

    assert_response :unauthorized
    assert_enqueued_jobs 0
  end

  private

  def with_plaid_client(client, &block)
    with_singleton_method(PlaidClient, :build, -> { client }, &block)
  end
end

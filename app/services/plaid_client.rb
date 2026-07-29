# Builds the official Plaid API client in one place. Keeping credentials here
# prevents controllers and jobs from passing secrets around.
class PlaidClient
  ENVIRONMENTS = {
    "sandbox" => Plaid::Configuration::Environment["sandbox"],
    "production" => Plaid::Configuration::Environment["production"]
  }.freeze

  def self.environment
    ENV.fetch("PLAID_ENV", "sandbox").tap { |name| ENVIRONMENTS.fetch(name) }
  end

  def self.build
    configuration = Plaid::Configuration.new
    configuration.server_index = ENVIRONMENTS.fetch(environment)
    configuration.api_key["PLAID-CLIENT-ID"] = required_credential("PLAID_CLIENT_ID")
    configuration.api_key["PLAID-SECRET"] = environment_secret
    Plaid::PlaidApi.new(Plaid::ApiClient.new(configuration))
  end

  def self.environment_secret
    variable = environment == "production" ? "PLAID_PRODUCTION_SECRET" : "PLAID_SANDBOX_SECRET"
    ENV[variable].presence || ENV["PLAID_SECRET"].presence ||
      raise(KeyError, "#{variable} is not configured")
  end

  def self.required_credential(variable)
    ENV[variable].presence || raise(KeyError, "#{variable} is not configured")
  end

  private_class_method :required_credential
end

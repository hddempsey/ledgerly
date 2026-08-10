# Be sure to restart your server when you modify this file.

# Define an application-wide content security policy.
# See the Securing Rails Applications Guide for more information:
# https://guides.rubyonrails.org/security.html#content-security-policy-header

Rails.application.configure do
  config.content_security_policy do |policy|
    policy.default_src :self
    policy.base_uri :none
    policy.font_src :self, :data
    policy.img_src :self, :data
    policy.object_src :none
    policy.frame_ancestors :self
    policy.frame_src "https://cdn.plaid.com"
    policy.script_src :self, "https://cdn.plaid.com"
    policy.style_src :self
    policy.style_src_attr :unsafe_inline
    policy.connect_src :self, "https://sandbox.plaid.com", "https://production.plaid.com"
  end

  # Each response gets its own nonce. Rails applies it to importmap-generated
  # scripts; the Plaid Stimulus controller copies the same nonce onto its
  # dynamically created SDK script.
  config.content_security_policy_nonce_generator = ->(_request) { SecureRandom.base64(16) }
  config.content_security_policy_nonce_directives = %w[script-src style-src]
  config.content_security_policy_nonce_auto = true
end

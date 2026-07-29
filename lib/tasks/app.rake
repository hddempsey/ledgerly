namespace :app do
  desc "Generate or replace the one-time first-run setup token"
  task first_run_token: :environment do
    abort "Owner registration is already complete." if User.exists?
    puts SetupToken.generate!
  end

  desc "Reset the sole owner's password: EMAIL=owner@example.com PASSWORD='12+ characters'"
  task reset_password: :environment do
    user = User.find_by!(email: ENV.fetch("EMAIL").strip.downcase)
    user.update!(password: ENV.fetch("PASSWORD"), password_confirmation: ENV.fetch("PASSWORD"))
    user.clear_login_failures!
    user.sessions.delete_all
    puts "Password reset. Existing sessions were revoked and any login lockout was cleared."
  end
end

class SessionsController < ApplicationController
  skip_before_action :require_authentication, :refresh_session_activity, only: %i[new create]
  before_action :redirect_if_unconfigured, only: %i[new create]
  rate_limit to: 10, within: 1.minute, only: :create, with: :login_rate_limited

  def new
  end

  def create
    email = params[:email].to_s.strip.downcase
    owner = User.find_by(email:)

    if owner&.login_locked?
      flash.now[:alert] = "Sign-in is temporarily locked after repeated failures. Try again in 15 minutes."
      render :new, status: :too_many_requests
    elsif (authenticated_owner = User.authenticate_by(email:, password: params[:password]))
      authenticated_owner.clear_login_failures!
      start_new_session_for(authenticated_owner)
      redirect_to root_path
    else
      owner&.record_failed_login!
      flash.now[:alert] = "Email or password is incorrect."
      render :new, status: :unprocessable_entity
    end
  end

  def destroy
    Current.session&.destroy
    cookies.delete(:session_id)
    redirect_to new_session_path, status: :see_other
  end

  private

  def login_rate_limited
    flash.now[:alert] = "Too many sign-in requests. Wait one minute and try again."
    render :new, status: :too_many_requests
  end
end

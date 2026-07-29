class SetupsController < ApplicationController
  skip_before_action :require_authentication, :refresh_session_activity
  before_action :reject_if_configured

  def new
    @user = User.new
  end

  def create
    @user = User.new(user_params.merge(setup_completed_at: Time.current))
    unless SetupToken.valid?(params[:setup_token])
      @user.errors.add(:base, "The setup token is invalid")
      return render :new, status: :unprocessable_entity
    end

    if @user.save
      SetupToken.consume!
      start_new_session_for(@user)
      redirect_to root_path, notice: "Your local finance workspace is ready."
    else
      render :new, status: :unprocessable_entity
    end
  end

  private

  def reject_if_configured
    redirect_to(new_session_path) if User.exists?
  end

  def user_params
    params.require(:user).permit(:email, :password, :password_confirmation)
  end
end

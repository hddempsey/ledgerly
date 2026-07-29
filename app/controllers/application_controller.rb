class ApplicationController < ActionController::Base
  allow_browser versions: :modern
  stale_when_importmap_changes

  # `before_action` is a Rails controller callback: these methods run before
  # every action unless a child controller explicitly skips them.
  before_action :require_authentication
  before_action :refresh_session_activity
  helper_method :current_user

  private

  def current_user
    Current.user
  end

  def require_authentication
    resume_session || redirect_to(new_session_path)
  end

  def resume_session
    # Rails encrypted cookies protect the database session ID from reading or
    # tampering. The actual session and expiration remain server-side.
    Current.session = Session.find_by(id: cookies.encrypted[:session_id])
    return false unless Current.session

    if Current.session.expired?
      Current.session.destroy
      cookies.delete(:session_id)
      Current.session = nil
      return false
    end
    true
  end

  def start_new_session_for(user)
    user.sessions.create!(
      ip_address: request.remote_ip,
      user_agent: request.user_agent.to_s.first(500),
      last_seen_at: Time.current,
      expires_at: Session::LIFETIME.from_now
    ).tap do |record|
      Current.session = record
      cookies.encrypted[:session_id] = {
        value: record.id,
        httponly: true,
        same_site: :strict,
        secure: Rails.env.production?,
        expires: record.expires_at
      }
    end
  end

  def refresh_session_activity
    Current.session&.touch_activity!
  end

  def redirect_if_unconfigured
    redirect_to(new_setup_path) unless User.exists?
  end
end

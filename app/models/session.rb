class Session < ApplicationRecord
  LIFETIME = 30.days
  IDLE_TIMEOUT = 12.hours

  belongs_to :user
  validates :last_seen_at, :expires_at, presence: true

  scope :active, -> { where("expires_at > ? AND last_seen_at > ?", Time.current, IDLE_TIMEOUT.ago) }

  def expired?
    expires_at <= Time.current || last_seen_at <= IDLE_TIMEOUT.ago
  end

  def touch_activity!
    update_columns(last_seen_at: Time.current) if last_seen_at < 5.minutes.ago
  end
end

class User < ApplicationRecord
  MAX_FAILED_LOGIN_ATTEMPTS = 5
  LOGIN_LOCKOUT_DURATION = 15.minutes

  serialize :spending_preferences, coder: JSON, type: Hash
  encrypts :spending_preferences

  # `has_secure_password` adds password hashing and `authenticate`; Rails stores
  # only a bcrypt digest in password_digest, never the original password.
  has_secure_password

  # Associations describe database relationships and add methods such as
  # `user.accounts` and `user.transactions`.
  has_many :sessions, dependent: :destroy
  has_many :plaid_items, dependent: :destroy
  has_many :institutions, dependent: :destroy
  has_many :account_groups, dependent: :destroy
  has_many :accounts, dependent: :destroy
  has_many :transactions, dependent: :destroy
  has_many :securities, dependent: :destroy
  has_many :holdings, dependent: :destroy
  has_many :balance_snapshots, dependent: :destroy
  has_many :growth_assumptions, dependent: :destroy
  has_one :model_setting, dependent: :destroy
  has_many :insight_runs, dependent: :destroy

  # A lambda (`->`) is a small anonymous function. Rails runs this one before
  # validation so case and accidental spaces cannot create duplicate owners.
  normalizes :email, with: ->(email) { email.strip.downcase }
  validates :email, presence: true, uniqueness: { case_sensitive: false }
  validates :password, length: { minimum: 12 }, allow_nil: true
  validate :only_one_owner, on: :create

  def login_locked?
    locked_until.present? && locked_until.future?
  end

  # `with_lock` asks SQLite to serialize this read/update sequence. That keeps
  # simultaneous failed requests from overwriting each other's attempt count.
  def record_failed_login!
    with_lock do
      if locked_until.present? && !locked_until.future?
        self.failed_login_attempts = 0
        self.locked_until = nil
      end
      self.failed_login_attempts += 1
      self.locked_until = LOGIN_LOCKOUT_DURATION.from_now if failed_login_attempts >= MAX_FAILED_LOGIN_ATTEMPTS
      save!(validate: false)
    end
  end

  def clear_login_failures!
    return if failed_login_attempts.zero? && locked_until.blank?

    update!(failed_login_attempts: 0, locked_until: nil)
  end

  private

  def only_one_owner
    errors.add(:base, "The owner account has already been created") if User.exists?
  end
end

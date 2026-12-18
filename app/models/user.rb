class User < ApplicationRecord
  include Initialing

  has_secure_password
  # Stateless, signed, self-expiring tokens - no separate reset_token
  # column to store/clean up. Salted with a slice of the current
  # password_digest so a token is automatically invalidated the moment the
  # password actually changes (including by using the token itself), on
  # top of the 15-minute expiry.
  generates_token_for :password_reset, expires_in: 15.minutes do
    password_digest&.last(10)
  end

  has_many :sessions, dependent: :destroy
  # Phones/tablets the native app registered for push (Ruby Native's
  # POST /native/push/devices - see config/initializers/ruby_native.rb).
  has_many :push_devices, class_name: "ApplicationPushDevice", as: :owner, dependent: :destroy
  # One Liaison profile per account a user belongs to (Liaison already
  # belongs_to both :account and :user) - Current.liaison resolves the
  # one for whichever account is currently active.
  has_many :liaisons, dependent: :destroy

  has_many :account_memberships, dependent: :destroy
  has_many :accounts, through: :account_memberships

  has_many :assignments_made, class_name: "Assignment", foreign_key: :assigned_by_id,
                               inverse_of: :assigned_by, dependent: :nullify
  has_many :notes, foreign_key: :author_id, inverse_of: :author, dependent: :nullify
  has_many :activities, foreign_key: :actor_id, inverse_of: :actor, dependent: :nullify

  normalizes :email_address, with: ->(email) { email.strip.downcase }

  validates :email_address, presence: true, uniqueness: true
  validates :name, presence: true

  # "Caleb B." style short form used in the nav header. A deleted member's
  # anonymised name isn't a person's name, so it isn't abbreviated
  # ("Former member", not "Former m.").
  def short_name
    return name if name == UserDeletion::FORMER_MEMBER_NAME

    first, *rest = name.split
    [first, rest.last&.first&.+(".")].compact.join(" ")
  end
end

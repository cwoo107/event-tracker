class LiaisonsController < ApplicationController
  before_action :set_liaison, only: %i[show edit update destroy]
  before_action :require_admin!, only: %i[new create destroy]
  before_action :authorize_edit!, only: %i[edit update]
  before_action :load_sidebar_liaisons, only: %i[index show new edit]

  def index
  end

  def show
  end

  def new
    @liaison = Current.account.liaisons.new
    @liaison.build_user
  end

  # No password field in the form - a random one is set here so the
  # record can save, and the new liaison gets a real one via the same
  # password-reset email flow anyone else uses, rather than an admin
  # needing to invent and communicate a temporary one.
  def create
    @liaison = Current.account.liaisons.new(liaison_params)
    @liaison.build_user unless @liaison.user
    @liaison.user.password = SecureRandom.hex(20)

    if @liaison.save
      PasswordsMailer.reset(@liaison.user, account: Current.account).deliver_later
      redirect_to liaison_path(@liaison), notice: "Liaison created - a password setup email has been sent."
    else
      load_sidebar_liaisons
      render :new, status: :unprocessable_entity
    end
  end

  def edit
  end

  def update
    permitted = Current.admin? ? liaison_params : self_service_liaison_params

    # In the app the edit form is a modal over the profile: close it and
    # reload that profile rather than pushing a second copy of it.
    if @liaison.update(permitted)
      refresh_or_redirect_to liaison_path(@liaison), notice: "Profile updated."
    else
      load_sidebar_liaisons
      render :edit, status: :unprocessable_entity
    end
  end

  # Takes the person out of this organization (LiaisonRemoval) - "this
  # person is gone," as opposed to Activatable's active: false for "not
  # taking assignments right now." Their access to any other organization
  # is theirs to keep.
  def destroy
    unless @liaison.destroyable?
      redirect_to liaison_path(@liaison),
                  alert: "#{@liaison.name} has assignment history and can't be deleted - deactivate them instead."
      return
    end

    # In the app this pops the deleted profile back to the roster (which
    # reloads fresh - Turbo drops its snapshots after a form submission)
    # instead of pushing a second roster on top of it.
    LiaisonRemoval.new(@liaison).perform!
    recede_or_redirect_to liaisons_path, notice: "Liaison removed.", status: :see_other
  end

  private

  def set_liaison
    @liaison = Current.account.liaisons.find(params[:id])
  end

  def require_admin!
    return if Current.admin?

    redirect_to liaisons_path, alert: "Only admins can do that."
  end

  # A deleted member's kept profile is history: editing it could only
  # hand the anonymised login a real address again.
  def authorize_edit!
    if @liaison.former_member?
      redirect_to liaison_path(@liaison), alert: "This profile belongs to a former member and can't be edited."
      return
    end

    return if Current.admin?
    return if @liaison.user_id == Current.user.id

    redirect_to liaisons_path, alert: "You can only edit your own profile."
  end

  # Active is admin-only, even on the self-service form - whether a
  # liaison is currently taking assignments is an operational decision,
  # not something to self-service alongside your own contact info.
  def liaison_params
    params.require(:liaison).permit(:region, :home_city, :color, :active, :skills_text,
                                     user_attributes: %i[name email_address])
  end

  def self_service_liaison_params
    params.require(:liaison).permit(:region, :home_city, :color, :skills_text,
                                     user_attributes: %i[name email_address])
  end

  def load_sidebar_liaisons
    @liaisons = Current.account.liaisons.active.includes(:user).order(:region)
    @risk_assessment = RiskAssessment.new(account: Current.account, pool: @liaisons)
  end
end

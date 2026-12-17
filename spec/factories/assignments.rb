FactoryBot.define do
  factory :assignment do
    event
    # Liaison-backed by default; liaison= also sets the host user.
    liaison { association :liaison, account: event.account }
    assigned_by { association :user, :admin, account: event.account }
    assignment_method { :manual }
    score { 87.5 }
    score_breakdown { { "drive_time" => 20, "weekly_pacing" => 30 } }
    # At most one active primary per event (partial unique index), so a
    # second active assignment on the same event defaults to secondary.
    role { active != false && event.assignments.where(active: true, role: :primary).exists? ? :secondary : :primary }

    # A coordinator/admin hosting directly, with no Liaison profile.
    trait :non_liaison_host do
      liaison { nil }
      user { association :user, :coordinator, account: event.account }
    end

    trait :primary do
      role { :primary }
    end

    trait :secondary do
      role { :secondary }
    end
  end
end

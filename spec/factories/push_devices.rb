FactoryBot.define do
  factory :push_device, class: "ApplicationPushDevice" do
    owner { association :user }
    platform { "apple" }
    sequence(:token) { |n| format("%064x", n) }
    name { "iPhone" }

    trait :android do
      platform { "google" }
      name { "Pixel" }
    end
  end
end

require "rails_helper"

# config/ruby_native.yml as the app fetches it on every launch.
RSpec.describe "Native app config", type: :request do
  subject(:config) do
    get "/native/config.json"
    response.parsed_body
  end

  it "runs Advanced Mode, locked to the light theme the web app is designed for" do
    expect(config.dig("app", "mode")).to eq("advanced")
    expect(config.dig("appearance", "theme")).to eq("light")
    expect(config.dig("appearance", "tint_color")).to eq("#1f4d2b")
  end

  it "opens on Today and has the five tabs, titled from the locale file" do
    tabs = config["tabs"]

    expect(config.dig("app", "entry_path")).to eq("/today")
    expect(tabs.map { |tab| tab["path"] }).to eq(%w[/today /map /calendar /requests /more])
    expect(tabs.map { |tab| tab.dig("titles", "en") }).to eq(%w[Today Events Calendar Requests More])
  end

  it "gives every tab an icon on both platforms" do
    config["tabs"].each do |tab|
      expect(tab["icon"].presence || tab["icons"]).to be_present
    end
  end

  it "badges only the Requests tab" do
    expect(config["tabs"].select { |tab| tab["badge"] }.map { |tab| tab["key"] }).to eq(%w[requests])
  end

  it "routes the sections that live under More to the More tab" do
    more = config["tabs"].find { |tab| tab["key"] == "more" }

    expect(more["auto_route"]).to include("/liaisons", "/dashboard", "/settings", "/account_users")
  end

  it "carries the error screen copy" do
    expect(config.dig("errors", "offline", "title", "en")).to eq("You're offline")
    expect(config.dig("errors", "generic", "icons", "android")).to eq("error_outline")
  end
end

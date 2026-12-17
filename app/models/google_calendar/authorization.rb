require "signet/oauth_2/client"

# Google OAuth 2 (authorization-code flow, offline access) for the app's
# Google Cloud OAuth client - GOOGLE_CLIENT_ID / GOOGLE_CLIENT_SECRET via
# AppCredentials. Knows nothing about accounts; GoogleCalendarConnection
# stores what this hands back.
#
# connection: is a Faraday connection for the token endpoint, injectable
# so specs can stub HTTP without a live Google.
module GoogleCalendar
  class Authorization
    SCOPE = "https://www.googleapis.com/auth/calendar".freeze
    AUTHORIZATION_URI = "https://accounts.google.com/o/oauth2/auth".freeze
    TOKEN_URI = "https://oauth2.googleapis.com/token".freeze
    REVOKE_URI = "https://oauth2.googleapis.com/revoke".freeze

    Tokens = Data.define(:access_token, :refresh_token, :expires_at)

    def initialize(redirect_uri: nil, connection: Faraday.new(request: { timeout: 15 }))
      @redirect_uri = redirect_uri
      @connection = connection
    end

    # prompt=consent makes Google return a refresh token every time, not
    # just on the very first consent - a reconnect needs a fresh one too.
    def authorization_url(state:)
      oauth_client.authorization_uri(
        state: state, access_type: "offline", prompt: "consent",
        additional_parameters: { include_granted_scopes: "true" }
      ).to_s
    end

    def exchange_code(code)
      client = oauth_client
      client.code = code
      fetch(client)
    end

    # The returned refresh_token is the one passed in unless Google rotated it.
    def refresh(refresh_token)
      client = oauth_client
      client.refresh_token = refresh_token
      fetch(client, fallback_refresh_token: refresh_token)
    end

    # Best effort - a failed revoke shouldn't block disconnecting locally.
    def revoke(token)
      @connection.post(REVOKE_URI, { token: token })
      true
    rescue Faraday::Error
      false
    end

    private

    # The non-bang fetch on purpose: googleauth patches
    # fetch_access_token! to retry with sleeps and then report any failure,
    # outages included, as an AuthorizationError - which would read here as
    # "access revoked" and force a reconnect over a Google blip.
    def fetch(client, fallback_refresh_token: nil)
      response = client.fetch_access_token(connection: @connection)
      Tokens.new(
        access_token: response["access_token"],
        refresh_token: response["refresh_token"].presence || fallback_refresh_token,
        expires_at: Time.current + response["expires_in"].to_i.seconds
      )
    rescue Signet::AuthorizationError => e
      raise AuthorizationRevoked, e.message
    rescue Signet::RemoteServerError, Signet::UnexpectedStatusError, Faraday::Error => e
      raise TransientError, e.message
    end

    def oauth_client
      Signet::OAuth2::Client.new(
        client_id: AppCredentials.google_client_id,
        client_secret: AppCredentials.google_client_secret,
        authorization_uri: AUTHORIZATION_URI,
        token_credential_uri: TOKEN_URI,
        redirect_uri: @redirect_uri,
        scope: SCOPE
      )
    end
  end
end

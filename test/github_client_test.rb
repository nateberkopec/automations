require_relative "test_helper"

class GitHubClientTest < Minitest::Test
  Response = Data.define(:code, :body)

  class Transport
    def initialize(response)
      @response = response
    end

    def start(*)
      response = @response
      http = Object.new
      http.define_singleton_method(:request) { |*| response }
      yield http
    end
  end

  def test_raises_with_github_error_message
    transport = Transport.new(Response.new("403", '{"message":"rate limit exceeded"}'))
    client = Automations::GitHubClient.new(token: "test", transport: transport)

    error = assert_raises(RuntimeError) { client.put("/user/starred/owner/repo") }

    assert_equal "GitHub API 403: rate limit exceeded", error.message
  end

  def test_raises_for_graphql_errors_in_successful_response
    body = '{"data":null,"errors":[{"message":"Something failed"}]}'
    client = Automations::GitHubClient.new(token: "test", transport: Transport.new(Response.new("200", body)))

    error = assert_raises(RuntimeError) { client.graphql("query { viewer { login } }") }

    assert_equal "GitHub GraphQL error: Something failed", error.message
  end
end

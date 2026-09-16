require_relative "test_helper"

class GitHubClientTest < Minitest::Test
  Response = Data.define(:code, :body)

  class Transport
    attr_reader :request

    def initialize(response)
      @response = response
    end

    def start(*)
      response = @response
      http = Object.new
      transport = self
      http.define_singleton_method(:request) do |request|
        transport.instance_variable_set(:@request, request)
        response
      end
      yield http
    end
  end

  def test_raises_with_github_error_message
    transport = Transport.new(Response.new("403", '{"message":"rate limit exceeded"}'))
    client = Automations::GitHubClient.new(token: "test", transport: transport)

    error = assert_raises(Automations::GitHubClient::Error) { client.put("/user/starred/owner/repo") }

    assert_equal 403, error.status
    assert_equal "GitHub API 403: rate limit exceeded", error.message
  end

  def test_raises_for_graphql_errors_in_successful_response
    body = '{"data":null,"errors":[{"message":"Something failed"}]}'
    client = Automations::GitHubClient.new(token: "test", transport: Transport.new(Response.new("200", body)))

    error = assert_raises(RuntimeError) { client.graphql("query { viewer { login } }") }

    assert_equal "GitHub GraphQL error: Something failed", error.message
  end

  def test_authored_commit_checks_authenticated_login_on_default_branch
    transport = Transport.new(Response.new("200", '[{"sha":"abc"}]'))
    client = Automations::GitHubClient.new(token: "test", transport: transport)

    assert client.authored_commit?("owner/repo", "person@example.com")
    assert_equal "/repos/owner/repo/commits?author=person%40example.com&per_page=1", transport.request.path
  end

  def test_empty_repository_has_no_authored_commit
    response = Response.new("409", '{"message":"Git Repository is empty."}')
    client = Automations::GitHubClient.new(token: "test", transport: Transport.new(response))

    refute client.authored_commit?("owner/empty", "person")
  end

  def test_authored_commit_does_not_hide_other_conflicts
    response = Response.new("409", '{"message":"Repository is unavailable"}')
    client = Automations::GitHubClient.new(token: "test", transport: Transport.new(response))

    assert_raises(Automations::GitHubClient::Error) do
      client.authored_commit?("owner/repo", "person")
    end
  end
end

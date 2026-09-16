require_relative "test_helper"

class RepositoryDiscoveryTest < Minitest::Test
  class Client
    attr_reader :commit_checks, :ranges

    def initialize(repositories_by_year:, private_pages: [[]], authored: {}, starred: {})
      @repositories_by_year = repositories_by_year
      @private_pages = private_pages
      @authored = authored
      @starred = starred
      @commit_checks = []
      @ranges = []
    end

    def graphql(query, variables = {})
      return {"viewer" => {"createdAt" => "2023-06-15T12:00:00Z", "login" => "person"}} if variables.empty?

      @ranges << variables
      repositories = @repositories_by_year.fetch(Time.iso8601(variables.fetch(:from)).year)
      {"viewer" => {"contributionsCollection" => {"commitContributionsByRepository" => repositories}}}
    end

    def private_repositories(page:)
      @private_pages.fetch(page - 1, [])
    end

    def authored_commit?(name, login)
      @commit_checks << [name, login]
      value = @authored.fetch(name, false)
      raise value if value.is_a?(Exception)

      value
    end

    def starred?(name)
      @starred.fetch(name, false)
    end
  end

  def test_paginates_public_history_and_private_inventory_and_deduplicates_repositories
    first_page = Array.new(100) { |number| private_repository("private/repo#{number}") }
    client = Client.new(
      repositories_by_year: {
        2023 => [contribution("owner/zeta", false)],
        2024 => [contribution("owner/alpha", true), contribution("owner/zeta", true)],
        2025 => []
      },
      private_pages: [first_page, [private_repository("private/match")]],
      authored: {"private/match" => true}
    )

    result = Automations::RepositoryDiscovery.new(client: client, now: Time.utc(2025, 2, 1)).call

    assert_equal ["owner/alpha", "owner/zeta", "private/match"], result.repositories.map { |repo| repo.fetch("nameWithOwner") }
    assert_equal 101, result.private_repositories_checked
    assert_equal 3, client.ranges.length
    assert_equal "2023-06-15T00:00:00Z", client.ranges.first.fetch(:from)
    assert_equal "2023-12-31T23:59:59Z", client.ranges.first.fetch(:to)
  end

  def test_includes_only_private_repositories_with_an_authenticated_user_commit
    client = Client.new(
      repositories_by_year: {2023 => []},
      private_pages: [[private_repository("client/match"), private_repository("client/no-match")]],
      authored: {"client/match" => true},
      starred: {"client/match" => true}
    )

    result = Automations::RepositoryDiscovery.new(client: client, now: Time.utc(2023, 12, 1)).call

    assert_equal [{"nameWithOwner" => "client/match", "isPrivate" => true, "viewerHasStarred" => true}], result.repositories
    assert_equal [["client/match", "person"], ["client/no-match", "person"]], client.commit_checks
  end

  def test_empty_private_repository_is_excluded
    client = Client.new(
      repositories_by_year: {2023 => []},
      private_pages: [[private_repository("client/empty")]]
    )

    result = Automations::RepositoryDiscovery.new(client: client, now: Time.utc(2023, 12, 1)).call

    assert_empty result.repositories
  end

  def test_private_repository_check_errors_are_not_silently_excluded
    error = RuntimeError.new("GitHub API 403: forbidden")
    client = Client.new(
      repositories_by_year: {2023 => []},
      private_pages: [[private_repository("client/forbidden")]],
      authored: {"client/forbidden" => error}
    )

    raised = assert_raises(RuntimeError) do
      Automations::RepositoryDiscovery.new(client: client, now: Time.utc(2023, 12, 1)).call
    end

    assert_same error, raised
  end

  def test_refuses_potentially_truncated_public_year
    client = Client.new(
      repositories_by_year: {2023 => Array.new(100) { |number| contribution("owner/repo#{number}", false) }}
    )

    error = assert_raises(RuntimeError) do
      Automations::RepositoryDiscovery.new(client: client, now: Time.utc(2023, 12, 1)).call
    end

    assert_match(/refusing partial results/, error.message)
  end

  private

  def contribution(name, starred)
    {"repository" => {"nameWithOwner" => name, "isPrivate" => false, "viewerHasStarred" => starred},
     "contributions" => {"totalCount" => 1}}
  end

  def private_repository(name)
    {"full_name" => name}
  end
end

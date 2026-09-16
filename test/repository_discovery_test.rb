require_relative "test_helper"

class RepositoryDiscoveryTest < Minitest::Test
  class Client
    attr_reader :ranges

    def initialize(repositories_by_year)
      @repositories_by_year = repositories_by_year
      @ranges = []
    end

    def graphql(query, variables = {})
      return {"viewer" => {"createdAt" => "2023-06-15T12:00:00Z"}} if variables.empty?

      @ranges << variables
      repositories = @repositories_by_year.fetch(Time.iso8601(variables.fetch(:from)).year)
      {"viewer" => {"contributionsCollection" => {"commitContributionsByRepository" => repositories}}}
    end
  end

  def test_paginates_history_into_year_long_queries_and_deduplicates_repositories
    client = Client.new(
      2023 => [repository("owner/zeta", false)],
      2024 => [repository("owner/alpha", true), repository("owner/zeta", true)],
      2025 => []
    )

    repositories = Automations::RepositoryDiscovery.new(
      client: client, now: Time.utc(2025, 2, 1)
    ).call

    assert_equal ["owner/alpha", "owner/zeta"], repositories.map { |repo| repo.fetch("nameWithOwner") }
    assert_equal 3, client.ranges.length
    assert_equal "2023-06-15T00:00:00Z", client.ranges.first.fetch(:from)
    assert_equal "2023-12-31T23:59:59Z", client.ranges.first.fetch(:to)
  end

  def test_refuses_potentially_truncated_year
    client = Client.new(2023 => Array.new(100) { |number| repository("owner/repo#{number}", false) })

    error = assert_raises(RuntimeError) do
      Automations::RepositoryDiscovery.new(client: client, now: Time.utc(2023, 12, 1)).call
    end

    assert_match(/refusing partial results/, error.message)
  end

  private

  def repository(name, starred)
    {"repository" => {"nameWithOwner" => name, "viewerHasStarred" => starred},
     "contributions" => {"totalCount" => 1}}
  end
end

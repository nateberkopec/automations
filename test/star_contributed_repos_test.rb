require_relative "test_helper"

class StarContributedReposTest < Minitest::Test
  Discovery = Data.define(:result) do
    def call = result
  end

  class Client
    attr_reader :puts

    def initialize
      @puts = []
    end

    def put(path)
      @puts << path
    end
  end

  def test_dry_run_is_the_default_and_does_not_change_stars
    client = Client.new
    task = Automations::StarContributedRepos.new(client: client, discovery: discovery)

    result = task.call

    assert_empty client.puts
    assert_equal ["owner/new"], result.newly_starred
    assert_equal 1, result.public_discovered
    assert_equal 1, result.private_discovered
    assert_equal 12, result.private_repositories_checked
  end

  def test_apply_stars_only_verified_unstarred_repositories
    client = Client.new
    task = Automations::StarContributedRepos.new(client: client, discovery: discovery, dry_run: false)

    task.call

    assert_equal ["/user/starred/owner/new"], client.puts
  end

  private

  def discovery
    repositories = [
      {"nameWithOwner" => "owner/already", "isPrivate" => false, "viewerHasStarred" => true},
      {"nameWithOwner" => "owner/new", "isPrivate" => true, "viewerHasStarred" => false}
    ]
    result = Automations::RepositoryDiscovery::Result.new(repositories, 12)
    Discovery.new(result)
  end
end

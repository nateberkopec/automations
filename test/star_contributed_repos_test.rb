require_relative "test_helper"

class StarContributedReposTest < Minitest::Test
  Discovery = Data.define(:repositories) do
    def call = repositories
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
  end

  def test_apply_stars_only_unstarred_repositories
    client = Client.new
    task = Automations::StarContributedRepos.new(client: client, discovery: discovery, dry_run: false)

    task.call

    assert_equal ["/user/starred/owner/new"], client.puts
  end

  private

  def discovery
    Discovery.new([
      {"nameWithOwner" => "owner/already", "viewerHasStarred" => true},
      {"nameWithOwner" => "owner/new", "viewerHasStarred" => false}
    ])
  end
end

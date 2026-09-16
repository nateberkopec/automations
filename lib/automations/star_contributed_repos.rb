module Automations
  class StarContributedRepos
    Result = Data.define(:discovered, :already_starred, :newly_starred)

    def initialize(client:, discovery: RepositoryDiscovery.new(client: client), dry_run: true)
      @client = client
      @discovery = discovery
      @dry_run = dry_run
    end

    def call
      repositories = @discovery.call
      already_starred, unstarred = repositories.partition { |repository| repository.fetch("viewerHasStarred") }
      unstarred.each { |repository| star(repository.fetch("nameWithOwner")) } unless @dry_run
      Result.new(
        discovered: repositories.length,
        already_starred: already_starred.map { |repository| repository.fetch("nameWithOwner") },
        newly_starred: unstarred.map { |repository| repository.fetch("nameWithOwner") }
      )
    end

    private

    def star(name_with_owner)
      owner, name = name_with_owner.split("/", 2).map { |part| URI.encode_www_form_component(part) }
      @client.put("/user/starred/#{owner}/#{name}")
    end
  end
end

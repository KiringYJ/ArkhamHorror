require "yaml"

# Push and manual publication share the publish job. A dynamic group could
# separate them from each other or from cleanup of a different revision.
writers = { "publish-image.yml" => "publish", "cleanup-images.yml" => "cleanup" }
groups = writers.map do |file, job|
  path = File.expand_path("../../.github/workflows/#{file}", __dir__)
  workflow = YAML.safe_load_file(path, aliases: true)
  lock = workflow.fetch("jobs").fetch(job).fetch("concurrency")
  group = lock.fetch("group")
  abort "#{job} needs a fixed writer group" unless group.match?(/\A[\w-]+\z/)
  abort "#{job} could cancel a pending writer" unless lock["queue"] == "max"
  abort "#{job} could interrupt a writer" unless lock.fetch("cancel-in-progress", false) == false
  group
end
abort "Publication and cleanup must serialize GHCR writes" unless groups.uniq.one?

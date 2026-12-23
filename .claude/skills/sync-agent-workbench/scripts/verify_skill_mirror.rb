# frozen_string_literal: true

require "yaml"
require_relative "managed_paths"

module AgentWorkbench
  class SkillMirrorVerificationError < StandardError; end

  module SkillMirror
    module_function

    def selection(workbench_root, consumer_root)
      source_root = Pathname(workbench_root).expand_path
      manifest = YAML.safe_load_file(source_root / "manifest.yaml")
      config = ManagedPaths.workflow_config(manifest, source_root, Pathname(consumer_root).expand_path)
      ManagedPaths.selected_skills(manifest, config)
    rescue ManagedPaths::Error, Psych::Exception, SystemCallError => e
      raise SkillMirrorVerificationError, e.message
    end

    def verify(workbench_root, consumer_root, claude: false)
      source_root = Pathname(workbench_root).expand_path
      output_root = Pathname(consumer_root).expand_path
      errors = []

      selection(source_root, output_root).each do |name, source_path|
        source_file = ManagedPaths.safe_join(source_root, source_path)
        source_directory = source_file.dirname
        unless source_file.file?
          raise SkillMirrorVerificationError, "missing registered source: #{source_file}"
        end
        if ManagedPaths.symlink_component?(source_file, source_root)
          raise SkillMirrorVerificationError, "registered source uses a symlink: #{source_file}"
        end
        managed_files = ManagedPaths.relative_entries(source_directory, source_boundary: source_root)
        destinations = { ".agents" => ManagedPaths.safe_join(output_root, ".agents/skills/#{name}") }
        destinations[".claude"] = ManagedPaths.safe_join(output_root, ".claude/skills/#{name}") if claude

        destinations.each do |label, destination|
          if ManagedPaths.symlink_component?(destination, output_root)
            errors << "#{label}/skills/#{name}: skill directory is a symlink"
            next
          end

          managed_files.each do |relative_path|
            expected = ManagedPaths.safe_join(source_directory, relative_path)
            actual = ManagedPaths.safe_join(destination, relative_path)
            if ManagedPaths.symlink_component?(actual, output_root)
              errors << "#{label}/skills/#{name}/#{relative_path}: managed path is a symlink"
            elsif !actual.file?
              errors << "#{label}/skills/#{name}/#{relative_path}: missing managed file"
            elsif expected.binread != actual.binread
              errors << "#{label}/skills/#{name}/#{relative_path}: content differs from registered source"
            end
          end
        end

        next unless claude

        claude_destination = destinations.fetch(".claude")
        next if ManagedPaths.symlink_component?(claude_destination, output_root)

        extra_claude_files = ManagedPaths.relative_entries(claude_destination) - managed_files
        extra_claude_files.each do |relative_path|
          errors << ".claude/skills/#{name}/#{relative_path}: unregistered mirror file"
        end
      end

      errors
    rescue ManagedPaths::Error => e
      raise SkillMirrorVerificationError, e.message
    end
  end
end

if $PROGRAM_NAME == __FILE__
  unless ARGV.length == 2 || (ARGV.length == 3 && %w[--claude --list].include?(ARGV[2]))
    warn "usage: ruby verify_skill_mirror.rb <workbench-root> <consumer-root> [--claude|--list]"
    exit 2
  end

  begin
    if ARGV[2] == "--list"
      puts AgentWorkbench::SkillMirror.selection(ARGV[0], ARGV[1]).keys
      exit
    end
    errors = AgentWorkbench::SkillMirror.verify(ARGV[0], ARGV[1], claude: ARGV[2] == "--claude")
    if errors.empty?
      puts "SKILL_MIRROR=PASS"
    else
      warn errors.join("\n")
      exit 1
    end
  rescue KeyError, Psych::Exception, AgentWorkbench::SkillMirrorVerificationError => e
    warn "skill mirror verification failed: #{e.message}"
    exit 1
  end
end

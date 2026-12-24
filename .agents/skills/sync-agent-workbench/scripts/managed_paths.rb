# frozen_string_literal: true

require "pathname"
require "yaml"

module AgentWorkbench
  module ManagedPaths
    class Error < StandardError; end

    PATH_PATTERNS = {
      "modules" => "guide/%s.md",
      "profiles" => "profiles/%s.yaml",
      "portable_prompts" => "prompts/%s.md",
      "portable_skills" => "skills/%s/SKILL.md",
      "legacy_prompts" => "prompts/%s.md"
    }.freeze
    COMPACT_NAME = /\A[a-z0-9]+(?:-[a-z0-9]+)*\z/
    LEGACY_NAME = /\A[a-zA-Z0-9_][a-zA-Z0-9_.-]*\z/

    module_function

    def manifest_paths(manifest, section, required: true)
      unless manifest.is_a?(Hash)
        raise Error, "manifest must be a mapping"
      end
      return {} if !required && !manifest.key?(section)

      entries = manifest.fetch(section)
      if entries.is_a?(Array) && PATH_PATTERNS.key?(section)
        return entries.each_with_object({}) do |name, paths|
          validate_name!(name, section, COMPACT_NAME)
          raise Error, "duplicate manifest #{section} name: #{name}" if paths.key?(name)

          paths[name] = normalize_path(format(PATH_PATTERNS.fetch(section), name))
        end
      end

      if entries.is_a?(Hash) && section != "legacy_prompts"
        return entries.to_h do |name, entry|
          validate_name!(name, section, LEGACY_NAME)
          unless entry.is_a?(Hash) && entry.key?("path")
            raise Error, "manifest #{section}.#{name} must define a path"
          end

          path = normalize_path(entry.fetch("path"))
          if section == "portable_skills" && File.basename(path) != "SKILL.md"
            raise Error, "manifest #{section}.#{name} must point to SKILL.md"
          end
          [name, path]
        end
      end

      expected = case section
                 when "legacy_prompts" then "a sequence of names"
                 when "templates" then "a mapping"
                 else "a sequence of names or a mapping"
                 end
      raise Error, "manifest #{section} must be #{expected}"
    end

    def validated_targets(config, source)
      targets = config.fetch("targets", {})
      raise Error, "#{source} targets must be a mapping" unless targets.is_a?(Hash)
      raise Error, "#{source} targets must be booleans" unless targets.values.all? { |v| v == true || v == false }

      targets
    end

    # Project targets override the nearest profile, then its ancestors.
    # Pack choices belong only to the project.
    def workflow_config(manifest, source_root, output_root)
      file = output_root / ".agent-workbench.yaml"
      raise Error, "unsafe project config" if file.symlink?

      config = file.exist? ? YAML.safe_load_file(file) : {}
      raise Error, "project config must be a mapping" unless config.is_a?(Hash)
      profiles = manifest_paths(manifest, "profiles", required: false)
      name = config.fetch("profile", "base") unless profiles.empty?
      raise Error, "missing profile name" if !profiles.empty? && name.nil?
      targets = validated_targets(config, "project")
      seen = []
      until name.nil?
        raise Error, "profile cycle at #{name}" if seen.include?(name)
        seen << name
        path = safe_join(source_root, profiles.fetch(name) { raise Error, "unknown profile: #{name}" })
        raise Error, "symlinked profile: #{name}" if symlink_component?(path, source_root)
        profile = YAML.safe_load_file(path)
        raise Error, "invalid profile: #{name}" unless profile.is_a?(Hash)

        targets = validated_targets(profile, "profile #{name}").merge(targets)
        name = profile["extends"]
      end
      config.merge("targets" => targets)
    rescue Psych::Exception, SystemCallError => e
      raise Error, e.message
    end

    # Keep the whole registry available to historical ledger migration.
    # Only a current install, audit or mirror check uses this subset.
    def selected_skills(manifest, config)
      skills = manifest_paths(manifest, "portable_skills")
      raise Error, "project config must be a mapping" unless config.is_a?(Hash)
      targets = config.fetch("targets", {})
      unless targets.is_a?(Hash) && [true, false].include?(targets.fetch("portable_skills", true))
        raise Error, "targets.portable_skills must be a boolean"
      end
      return {} if targets["portable_skills"] == false

      requested = config.fetch("skill_packs", [])
      unless requested.is_a?(Array) && requested.uniq == requested
        raise Error, "skill_packs must be a list of distinct pack names"
      end
      return skills if !manifest.key?("skill_packs") && requested.empty?

      packs = manifest["skill_packs"]
      raise Error, "manifest skill_packs must define core" unless packs.is_a?(Hash) && packs.key?("core")
      packs.each do |name, members|
        validate_name!(name, "skill_packs", COMPACT_NAME)
        unless members.is_a?(Array) && !members.empty? && members.uniq == members
          raise Error, "invalid skill list for pack #{name}"
        end
        unknown = members - skills.keys
        raise Error, "unknown skills in #{name}: #{unknown.inspect}" unless unknown.empty?
      end
      unknown = requested - packs.keys
      raise Error, "unknown skill packs: #{unknown.inspect}" unless unknown.empty?

      selected = packs.values_at("core", *requested).flatten
      skills.select { |name, _| selected.include?(name) }
    end

    def validate_name!(name, section, pattern)
      if name.is_a?(String)
        components = section == "modules" ? name.split("/", -1) : [name]
        return if components.any? && components.all? { |part| part.match?(pattern) && safe_component?(part) }
      end

      raise Error, "invalid manifest #{section} name: #{name.inspect}"
    end

    def normalize_path(path)
      if path.is_a?(String)
        value = path.tr("\\", "/")
        components = value.split("/").reject { |part| part.empty? || part == "." }
        if !value.start_with?("/") && components.any? && components.all? { |part| safe_component?(part) }
          return components.join("/")
        end
      end

      raise Error, "unsafe repository-relative path: #{path.inspect}"
    end

    def safe_component?(component)
      component != ".." && !component.match?(/[\x00-\x1f:*?"<>|]/) && !component.end_with?(".", " ") &&
        !component.match?(/\A(?:CON|PRN|AUX|NUL|COM[1-9¹²³]|LPT[1-9¹²³])(?:\.|\z)/i)
    end

    def safe_join(root, relative_path)
      root / normalize_path(relative_path)
    end

    def relative_entries(directory, source_boundary: nil)
      if source_boundary
        unless directory.directory?
          raise Error, "missing registered source directory: #{directory}"
        end
        if symlink_component?(directory, source_boundary)
          raise Error, "registered source uses a symlink: #{directory}"
        end
      end

      directory.glob("**/*", File::FNM_DOTMATCH).filter_map do |path|
        if path.symlink?
          raise Error, "registered source contains a symlink: #{path}" if source_boundary
        elsif !path.file?
          next
        end

        relative_path = path.relative_path_from(directory).to_s
        if source_boundary && normalize_path(relative_path) != relative_path
          raise Error, "registered source has a non-portable relative path: #{relative_path.inspect}"
        end

        relative_path
      end.sort
    end

    def symlink_component?(path, boundary)
      current = path
      loop do
        return true if current.symlink?
        return false if current == boundary || current == current.parent

        current = current.parent
      end
    end
  end
end

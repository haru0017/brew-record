# frozen_string_literal: true

require 'yaml'
require 'fileutils'
require 'English'

class BrewRecord
  CONFIG_PATH = File.expand_path('~/.config/brew-record/config.yml')

  def run(args)
    command = args.shift

    case command
    when 'install'
      @config = load_config
      install_package(args)
    when 'help', nil
      show_help
    else
      puts "Unknown command: #{command}"
      show_help
      exit 1
    end
  end

  private

  def load_config
    unless File.exist?(CONFIG_PATH)
      puts "Configuration file not found at #{CONFIG_PATH}"
      puts 'Please create a configuration file with your Brewfile targets.'
      exit 1
    end

    begin
      config = YAML.load_file(CONFIG_PATH)
      validate_config(config)
      config
    rescue StandardError => e
      puts "Error loading configuration: #{e.message}"
      exit 1
    end
  end

  def validate_config(config)
    raise "Invalid configuration: 'targets' must be a hash" unless config['targets'].is_a?(Hash)

    raise 'Invalid configuration: at least one target must be defined' if config['targets'].empty?

    config['targets'].each do |name, target|
      raise "Invalid configuration: target '#{name}' must have a 'path'" unless target['path']

      expanded_path = File.expand_path(target['path'])
      puts "Warning: Brewfile at #{expanded_path} does not exist for target '#{name}'" unless File.exist?(expanded_path)
    end
  end

  def install_package(packages)
    if packages.empty?
      puts 'Usage: brew-record install <package> [<package2> ...]'
      exit 1
    end

    # Execute brew install
    puts "Installing #{packages.join(', ')}..."
    system('brew', 'install', *packages)

    unless $CHILD_STATUS.success?
      puts 'Brew install failed'
      exit 1
    end

    # Ask which target to record to
    target = select_target(packages)

    if target && target != 'skip'
      add_to_brewfile(target, packages)
      puts "\nSuccessfully added #{packages.join(', ')} to #{target}"
    elsif target == 'skip'
      puts "\nSkipped recording packages to Brewfile"
    end
  end

  def select_target(packages)
    targets = @config['targets'].keys

    puts "\n#{'=' * 40}"
    puts 'Record to:'
    targets.each_with_index do |target, index|
      target_config = @config['targets'][target]
      desc = target_config['description'] ? " - #{target_config['description']}" : ''
      puts "  #{index + 1}) #{target}#{desc}"
    end
    puts "  #{targets.length + 1}) skip"
    puts '=' * 40

    print "Select (1-#{targets.length + 1}): "

    choice = $stdin.gets.chomp

    if choice.match?(/^\d+$/)
      index = choice.to_i - 1
      if index >= 0 && index < targets.length
        return targets[index]
      elsif index == targets.length
        return 'skip'
      end
    end

    puts 'Invalid selection. Please try again.'
    select_target(packages)
  end

  def add_to_brewfile(target_name, packages)
    target = @config['targets'][target_name]
    brewfile_path = File.expand_path(target['path'])

    # Ensure directory exists
    FileUtils.mkdir_p(File.dirname(brewfile_path))

    # Create Brewfile if it doesn't exist
    File.write(brewfile_path, "# Brewfile for #{target_name}\n\n") unless File.exist?(brewfile_path)

    # Read existing content
    content = File.read(brewfile_path)
    lines = content.lines

    # Track which packages were added/existed
    added = []
    existed = []

    # Add packages
    packages.each do |package|
      brew_line = "brew \"#{package}\""

      # Check if package already exists (with flexible matching)
      if lines.any? { |line| [brew_line, "brew '#{package}'"].include?(line.strip) }
        existed << package
      else
        # Add newline if file doesn't end with one
        lines << "\n" unless lines.empty? || lines.last.end_with?("\n")
        lines << "#{brew_line}\n"
        added << package
      end
    end

    # Write back to file
    File.write(brewfile_path, lines.join)

    # Report results
    puts "\nTarget: #{target_name} (#{brewfile_path})"
    added.each { |pkg| puts "  ✓ Added: #{pkg}" } unless added.empty?
    existed.each { |pkg| puts "  - Already exists: #{pkg}" } unless existed.empty?
  end

  def show_help
    puts <<~HELP
      brew-record - Install and record packages across multiple Brewfiles

      COMMANDS:
        install <package>...  Install via brew and record to selected Brewfile
        help                  Show this help message

      CONFIGURATION:
        Create ~/.config/brew-record/config.yml:

        targets:
          base:
            path: ~/dotfiles/Brewfile
            description: Base Brewfile for all machines
          macbook:
            path: ~/dotfiles/Brewfile.macbook
            description: MacBook specific packages
    HELP
  end
end

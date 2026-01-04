# frozen_string_literal: true

require 'minitest/autorun'
require 'fileutils'
require 'tmpdir'
require 'yaml'

$LOAD_PATH.unshift File.expand_path('../lib', __dir__)
require 'brew_record'

class TestBrewRecord < Minitest::Test
  def setup
    @tmp_dir = Dir.mktmpdir
    @config_file = File.join(@tmp_dir, 'config.yml')
    @base_dir = File.join(@tmp_dir, 'dotfiles')
    @work_dir = File.join(@tmp_dir, 'work')
    FileUtils.mkdir_p(@base_dir)
    FileUtils.mkdir_p(@work_dir)
    @brewfile_base = File.join(@base_dir, 'Brewfile')
    @brewfile_work = File.join(@work_dir, 'Brewfile')

    # Create test config
    config = {
      'targets' => {
        'base' => {
          'path' => @brewfile_base,
          'description' => 'Base packages'
        },
        'work' => {
          'path' => @brewfile_work,
          'description' => 'Work packages'
        }
      }
    }
    File.write(@config_file, YAML.dump(config))

    # Create initial Brewfiles
    File.write(@brewfile_base, "# Base Brewfile\nbrew \"git\"\n")
    File.write(@brewfile_work, "# Work Brewfile\n")

    # Override CONFIG_PATH for testing
    @original_config_path = BrewRecord::CONFIG_PATH
    BrewRecord.send(:remove_const, :CONFIG_PATH)
    BrewRecord.const_set(:CONFIG_PATH, @config_file)

    @brew_record = BrewRecord.new
  end

  def teardown
    # Restore original CONFIG_PATH
    BrewRecord.send(:remove_const, :CONFIG_PATH)
    BrewRecord.const_set(:CONFIG_PATH, @original_config_path)

    # Clean up temp directory
    FileUtils.rm_rf(@tmp_dir)
  end

  def test_help_command
    output = capture_io do
      @brew_record.run(['help'])
    end

    assert_match(/brew-record/, output[0])
  end

  def test_missing_config_file
    FileUtils.rm(@config_file)

    output, = capture_io do
      assert_raises(SystemExit) do
        @brew_record.run(%w[install htop])
      end
    end

    assert_match(/Configuration file not found/, output)
    assert_match(/#{Regexp.escape(@config_file)}/, output)
    assert_match(/Please create a configuration file/, output)
  end

  def test_invalid_config_structure
    File.write(@config_file, YAML.dump({ 'invalid' => 'structure' }))

    output, = capture_io do
      assert_raises(SystemExit) do
        @brew_record.run(%w[install htop])
      end
    end

    assert_match(/Invalid configuration/, output)
    assert_match(/targets.*must be a hash/, output)
  end

  def test_empty_targets
    File.write(@config_file, YAML.dump({ 'targets' => {} }))

    output, = capture_io do
      assert_raises(SystemExit) do
        @brew_record.run(%w[install htop])
      end
    end

    assert_match(/Invalid configuration/, output)
    assert_match(/at least one target must be defined/, output)
  end

  def test_target_without_path
    config = {
      'targets' => {
        'base' => {
          'description' => 'No path provided'
        }
      }
    }
    File.write(@config_file, YAML.dump(config))

    output, = capture_io do
      assert_raises(SystemExit) do
        @brew_record.run(%w[install htop])
      end
    end

    assert_match(/Invalid configuration/, output)
    assert_match(/target 'base' must have a 'path'/, output)
  end

  def test_add_package_to_brewfile
    # Test the add_to_brewfile method directly
    config = YAML.load_file(@config_file)
    @brew_record.instance_variable_set(:@config, config)

    # Add a new package
    @brew_record.send(:add_to_brewfile, 'base', ['htop'])

    content = File.read(@brewfile_base)
    assert_match(/brew "htop"/, content)
    assert_match(/brew "git"/, content) # Original package should still be there
  end

  def test_skip_duplicate_package
    config = YAML.load_file(@config_file)
    @brew_record.instance_variable_set(:@config, config)

    # Try to add git which already exists
    output = capture_io do
      @brew_record.send(:add_to_brewfile, 'base', ['git'])
    end

    assert_match(/Already exists: git/, output[0])
  end

  def test_create_new_brewfile
    config = YAML.load_file(@config_file)
    @brew_record.instance_variable_set(:@config, config)

    new_brewfile = File.join(@tmp_dir, 'Brewfile.new')
    config['targets']['new'] = { 'path' => new_brewfile }

    @brew_record.send(:add_to_brewfile, 'new', ['vim'])

    assert File.exist?(new_brewfile)
    content = File.read(new_brewfile)
    assert_match(/brew "vim"/, content)
  end

  def test_multiple_packages_addition
    config = YAML.load_file(@config_file)
    @brew_record.instance_variable_set(:@config, config)

    packages = %w[htop wget curl]
    @brew_record.send(:add_to_brewfile, 'work', packages)

    content = File.read(@brewfile_work)
    packages.each do |pkg|
      assert_match(/brew "#{pkg}"/, content)
    end
  end

  def test_unknown_command
    output = capture_io do
      assert_raises(SystemExit) do
        @brew_record.run(['unknown'])
      end
    end

    assert_match(/Unknown command: unknown/, output[0])
  end

  def test_install_without_packages
    output, = capture_io do
      assert_raises(SystemExit) do
        @brew_record.run(['install'])
      end
    end

    assert_match(/Usage: brew-record install/, output)
    assert_match(/<package>/, output)
  end

  def test_flexible_quote_matching
    config = YAML.load_file(@config_file)
    @brew_record.instance_variable_set(:@config, config)

    # Add package with double quotes
    File.write(@brewfile_base, "# Base Brewfile\nbrew \"git\"\n")

    # Try to add the same package with single quotes (should be detected as duplicate)
    output = capture_io do
      @brew_record.send(:add_to_brewfile, 'base', ['git'])
    end

    assert_match(/Already exists: git/, output[0])
  end
end

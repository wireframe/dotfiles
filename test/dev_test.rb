#!/usr/bin/ruby
# Drives home/bin/dev against the real process-compose, with a temporary
# catalog and socket so it never touches the projects that are running.
require 'fileutils'
require 'json'
require 'minitest/autorun'
require 'open3'
require 'tmpdir'

class DevTest < Minitest::Test
  DEV = File.expand_path('../home/bin/dev', __dir__)

  CATALOG = <<~YAML.freeze
    version: "0.5"
    is_strict: true
    processes:
      web:
        command: "sleep 1; echo Ready in 5ms; exec sleep 300"
        ready_log_line: "Ready in"
        disabled: true
      broken:
        command: "echo cannot find module; exit 1"
        ready_log_line: "Ready in"
        disabled: true
  YAML

  ADDED = <<~YAML.freeze
    processes:
      added:
        command: "exec sleep 300"
        disabled: true
  YAML

  MARKER_CHECKER = <<~YAML.freeze
    processes:
      checker:
        command: '[[ -n $${DEV_TEST_MARKER:-} ]] && echo marker leaked; echo Ready in 5ms; exec sleep 300'
        ready_log_line: "Ready in"
        disabled: true
  YAML

  def setup
    # Not Dir.tmpdir: a socket path over 104 bytes is refused, and macOS's is long.
    @root = Dir.mktmpdir('dev-test', '/tmp')
    @catalog = File.join(@root, 'catalog')
    @state = File.join(@root, 'state')
    FileUtils.mkdir_p(@catalog)
    File.write(File.join(@catalog, 'projects.yaml'), CATALOG)
  end

  def teardown
    dev('down')
    FileUtils.rm_rf(@root)
  end

  def test_start_returns_once_the_project_is_ready
    assert_succeeds dev('start', 'web')
    assert_equal 'Ready', process('web')['is_ready']
  end

  def test_start_is_fine_when_already_running
    assert_succeeds dev('start', 'web')
    pid = process('web')['pid']
    assert_succeeds dev('start', 'web')
    assert_equal pid, process('web')['pid']
  end

  def test_start_reports_a_project_that_exits
    output, status = dev('start', 'broken')
    assert_equal 1, status.exitstatus, output
    assert_includes output, 'cannot find module'
  end

  def test_start_rejects_an_unknown_project
    output, status = dev('start', 'nope')
    assert_equal 1, status.exitstatus, output
    assert_includes output, 'nope'
  end

  def test_stop_is_fine_whether_or_not_it_is_running
    assert_succeeds dev('start', 'web')
    assert_succeeds dev('stop', 'web')
    refute process('web')['is_running']
    assert_succeeds dev('stop', 'web')
  end

  def test_stop_is_fine_when_the_runner_is_down
    assert_succeeds dev('stop', 'web')
    refute runner_up?
  end

  def test_restart_replaces_the_process
    assert_succeeds dev('start', 'web')
    before = process('web')['pid']
    assert_succeeds dev('restart', 'web')
    refute_equal before, process('web')['pid']
  end

  def test_restart_waits_for_a_project_that_is_slow_to_exit
    File.write(File.join(@catalog, 'projects.local.yaml'), <<~YAML)
      processes:
        slow:
          command: "trap 'sleep 2; exit 0' TERM; echo Ready in 5ms; while true; do sleep 0.1; done"
          ready_log_line: "Ready in"
          disabled: true
    YAML
    assert_succeeds dev('start', 'slow')
    before = process('slow')['pid']
    assert_succeeds dev('restart', 'slow')
    assert process('slow')['is_running']
    refute_equal before, process('slow')['pid']
  end

  def test_ls_lists_stopped_projects
    assert_succeeds dev('up')
    output, = dev('ls')
    assert_match(/web\s.*Disabled/, output)
  end

  def test_ls_fails_without_starting_the_runner
    _, status = dev('ls')
    refute status.success?
    refute runner_up?
  end

  def test_reload_adds_a_local_project_without_restarting_the_others
    assert_succeeds dev('start', 'web')
    pid = process('web')['pid']
    File.write(File.join(@catalog, 'projects.local.yaml'), ADDED)
    assert_succeeds dev('reload')
    assert_equal 'Disabled', process('added')['status']
    assert_equal pid, process('web')['pid']
  end

  def test_up_reports_a_catalog_it_cannot_load
    File.write(File.join(@catalog, 'projects.yaml'), "is_strict: true\nprocesses: { web: { comand: x } }\n")
    output, status = dev('up')
    refute status.success?
    assert_includes output, 'comand'
  end

  def test_up_recovers_from_a_socket_left_by_a_crash
    assert_succeeds dev('up')
    system('pkill', '-9', '-f', File.join(@state, 'runner.log'))
    sleep 0.5
    assert File.exist?(File.join(@state, 'pc.sock')), 'the crash should leave the socket behind'
    assert_succeeds dev('up')
    assert runner_up?
  end

  def test_up_fails_at_once_when_process_compose_is_not_installed
    started = Time.now
    output, status = dev('up', HOME: @root)
    refute status.success?
    assert_match(/process-compose: .*(not found|No such file)/, output)
    assert_operator Time.now - started, :<, 5
  end

  def test_projects_do_not_get_the_dotenv_of_the_folder_dev_runs_in
    elsewhere = File.join(@root, 'another-project')
    FileUtils.mkdir_p(elsewhere)
    File.write(File.join(elsewhere, '.env'), "DEV_TEST_MARKER=yes\n")
    refute_marker_reaches_a_project(from: elsewhere)
  end

  def test_projects_do_not_get_the_callers_shell_variables
    refute_marker_reaches_a_project(DEV_TEST_MARKER: 'yes')
  end

  def test_logs_prints_a_projects_output
    assert_succeeds dev('start', 'web')
    output, status = dev('logs', 'web')
    assert status.success?, output
    assert_includes output, 'Ready in 5ms'
  end

  def test_logs_fails_without_starting_the_runner
    output, status = dev('logs', 'web')
    refute status.success?
    assert_includes output, 'the runner is down'
    refute runner_up?
  end

  def test_only_the_owner_can_reach_the_socket
    assert_succeeds dev('up')
    assert_equal 0o700, File.stat(@state).mode & 0o777
  end

  private

  def dev(*args, from: Dir.pwd, **env)
    env = env.transform_keys(&:to_s).merge('DEV_CATALOG_DIR' => @catalog, 'DEV_STATE_DIR' => @state)
    Open3.capture2e(env, DEV, *args, chdir: from)
  end

  def refute_marker_reaches_a_project(**options)
    File.write(File.join(@catalog, 'projects.local.yaml'), MARKER_CHECKER)
    assert_succeeds dev('start', 'checker', **options)
    output, = dev('logs', 'checker')
    assert_includes output, 'Ready in'
    refute_includes output, 'marker leaked'
  end

  def assert_succeeds(result)
    output, status = result
    assert status.success?, output
  end

  def process(name)
    JSON.parse(get("process/#{name}"))
  end

  def runner_up?
    !get('live').empty?
  end

  def get(path)
    output, = Open3.capture2('curl', '-s', '--unix-socket', File.join(@state, 'pc.sock'), "http://x/#{path}")
    output
  end
end

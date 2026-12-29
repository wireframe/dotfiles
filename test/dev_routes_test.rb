#!/usr/bin/ruby
require 'fileutils'
require 'json'
require 'minitest/autorun'
require 'minitest/mock'
require 'openssl'
require 'tmpdir'

load File.expand_path('../home/bin/dev-routes', __dir__)

class CatalogTest < Minitest::Test
  PUBLIC = <<~YAML.freeze
    processes:
      tao:
        command: bin/server
        x-route: { name: tao, port: 3334 }
      tao-window:
        command: bin/shell
      cbs:
        command: bin/start-app
        x-route: { name: cbs, port: 5173 }
  YAML

  LOCAL = <<~YAML.freeze
    x-proxy-container: some-proxy
    processes:
      private:
        command: bin/app
        x-route: { name: private, port: 4310 }
      cbs:
        working_dir: /elsewhere
  YAML

  def setup
    @folder = Dir.mktmpdir
  end

  def teardown
    FileUtils.rm_rf(@folder)
  end

  def test_catalog_lists_routes_by_name_and_skips_processes_without_one
    write('projects.yaml', PUBLIC)
    assert_equal [Route.new('cbs', 5173), Route.new('tao', 3334)], catalog.routes
  end

  def test_catalog_merges_the_local_file
    write('projects.yaml', PUBLIC)
    write('projects.local.yaml', LOCAL)
    assert_equal %w[cbs private tao], catalog.routes.map(&:name)
  end

  def test_catalog_reads_the_proxy_container
    write('projects.yaml', PUBLIC)
    write('projects.local.yaml', LOCAL)
    assert_equal 'some-proxy', catalog.proxy_container
  end

  def test_catalog_has_no_proxy_container_without_the_local_file
    write('projects.yaml', PUBLIC)
    assert_nil catalog.proxy_container
  end

  def test_catalog_accepts_a_local_file_with_no_projects
    write('projects.yaml', PUBLIC)
    write('projects.local.yaml', "x-proxy-container: some-proxy\nprocesses: {}\n")
    assert_equal %w[cbs tao], catalog.routes.map(&:name)
  end

  def test_catalog_rejects_a_name_that_is_not_a_hostname
    ['../etc', 'Cbs', 'a.b', "cbs\nx", ''].each do |name|
      write('projects.yaml', YAML.dump('processes' => { 'x' => { 'x-route' => { 'name' => name, 'port' => 1 } } }))
      error = assert_raises(ArgumentError) { catalog.routes }
      assert_includes error.message, name.inspect
    end
  end

  def test_catalog_names_the_project_whose_route_is_incomplete
    [{ 'port' => 5173 }, { 'name' => 123, 'port' => 5173 }, { 'name' => 'cbs' }, { 'name' => 'cbs', 'port' => '5173' },
     { 'name' => 'cbs', 'port' => 70_000 }, 'cbs'].each do |route|
      write('projects.yaml', YAML.dump('processes' => { 'my-project' => { 'x-route' => route } }))
      error = assert_raises(ArgumentError, route.inspect) { catalog.routes }
      assert_includes error.message, 'my-project'
    end
  end

  def test_catalog_has_no_conflicts_when_every_port_and_name_is_its_own
    assert_empty conflicts('cbs' => { 'x-route' => { 'name' => 'cbs', 'port' => 5173 }, 'x-ports' => [3001] },
                           'tao' => { 'x-route' => { 'name' => 'tao', 'port' => 3334 } },
                           'tao-window' => { 'x-ports' => [3335, 9333] })
  end

  def test_catalog_reports_two_routes_on_one_port
    assert_conflict(/5173.*cbs.*sims/, 'cbs' => { 'x-route' => { 'name' => 'cbs', 'port' => 5173 } },
                                       'sims' => { 'x-route' => { 'name' => 'sims', 'port' => 5173 } })
  end

  def test_catalog_reports_a_route_on_another_projects_second_port
    assert_conflict(/3001.*api.*cbs/, 'api' => { 'x-route' => { 'name' => 'api', 'port' => 3001 } },
                                      'cbs' => { 'x-ports' => [3001] })
  end

  def test_catalog_reports_a_reserved_port
    assert_conflict(/4200.*sims.*reserved/, { 'sims' => { 'x-ports' => [4200] } }, reserved: [80, 4200])
  end

  def test_catalog_rejects_extra_ports_that_are_not_numbers
    ['3001', '8000-8002', 0].each do |port|
      error = assert_raises(ArgumentError, port.inspect) { conflicts('api' => { 'x-ports' => [port] }) }
      assert_includes error.message, 'api'
      error = assert_raises(ArgumentError, port.inspect) { conflicts({}, reserved: [port]) }
      assert_includes error.message, 'x-reserved-ports'
    end
  end

  def test_catalog_reports_two_projects_with_one_name
    assert_conflict(/cbs\.localhost.*first.*second/, 'first' => { 'x-route' => { 'name' => 'cbs', 'port' => 1 } },
                                                     'second' => { 'x-route' => { 'name' => 'cbs', 'port' => 2 } })
  end

  private

  def catalog
    Catalog.new(@folder)
  end

  def conflicts(processes, reserved: [])
    write('projects.yaml', YAML.dump('x-reserved-ports' => reserved, 'processes' => processes))
    catalog.conflicts
  end

  def assert_conflict(pattern, processes, reserved: [])
    found = conflicts(processes, reserved: reserved)
    assert_equal 1, found.size, found.inspect
    assert_match pattern, found.first
  end

  def write(file, contents)
    File.write(File.join(@folder, file), contents)
  end
end

class EnvoyPatchTest < Minitest::Test
  FIXTURE = File.expand_path('fixtures/envoy.yaml', __dir__)
  CBS = SecuredRoute.new('cbs', 5173, 'cbs certificate', 'cbs key')
  TAO = SecuredRoute.new('tao', 3334, 'tao certificate', 'tao key')

  def setup
    @original = YAML.load_file(FIXTURE)
  end

  def test_patch_routes_a_name_to_its_port
    patched = EnvoyPatch.apply(@original, [CBS])
    chain = https_listener(patched)['filter_chains'].first
    assert_equal ['cbs.localhost'], chain.dig('filter_chain_match', 'server_names')
    assert_equal 'personal_cbs', chain['name']

    manager = chain.dig('filters', 0, 'typed_config')
    route = manager.dig('route_config', 'virtual_hosts', 0, 'routes', 0, 'route')
    assert_equal({ 'cluster' => 'personal_cbs', 'timeout' => '0s' }, route)
    assert_equal [{ 'upgrade_type' => 'websocket' }], manager['upgrade_configs']
    assert_equal ['envoy.filters.http.router'], manager['http_filters'].map { |filter| filter['name'] }
    assert_equal({ 'address' => 'host.docker.internal', 'port_value' => 5173 }, upstream(patched, 'personal_cbs'))
  end

  def test_patch_serves_each_name_its_own_certificate
    patched = EnvoyPatch.apply(@original, [CBS, TAO])
    certificates = https_listener(patched)['filter_chains'].first(2).map do |chain|
      chain.dig('transport_socket', 'typed_config', 'common_tls_context', 'tls_certificates', 0)
    end
    assert_equal ['cbs certificate', 'tao certificate'], certificates.map { |pair| pair.dig('certificate_chain', 'inline_string') }
    assert_equal ['cbs key', 'tao key'], certificates.map { |pair| pair.dig('private_key', 'inline_string') }
  end

  def test_patch_reads_the_hostname_before_choosing_a_chain
    filters = https_listener(EnvoyPatch.apply(@original, [CBS, TAO]))['listener_filters']
    assert_equal ['personal_tls_inspector'], filters.map { |filter| filter['name'] }
  end

  def test_patch_applied_twice_changes_nothing
    once = EnvoyPatch.apply(@original, [CBS, TAO])
    assert_equal once, EnvoyPatch.apply(once, [CBS, TAO])
  end

  def test_patch_removes_a_dropped_route
    patched = EnvoyPatch.apply(EnvoyPatch.apply(@original, [CBS, TAO]), [TAO])
    assert_equal EnvoyPatch.apply(@original, [TAO]), patched
  end

  def test_patch_with_no_routes_restores_the_original
    assert_equal @original, EnvoyPatch.apply(EnvoyPatch.apply(@original, [CBS, TAO]), [])
    assert_equal @original, EnvoyPatch.apply(@original, [])
  end

  def test_patch_keeps_listener_filters_it_did_not_add
    own = { 'name' => 'envoy.filters.listener.proxy_protocol' }
    https_listener(@original)['listener_filters'] = [own]
    patched = EnvoyPatch.apply(@original, [CBS])
    assert_includes https_listener(patched)['listener_filters'], own
    assert_equal @original, EnvoyPatch.apply(patched, [])
  end

  def test_patch_leaves_everything_else_alone
    [[CBS], [CBS, TAO], []].each do |routes|
      patched = EnvoyPatch.apply(@original, routes)
      assert_equal listener(@original, 80), listener(patched, 80)
      assert_equal https_listener(@original)['filter_chains'].last, https_listener(patched)['filter_chains'].last
      assert_equal @original.dig('static_resources', 'clusters', 0), patched.dig('static_resources', 'clusters', 0)
    end
  end

  def test_patch_does_not_modify_its_input
    EnvoyPatch.apply(@original, [CBS])
    assert_equal YAML.load_file(FIXTURE), @original
  end

  def test_patch_writes_yaml_without_aliases
    refute_match(/[&*]\d+$/, YAML.dump(EnvoyPatch.apply(@original, [CBS, TAO])))
  end

  def test_patch_rejects_a_config_without_an_https_listener
    @original['static_resources']['listeners'].pop
    assert_raises(ArgumentError) { EnvoyPatch.apply(@original, [CBS]) }
  end

  private

  def listener(config, port)
    config['static_resources']['listeners'].find { |entry| entry.dig('address', 'socket_address', 'port_value') == port }
  end

  def https_listener(config)
    listener(config, 443)
  end

  def upstream(config, name)
    cluster = config['static_resources']['clusters'].find { |entry| entry['name'] == name }
    cluster.dig('load_assignment', 'endpoints', 0, 'lb_endpoints', 0, 'endpoint', 'address', 'socket_address')
  end
end

class CertificatesTest < Minitest::Test
  DAY = 24 * 60 * 60
  KEY = OpenSSL::PKey::RSA.new(1024)
  CBS = Route.new('cbs', 5173)

  def self.self_signed(valid_for)
    certificate = OpenSSL::X509::Certificate.new
    certificate.public_key = KEY.public_key
    certificate.not_before = Time.now
    certificate.not_after = Time.now + valid_for
    certificate.sign(KEY, OpenSSL::Digest::SHA256.new).to_pem
  end

  def setup
    @root = Dir.mktmpdir
    @folder = File.join(@root, 'certs')
    @commands = []
  end

  def teardown
    FileUtils.rm_rf(@root)
  end

  def test_certificate_is_issued_when_missing
    secured = certificates.secure(CBS)
    assert_equal [['mkcert', '-cert-file', path('cbs.crt'), '-key-file', path('cbs.key'), 'cbs.localhost']], @commands
    assert_equal SecuredRoute.new('cbs', 5173, File.read(path('cbs.crt')), File.read(path('cbs.key'))), secured
  end

  def test_certificate_is_reused_while_valid
    first = certificates.secure(CBS)
    assert_equal first, certificates.secure(CBS)
    assert_equal 1, @commands.size
  end

  def test_certificate_is_reissued_when_it_expires_within_30_days
    certificates(valid_for: 29 * DAY).secure(CBS)
    certificates.secure(CBS)
    assert_equal 2, @commands.size
    certificates.secure(CBS)
    assert_equal 2, @commands.size
  end

  def test_certificate_is_reissued_when_its_key_is_missing
    certificates.secure(CBS)
    File.delete(path('cbs.key'))
    certificates.secure(CBS)
    assert_equal 2, @commands.size
  end

  def test_certificate_key_is_readable_only_by_its_owner
    certificates.secure(CBS)
    assert_equal 0o600, File.stat(path('cbs.key')).mode & 0o777
    assert_equal 0o700, File.stat(@folder).mode & 0o777
  end

  def test_certificate_failure_reports_what_mkcert_said
    failing = Certificates.new(@folder, ->(*) { ['no CA found', false] })
    error = assert_raises(RuntimeError) { failing.secure(CBS) }
    assert_includes error.message, 'no CA found'
  end

  private

  def certificates(valid_for: 365 * DAY)
    Certificates.new(@folder, fake_mkcert(valid_for))
  end

  def fake_mkcert(valid_for)
    lambda do |*command|
      @commands << command
      File.write(command[2], self.class.self_signed(valid_for))
      File.write(command[4], KEY.to_pem)
      ['', true]
    end
  end

  def path(file)
    File.join(@folder, file)
  end
end

# Runs the whole script against a fake docker that records each command.
class DevRoutesTest < Minitest::Test
  FIXTURE = File.expand_path('fixtures/envoy.yaml', __dir__)

  def setup
    @root = Dir.mktmpdir
    @live = File.join(@root, 'live-envoy.yaml')
    FileUtils.cp(FIXTURE, @live)
    @docker = { reachable: true, valid: true, restarts: true }
    @commands = []
    write_catalog('x-proxy-container' => 'some-proxy', 'processes' => { 'cbs' => { 'x-route' => { 'name' => 'cbs', 'port' => 5173 } } })
  end

  def teardown
    FileUtils.rm_rf(@root)
  end

  def test_adds_the_routes_after_envoy_accepts_them
    assert_equal 0, dev_routes
    assert_equal %w[inspect run restart], docker_verbs
    assert_equal EnvoyPatch.apply(original, [secured_cbs]), live
    assert_equal 0o600, File.stat(@live).mode & 0o777
  end

  def test_validates_a_private_copy_the_way_the_container_would_run_it
    dev_routes
    validation = @commands.find { |command| command[1] == 'run' }
    assert_equal ['docker', 'run', '--rm', '--network', 'some-network'], validation.first(5)
    assert_includes validation, '/certs/server.crt:/etc/server.crt:ro'
    assert_equal ['some/envoy:v1', '--mode', 'validate', '-c', '/etc/envoy/envoy.yaml'], validation.last(5)
    assert_equal({ live_routes: 0, mode: 0o600 }, @seen_while_validating)
    refute File.exist?(@candidate), 'the copy holds private keys and must not be left behind'
  end

  def test_writes_in_place_because_the_container_mounts_that_file
    inode = File.stat(@live).ino
    dev_routes
    assert_equal inode, File.stat(@live).ino
  end

  def test_does_nothing_when_the_routes_are_already_there
    dev_routes
    @commands.clear
    before = File.stat(@live).mtime
    assert_equal 0, dev_routes
    assert_equal %w[inspect], docker_verbs
    assert_equal before, File.stat(@live).mtime
  end

  def test_leaves_the_proxy_alone_when_envoy_rejects_the_config
    @docker[:valid] = false
    assert_equal 1, dev_routes
    assert_untouched
    assert_equal %w[inspect run], docker_verbs
    assert_includes @output, 'bad config'
    refute File.exist?(@candidate)
  end

  def test_leaves_the_proxy_alone_when_docker_does_not_answer
    @docker[:reachable] = false
    assert_equal 1, dev_routes
    assert_untouched
    assert_includes @output, 'cannot connect to docker'
  end

  def test_puts_the_config_back_when_the_restart_fails_so_the_next_run_retries
    @docker[:restarts] = false
    assert_equal 1, dev_routes
    assert_includes @output, 'some-proxy'
    assert_untouched
  end

  def test_puts_the_config_back_when_writing_it_fails_part_way
    write = File.method(:write)
    full = true
    fail_once = lambda do |path, contents|
      next write.call(path, contents) unless path == @live && full

      full = false
      write.call(path, contents[0, 10])
      raise Errno::ENOSPC
    end
    File.stub(:write, fail_once) { assert_equal 1, dev_routes }
    assert_untouched
    assert_includes @output, 'No space left'
  end

  def test_does_nothing_without_a_proxy_container
    write_catalog('processes' => {})
    assert_equal 0, dev_routes
    assert_empty @commands
    assert_includes @output, 'x-proxy-container'
  end

  def test_remove_takes_out_every_route
    dev_routes
    assert_equal 0, dev_routes('--remove')
    assert_equal original, live
  end

  def test_check_reports_a_clean_catalog_without_docker
    assert_equal 0, dev_routes('--check')
    assert_empty @commands
  end

  def test_check_prints_each_conflict
    write_clashing_catalog
    assert_equal 1, dev_routes('--check')
    assert_match(/5173.*cbs.*sims/, @output)
    assert_empty @commands
  end

  def test_refuses_to_add_routes_that_conflict
    write_clashing_catalog
    assert_equal 1, dev_routes
    assert_match(/5173.*cbs.*sims/, @output)
    assert_empty @commands
    assert_untouched
  end

  def test_removes_routes_even_when_they_conflict
    dev_routes
    write_clashing_catalog
    assert_equal 0, dev_routes('--remove')
    assert_equal original, live
  end

  def test_rejects_an_unknown_option
    assert_equal 2, dev_routes('--bogus')
    assert_empty @commands
  end

  private

  def dev_routes(*arguments)
    status = nil
    out, err = capture_io do
      status = DevRoutes.new(catalog: Catalog.new(@root), folder: File.join(@root, 'state'), run: method(:run_command)).call(arguments)
    end
    @output = out + err
    status
  end

  def run_command(*command)
    @commands << command
    return issue_certificate(command) if command.first == 'mkcert'
    return ['cannot connect to docker', false] unless @docker[:reachable]

    case command[1]
    when 'inspect' then [JSON.dump([container]), true]
    when 'run' then validate(command)
    when 'restart' then ['', @docker[:restarts]]
    end
  end

  def issue_certificate(command)
    File.write(command[2], CertificatesTest.self_signed(365 * CertificatesTest::DAY))
    File.write(command[4], 'cbs key')
    ['', true]
  end

  def validate(command)
    @candidate = command.find { |word| word.end_with?(':/etc/envoy/envoy.yaml:ro') }.split(':').first
    @seen_while_validating = { live_routes: live['static_resources']['clusters'].size - 1, mode: File.stat(@candidate).mode & 0o777 }
    @docker[:valid] ? ['configuration OK', true] : ['bad config', false]
  end

  def container
    { 'Config' => { 'Image' => 'some/envoy:v1' },
      'NetworkSettings' => { 'Networks' => { 'some-network' => {} } },
      'Mounts' => [{ 'Source' => '/certs/server.crt', 'Destination' => '/etc/server.crt' },
                   { 'Source' => @live, 'Destination' => '/etc/envoy/envoy.yaml' }] }
  end

  def secured_cbs
    certificate = File.read(File.join(@root, 'state/certs/cbs.crt'))
    SecuredRoute.new('cbs', 5173, certificate, 'cbs key')
  end

  def docker_verbs
    @commands.select { |command| command.first == 'docker' }.map { |command| command[1] }
  end

  def assert_untouched
    assert_equal File.read(FIXTURE), File.read(@live)
  end

  def original
    YAML.load_file(FIXTURE)
  end

  def live
    YAML.load_file(@live)
  end

  def write_clashing_catalog
    write_catalog('x-proxy-container' => 'some-proxy',
                  'processes' => %w[cbs sims].map { |name| [name, { 'x-route' => { 'name' => name, 'port' => 5173 } }] }.to_h)
  end

  def write_catalog(catalog)
    File.write(File.join(@root, 'projects.yaml'), YAML.dump(catalog))
  end
end

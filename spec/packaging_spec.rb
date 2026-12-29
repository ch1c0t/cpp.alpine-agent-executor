RSpec.describe "OpenRC package contract" do
  let(:root) { File.expand_path("..", __dir__) }
  def source(path)
    File.read(File.join(root, path))
  end

  it "installs the executable at the service command path" do
    cmake = source("CMakeLists.txt")
    service = source("packaging/alpine-agent-executor.initd")
    target = cmake[/install\(TARGETS (\S+)/, 1]
    dir = cmake[/RUNTIME DESTINATION (\S+)/, 1]
    expect(service).to include(%Q{command="/usr/#{dir}/#{target}"})
  end

  it "uses the configured virtio port name" do
    config = source("src/config.hpp")
    confd = source("packaging/alpine-agent-executor.confd")
    port = config[/port_name = "([^"]+)"/, 1]
    argument = confd[/--port-name ([^"]+)/, 1]
    expect(argument).to eq(port)
  end

  it "creates the default data directories with mode 0700" do
    config = source("src/config.hpp")
    service = source("packaging/alpine-agent-executor.initd")
    paths = config.scan(/=\s+"(\/var\/(?:log|lib)\/[^"]+)"/)
    paths.each do |match|
      directory = File.dirname(match.first)
      expect(service).to include(
        "checkpath --directory --mode 0700 #{directory}"
      )
    end
  end
end

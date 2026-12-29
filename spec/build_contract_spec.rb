RSpec.describe "C++ build contract" do
  let(:root) { File.expand_path("..", __dir__) }
  let(:cmake) { File.read(File.join(root, "CMakeLists.txt")) }

  it "requires C++23 and strict compiler warnings" do
    expect(cmake).to include("set(CMAKE_CXX_STANDARD 23)")
    expect(cmake).to include("set(CMAKE_CXX_EXTENSIONS OFF)")
    expect(cmake).to include("-Wall -Wextra -Wpedantic")
  end

  it "registers every C++ translation unit with CMake" do
    listed = cmake.scan(/^\s+(src\/[\w.]+\.cpp)$/).flatten.sort
    files = Dir.glob(File.join(root, "src", "*.cpp")).map do |path|
      path.delete_prefix("#{root}/")
    end.sort
    expect(listed).to eq(files)
  end

  it "keeps the CLI and project versions aligned" do
    version = cmake[/project\([^)]*VERSION ([0-9.]+)/, 1]
    config = File.read(File.join(root, "src/config.cpp"))
    cli_version = config[/std::cout << "([0-9.]+)\\n"/, 1]
    expect(cli_version).to eq(version)
  end
end

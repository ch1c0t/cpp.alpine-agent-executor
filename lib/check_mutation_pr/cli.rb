module CheckMutationPR
  class CLI
    def self.run(arguments)
      return list if arguments == ["--list"]
      return help if arguments == ["--help"]

      unless (1..2).cover?(arguments.length)
        warn "Usage: scripts/check_mutation_pr MUTATION [BASE_BRANCH]"
        warn "Run with --list to see available mutations."
        return 2
      end

      name, base = arguments
      unless MUTATIONS.key?(name)
        warn "Unknown mutation: #{name}"
        warn "Available mutations: #{MUTATIONS.keys.join(', ')}"
        return 2
      end

      Runner.new(name, base || "main").run
      0
    rescue Error => error
      warn error.message
      1
    rescue StandardError => error
      warn "#{error.class}: #{error.message}"
      1
    end

    def self.list
      MUTATIONS.each_key { |name| puts name }
      0
    end

    def self.help
      puts "Usage: scripts/check_mutation_pr MUTATION [BASE_BRANCH]"
      puts "       scripts/check_mutation_pr --list"
      puts "BASE_BRANCH defaults to main."
      0
    end
  end
end

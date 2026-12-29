module MutationCanary
  class CLI
    def self.run(arguments)
      options = {config: ".mutation-canary.yml"}
      parser = OptionParser.new do |opts|
        opts.banner = "Usage: mutation-canary [options] NAME"
        opts.on("-v", "--version", "Show version") do
          options[:version] = true
        end
        opts.on("--config PATH", "Config file") do |value|
          options[:config] = value
        end
        opts.on("--base REF", "Override the base branch") do |value|
          options[:base] = value
        end
        opts.on("--list", "List configured mutations") do
          options[:list] = true
        end
        opts.on("-h", "--help", "Show this help") do
          options[:help] = true
        end
      end
      args = arguments.dup
      parser.parse!(args)
      if options[:version]
        puts "mutation-canary #{VERSION}"
        return 0
      end
      if options[:help]
        puts parser
        return 0
      end
      config = Config.load(options[:config])
      if options[:list]
        config.mutations.each { |item| puts item.fetch("name") }
        return 0
      end
      unless args.length == 1
        warn parser
        return 2
      end
      Runner.new(config).run(args.first, base: options[:base])
      0
    rescue Error => error
      warn error.message
      1
    rescue OptionParser::ParseError => error
      warn error.message
      2
    rescue StandardError => error
      warn "#{error.class}: #{error.message}"
      1
    end
  end
end

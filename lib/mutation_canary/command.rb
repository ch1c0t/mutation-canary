module MutationCanary
  class Command
    def call(*args, chdir:)
      output, error, status = Open3.capture3(*args, chdir: chdir)
      return output if status.success?

      raise Error, <<~MESSAGE
        Command failed (#{status.exitstatus || "signal"}):
        #{args.join(" ")}
        #{output}#{error}
      MESSAGE
    end

    def optional(*args, chdir:)
      _output, error, status = Open3.capture3(*args, chdir: chdir)
      warn "Cleanup failed: #{error}" unless status.success?
      status.success?
    end

    def executable?(name)
      ENV.fetch("PATH", "").split(File::PATH_SEPARATOR).any? do |dir|
        File.executable?(File.join(dir, name))
      end
    end
  end
end

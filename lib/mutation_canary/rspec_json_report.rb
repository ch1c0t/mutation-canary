module MutationCanary
  class RSpecJSONReport
    def initialize(path, expected_failures)
      @path = path
      @expected = expected_failures
    end

    def verify!
      report = JSON.parse(File.read(@path))
      unless report.is_a?(Hash) &&
             report["summary"].is_a?(Hash) &&
             report["examples"].is_a?(Array)
        raise Error, "Malformed RSpec JSON report: #{@path}"
      end
      summary = report.fetch("summary")
      examples = report.fetch("examples")
      count = summary["failure_count"]
      errors = summary.fetch("errors_outside_of_examples_count", 0)
      unless examples.all? { |item| item.is_a?(Hash) } &&
             count.is_a?(Integer) && errors.is_a?(Integer)
        raise Error, "Malformed RSpec JSON report: #{@path}"
      end
      failures = examples.select { |item| item["status"] == "failed" }
      unless count == @expected.length &&
             failures.length == @expected.length && errors.zero?
        raise Error, "Expected exactly #{@expected.length} RSpec failures; " \
          "received #{summary.inspect}. Inspect #{@path}"
      end
      verify_expected(failures)
      true
    rescue JSON::ParserError, KeyError, TypeError => error
      raise Error, "Invalid RSpec JSON report #{@path}: #{error.message}"
    rescue SystemCallError => error
      raise Error, "Could not read RSpec JSON report #{@path}: #{error.message}"
    end

    private

    def verify_expected(failures)
      remaining = failures.dup
      @expected.each do |expected|
        index = remaining.index do |failure|
          description = failure.fetch("full_description", "")
          exception = failure["exception"]
          message = exception.is_a?(Hash) ? exception["message"].to_s : ""
          description.end_with?(expected.fetch("example")) &&
            message.include?(expected.fetch("assertion"))
        end
        raise Error, "Expected failure absent: #{expected.inspect}" unless index
        remaining.delete_at(index)
      end
      return if remaining.empty?
      names = remaining.map { |failure| failure["full_description"] }
      raise Error, "Unexpected RSpec failures: #{names.inspect}"
    end
  end
end

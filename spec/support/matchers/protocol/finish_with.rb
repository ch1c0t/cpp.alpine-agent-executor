RSpec::Matchers.define :finish_with do |exit_code:,
  timed_out: nil, request_id: nil|
  match do |events|
    @events = events
    @completed = events.select do |event|
      event["type"] == "command_finished" &&
        (request_id.nil? || event["request_id"] == request_id)
    end
    @matches = @completed.select do |event|
      event["exit_code"] == exit_code &&
        (timed_out.nil? || event["timed_out"] == timed_out)
    end
    @completed.one? && @matches.one?
  end
  failure_message do
    "expected one completion exit=#{exit_code}, " \
      "timed_out=#{timed_out}; matches=#{@matches.size}; " \
      "events: #{@events.inspect}"
  end
end

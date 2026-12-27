RSpec::Matchers.define :record_audit_sequence do |*names,
  request_id: nil|
  match do |records|
    @records = records
    selected = records.select do |record|
      details = record["details"] || {}
      request_id ? details["request_id"] == request_id :
        names.include?(record["event"])
    end
    actual = selected.map { |record| record["event"] }
    actual == names
  end
  failure_message do
    actual = @records.map { |record| record["event"] }
    "expected exact audit sequence #{names.inspect}; " \
      "got #{actual.inspect}"
  end
end

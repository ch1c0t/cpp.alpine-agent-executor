require_relative "../lib/check_mutation_pr"

RSpec.describe CheckMutationPR::Runner do
  it "matches the complete failure set exactly once" do
    runner = described_class.allocate
    expected = [
      {example: "stdout", assertion: "expected stdout output"},
      {example: "stderr", assertion: "expected stderr output"}
    ]
    failures = expected.map do |item|
      {"full_description" => "suite #{item[:example]}",
       "exception" => {"message" => item[:assertion]}}
    end
    verify = ->(items) do
      runner.send(:verify_expected_failures, items, expected, "report")
    end

    expect { verify.call(failures) }.not_to raise_error
    extra = failures + [failures.first]
    expect { verify.call(extra) }.to raise_error(
      CheckMutationPR::Error, /Unexpected RSpec failures/
    )
    wrong = failures.dup
    wrong.last["exception"]["message"] = "different assertion"
    expect { verify.call(wrong) }.to raise_error(
      CheckMutationPR::Error, /Expected failure absent/
    )
  end
end

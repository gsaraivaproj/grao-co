module JsonCasing
  # Every key in an API response, at any depth.
  def deep_keys(value)
    case value
    when Hash then value.keys + value.values.flat_map { |nested| deep_keys(nested) }
    when Array then value.flat_map { |nested| deep_keys(nested) }
    else []
    end
  end
end

RSpec::Matchers.define :have_camel_case_keys do
  include JsonCasing

  match do |json|
    @offenders = deep_keys(json).reject { |key| key.match?(/\A[a-z][a-zA-Z0-9]*\z/) }
    @offenders.empty?
  end

  failure_message { "expected only camelCase keys, found: #{@offenders.uniq.join(", ")}" }
end

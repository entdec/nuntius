# frozen_string_literal: true

require "test_helper"

# A key twice in the same place of a locale file: YAML keeps the last, silently dropping the first one's translations
class LocaleKeysTest < ActiveSupport::TestCase
  test "no key twice in the same place" do
    duplicates = Nuntius::Engine.root.glob("config/locales/*.yml").flat_map do |file|
      duplicated(Psych.parse_file(file.to_s).root).map { |path| "#{file.basename}: #{path}" }
    end

    assert_empty duplicates
  end

  private

  def duplicated(node, path = [])
    return [] unless node.is_a?(Psych::Nodes::Mapping)

    pairs = node.children.each_slice(2).to_a
    keys = pairs.map { |key, _| key.value }
    twice = keys.tally.select { |_, count| count > 1 }.keys.map { |key| (path + [key]).join(".") }
    twice + pairs.flat_map { |key, value| duplicated(value, path + [key.value]) }
  end
end
